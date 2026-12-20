#include "drop_hub_channel.h"

#include <flutter/standard_method_codec.h>
#include <ole2.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <RestartManager.h>

#include <algorithm>
#include <atomic>
#include <cstring>
#include <cwctype>
#include <unordered_set>

namespace {

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return L"";
  int len = ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                  static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) return L"";
  std::wstring wide(static_cast<size_t>(len), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        wide.data(), len);
  return wide;
}

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return "";
  int len = ::WideCharToMultiByte(CP_UTF8, 0, wide.data(),
                                  static_cast<int>(wide.size()), nullptr, 0,
                                  nullptr, nullptr);
  if (len <= 0) return "";
  std::string utf8(static_cast<size_t>(len), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                        utf8.data(), len, nullptr, nullptr);
  return utf8;
}

std::wstring ToLowerWide(std::wstring s) {
  std::transform(s.begin(), s.end(), s.begin(),
                 [](wchar_t ch) { return static_cast<wchar_t>(::towlower(ch)); });
  return s;
}

std::wstring StripExtendedPathPrefix(const std::wstring& path) {
  if (path.size() >= 8 &&
      (path.compare(0, 8, L"\\\\?\\UNC\\") == 0 ||
       path.compare(0, 8, L"\\\\?\\unc\\") == 0)) {
    return L"\\\\" + path.substr(8);
  }
  if (path.size() >= 4 &&
      (path.compare(0, 4, L"\\\\?\\") == 0 ||
       path.compare(0, 4, L"\\\\.\\") == 0)) {
    return path.substr(4);
  }
  return path;
}

std::wstring NormalizePathForCompare(const std::wstring& raw_path) {
  std::wstring stripped = StripExtendedPathPrefix(raw_path);
  wchar_t full_buf[MAX_PATH * 4] = {0};
  DWORD len =
      ::GetFullPathNameW(stripped.c_str(), MAX_PATH * 4, full_buf, nullptr);
  std::wstring lower =
      ToLowerWide(len > 0 ? std::wstring(full_buf) : stripped);
  lower = StripExtendedPathPrefix(lower);
  while (lower.size() > 2 && (lower.back() == L'\\' || lower.back() == L'/')) {
    lower.pop_back();
  }
  return lower;
}

bool IsProtectedSystemPath(const std::wstring& raw_path) {
  if (raw_path.empty()) return true;
  std::wstring lower = NormalizePathForCompare(raw_path);
  if (lower.empty()) return true;
  // Reject drive roots like "c:" or "c:\" regardless of the system drive.
  if (lower.size() >= 2 && lower[1] == L':' &&
      (lower.size() == 2 || (lower.size() == 3 && lower[2] == L'\\'))) {
    return true;
  }

  std::vector<std::wstring> protected_roots;
  wchar_t dir_buf[MAX_PATH] = {0};
  if (::GetWindowsDirectoryW(dir_buf, MAX_PATH) > 0) {
    protected_roots.push_back(NormalizePathForCompare(dir_buf));
  }
  if (::GetSystemDirectoryW(dir_buf, MAX_PATH) > 0) {
    protected_roots.push_back(NormalizePathForCompare(dir_buf));
  }
  const int csidl_prefix_ids[] = {
      CSIDL_PROGRAM_FILES, CSIDL_PROGRAM_FILESX86, CSIDL_COMMON_APPDATA};
  for (int csidl : csidl_prefix_ids) {
    wchar_t folder[MAX_PATH] = {0};
    if (SUCCEEDED(::SHGetFolderPathW(
            nullptr, csidl, nullptr, SHGFP_TYPE_CURRENT, folder))) {
      protected_roots.push_back(NormalizePathForCompare(folder));
    }
  }

  for (const auto& prefix : protected_roots) {
    if (prefix.empty()) continue;
    if (lower == prefix ||
        (lower.size() > prefix.size() &&
         lower.compare(0, prefix.size(), prefix) == 0 &&
         lower[prefix.size()] == L'\\')) {
      return true;
    }
  }

  // Reject deleting the user profile / desktop / documents root directories
  // themselves, while still allowing files or subfolders inside them.
  const int csidl_exact_ids[] = {
      CSIDL_PROFILE, CSIDL_DESKTOPDIRECTORY, CSIDL_PERSONAL};
  for (int csidl : csidl_exact_ids) {
    wchar_t folder[MAX_PATH] = {0};
    if (SUCCEEDED(::SHGetFolderPathW(
            nullptr, csidl, nullptr, SHGFP_TYPE_CURRENT, folder))) {
      std::wstring exact = NormalizePathForCompare(folder);
      if (!exact.empty() && lower == exact) {
        return true;
      }
    }
  }
  return false;
}

HGLOBAL CreateHDropGlobal(const std::vector<std::wstring>& paths) {
  size_t chars = 1;  // double null terminator
  for (const auto& p : paths) {
    chars += p.size() + 1;
  }
  size_t total_bytes = sizeof(DROPFILES) + chars * sizeof(wchar_t);
  HGLOBAL hglobal = ::GlobalAlloc(GHND | GMEM_SHARE, total_bytes);
  if (!hglobal) return nullptr;

  auto* df = static_cast<DROPFILES*>(::GlobalLock(hglobal));
  if (!df) {
    ::GlobalFree(hglobal);
    return nullptr;
  }
  df->pFiles = sizeof(DROPFILES);
  df->pt = {0, 0};
  df->fNC = FALSE;
  df->fWide = TRUE;

  auto* cursor = reinterpret_cast<wchar_t*>(reinterpret_cast<BYTE*>(df) +
                                            sizeof(DROPFILES));
  for (const auto& p : paths) {
    std::memcpy(cursor, p.c_str(), (p.size() + 1) * sizeof(wchar_t));
    cursor += p.size() + 1;
  }
  *cursor = L'\0';
  ::GlobalUnlock(hglobal);
  return hglobal;
}

class FileDropSource final : public IDropSource {
 public:
  FileDropSource() : ref_count_(1) {}

  IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    if (!ppv) return E_POINTER;
    if (riid == IID_IUnknown || riid == IID_IDropSource) {
      *ppv = static_cast<IDropSource*>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }

  IFACEMETHODIMP_(ULONG) AddRef() override { return ++ref_count_; }

  IFACEMETHODIMP_(ULONG) Release() override {
    ULONG count = --ref_count_;
    if (count == 0) delete this;
    return count;
  }

  IFACEMETHODIMP QueryContinueDrag(BOOL escape_pressed,
                                   DWORD key_state) override {
    if (escape_pressed) return DRAGDROP_S_CANCEL;
    if ((key_state & MK_LBUTTON) == 0) return DRAGDROP_S_DROP;
    return S_OK;
  }

  IFACEMETHODIMP GiveFeedback(DWORD /*effect*/) override {
    return DRAGDROP_S_USEDEFAULTCURSORS;
  }

 private:
  virtual ~FileDropSource() = default;
  std::atomic<ULONG> ref_count_;
};

class FileDataObject final : public IDataObject {
 public:
  explicit FileDataObject(std::vector<std::wstring> paths)
      : ref_count_(1), paths_(std::move(paths)) {
    format_.cfFormat = CF_HDROP;
    format_.ptd = nullptr;
    format_.dwAspect = DVASPECT_CONTENT;
    format_.lindex = -1;
    format_.tymed = TYMED_HGLOBAL;
  }

  IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    if (!ppv) return E_POINTER;
    if (riid == IID_IUnknown || riid == IID_IDataObject) {
      *ppv = static_cast<IDataObject*>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }

  IFACEMETHODIMP_(ULONG) AddRef() override { return ++ref_count_; }

  IFACEMETHODIMP_(ULONG) Release() override {
    ULONG count = --ref_count_;
    if (count == 0) delete this;
    return count;
  }

  IFACEMETHODIMP GetData(FORMATETC* format_etc, STGMEDIUM* medium) override {
    if (!format_etc || !medium) return E_INVALIDARG;
    if (format_etc->cfFormat != CF_HDROP ||
        (format_etc->tymed & TYMED_HGLOBAL) == 0) {
      return DV_E_FORMATETC;
    }
    HGLOBAL hglobal = CreateHDropGlobal(paths_);
    if (!hglobal) return E_OUTOFMEMORY;
    medium->tymed = TYMED_HGLOBAL;
    medium->hGlobal = hglobal;
    medium->pUnkForRelease = nullptr;
    return S_OK;
  }

  IFACEMETHODIMP GetDataHere(FORMATETC* /*format_etc*/,
                             STGMEDIUM* /*medium*/) override {
    return E_NOTIMPL;
  }

  IFACEMETHODIMP QueryGetData(FORMATETC* format_etc) override {
    if (!format_etc) return E_INVALIDARG;
    if (format_etc->cfFormat == CF_HDROP &&
        (format_etc->tymed & TYMED_HGLOBAL) != 0) {
      return S_OK;
    }
    return DV_E_FORMATETC;
  }

  IFACEMETHODIMP GetCanonicalFormatEtc(FORMATETC* /*in*/,
                                       FORMATETC* out) override {
    if (out) out->ptd = nullptr;
    return E_NOTIMPL;
  }

  IFACEMETHODIMP SetData(FORMATETC* /*format_etc*/, STGMEDIUM* /*medium*/,
                         BOOL /*release*/) override {
    return E_NOTIMPL;
  }

  IFACEMETHODIMP EnumFormatEtc(DWORD direction,
                               IEnumFORMATETC** enum_format) override {
    if (!enum_format) return E_POINTER;
    if (direction == DATADIR_GET) {
      return ::SHCreateStdEnumFmtEtc(1, &format_, enum_format);
    }
    return E_NOTIMPL;
  }

  IFACEMETHODIMP DAdvise(FORMATETC* /*format_etc*/, DWORD /*advf*/,
                         IAdviseSink* /*sink*/, DWORD* /*connection*/) override {
    return OLE_E_ADVISENOTSUPPORTED;
  }

  IFACEMETHODIMP DUnadvise(DWORD /*connection*/) override {
    return OLE_E_ADVISENOTSUPPORTED;
  }

  IFACEMETHODIMP EnumDAdvise(IEnumSTATDATA** /*enum_advise*/) override {
    return OLE_E_ADVISENOTSUPPORTED;
  }

 private:
  virtual ~FileDataObject() = default;
  std::atomic<ULONG> ref_count_;
  std::vector<std::wstring> paths_;
  FORMATETC format_{};
};

struct LockingProcessEntry {
  DWORD pid = 0;
  std::wstring name;
  int32_t app_type = 0;
};

void CollectFilesForLockCheck(const std::wstring& root,
                              std::vector<std::wstring>* out,
                              size_t limit) {
  if (!out || out->size() >= limit) return;
  DWORD attrs = ::GetFileAttributesW(root.c_str());
  if (attrs == INVALID_FILE_ATTRIBUTES ||
      (attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
    return;
  }
  if ((attrs & FILE_ATTRIBUTE_DIRECTORY) == 0) {
    out->push_back(root);
    return;
  }
  std::vector<std::wstring> stack;
  stack.push_back(root);
  while (!stack.empty() && out->size() < limit) {
    std::wstring dir = std::move(stack.back());
    stack.pop_back();
    std::wstring pattern = dir + L"\\*";
    WIN32_FIND_DATAW fd{};
    HANDLE find = ::FindFirstFileW(pattern.c_str(), &fd);
    if (find == INVALID_HANDLE_VALUE) continue;
    do {
      if (::wcscmp(fd.cFileName, L".") == 0 ||
          ::wcscmp(fd.cFileName, L"..") == 0) {
        continue;
      }
      if ((fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
        continue;
      }
      std::wstring child = dir + L"\\" + fd.cFileName;
      if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
        stack.push_back(std::move(child));
      } else {
        out->push_back(std::move(child));
        if (out->size() >= limit) break;
      }
    } while (::FindNextFileW(find, &fd));
    ::FindClose(find);
  }
}

std::vector<LockingProcessEntry> QueryLockingProcessesInternal(
    const std::wstring& path) {
  std::vector<LockingProcessEntry> entries;
  if (path.empty()) return entries;

  std::vector<std::wstring> files;
  CollectFilesForLockCheck(path, &files, 256);
  if (files.empty()) return entries;

  DWORD session_handle = 0;
  WCHAR session_key[CCH_RM_SESSION_KEY + 1] = {0};
  if (::RmStartSession(&session_handle, 0, session_key) != ERROR_SUCCESS) {
    return entries;
  }

  std::vector<LPCWSTR> raw_files;
  raw_files.reserve(files.size());
  for (const auto& f : files) {
    raw_files.push_back(f.c_str());
  }

  if (::RmRegisterResources(session_handle,
                            static_cast<UINT>(raw_files.size()),
                            raw_files.data(), 0, nullptr, 0, nullptr) ==
      ERROR_SUCCESS) {
    UINT needed = 0;
    UINT affected = 0;
    DWORD reason = 0;
    DWORD status =
        ::RmGetList(session_handle, &needed, &affected, nullptr, &reason);
    if (status == ERROR_MORE_DATA && needed > 0) {
      std::vector<RM_PROCESS_INFO> procs(needed);
      affected = needed;
      if (::RmGetList(session_handle, &needed, &affected, procs.data(),
                      &reason) == ERROR_SUCCESS) {
        std::unordered_set<DWORD> seen_pids;
        for (UINT i = 0; i < affected; ++i) {
          DWORD pid = procs[i].Process.dwProcessId;
          if (!seen_pids.insert(pid).second) continue;
          LockingProcessEntry item;
          item.pid = pid;
          item.name = procs[i].strAppName;
          item.app_type = static_cast<int32_t>(procs[i].ApplicationType);
          entries.push_back(std::move(item));
        }
      }
    }
  }

  ::RmEndSession(session_handle);
  return entries;
}

flutter::EncodableList EncodeLockingProcesses(
    const std::vector<LockingProcessEntry>& entries) {
  flutter::EncodableList list;
  list.reserve(entries.size());
  for (const auto& proc : entries) {
    flutter::EncodableMap entry;
    entry[flutter::EncodableValue("pid")] = static_cast<int64_t>(proc.pid);
    entry[flutter::EncodableValue("name")] = WideToUtf8(proc.name);
    entry[flutter::EncodableValue("appType")] = proc.app_type;
    list.emplace_back(std::move(entry));
  }
  return list;
}

void BestEffortZeroWipeFile(const std::wstring& path) {
  constexpr LONGLONG kMaxWipeBytes = 64LL * 1024 * 1024;
  HANDLE h = ::CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (h == INVALID_HANDLE_VALUE) return;

  LARGE_INTEGER file_size{};
  if (::GetFileSizeEx(h, &file_size) && file_size.QuadPart > 0 &&
      file_size.QuadPart <= kMaxWipeBytes) {
    std::vector<BYTE> zeros(64 * 1024, 0);
    LONGLONG remaining = file_size.QuadPart;
    while (remaining > 0) {
      DWORD to_write = static_cast<DWORD>(
          std::min<LONGLONG>(remaining, static_cast<LONGLONG>(zeros.size())));
      DWORD written = 0;
      if (!::WriteFile(h, zeros.data(), to_write, &written, nullptr) ||
          written == 0) {
        break;
      }
      remaining -= written;
    }
    ::FlushFileBuffers(h);
  }
  LARGE_INTEGER zero_pos{};
  if (::SetFilePointerEx(h, zero_pos, nullptr, FILE_BEGIN)) {
    ::SetEndOfFile(h);
  }
  ::CloseHandle(h);
}

bool DeletePathNoFollow(const std::wstring& path, bool shred_content) {
  DWORD attrs = ::GetFileAttributesW(path.c_str());
  if (attrs == INVALID_FILE_ATTRIBUTES) {
    return true;
  }

  // Never traverse into symlinks / directory junctions (reparse points).
  if ((attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
    if ((attrs & FILE_ATTRIBUTE_READONLY) != 0) {
      ::SetFileAttributesW(path.c_str(), attrs & ~FILE_ATTRIBUTE_READONLY);
    }
    if ((attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
      return ::RemoveDirectoryW(path.c_str()) != FALSE;
    }
    return ::DeleteFileW(path.c_str()) != FALSE;
  }

  constexpr DWORD kRestrictiveAttrs =
      FILE_ATTRIBUTE_READONLY | FILE_ATTRIBUTE_HIDDEN | FILE_ATTRIBUTE_SYSTEM;
  if ((attrs & kRestrictiveAttrs) != 0) {
    ::SetFileAttributesW(path.c_str(), attrs & ~kRestrictiveAttrs);
  }

  if ((attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    std::wstring pattern = path + L"\\*";
    WIN32_FIND_DATAW fd{};
    HANDLE find = ::FindFirstFileW(pattern.c_str(), &fd);
    if (find != INVALID_HANDLE_VALUE) {
      do {
        if (::wcscmp(fd.cFileName, L".") == 0 ||
            ::wcscmp(fd.cFileName, L"..") == 0) {
          continue;
        }
        std::wstring child = path + L"\\" + fd.cFileName;
        if (!DeletePathNoFollow(child, shred_content)) {
          ::FindClose(find);
          return false;
        }
      } while (::FindNextFileW(find, &fd));
      ::FindClose(find);
    }
    return ::RemoveDirectoryW(path.c_str()) != FALSE;
  }

  if (shred_content) {
    BestEffortZeroWipeFile(path);
  }
  return ::DeleteFileW(path.c_str()) != FALSE;
}

std::vector<std::wstring> ExtractHDropPaths(HDROP hdrop) {
  std::vector<std::wstring> result;
  if (!hdrop) return result;
  UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
  result.reserve(count);
  for (UINT i = 0; i < count; ++i) {
    UINT len = ::DragQueryFileW(hdrop, i, nullptr, 0);
    if (len == 0) continue;
    std::wstring buf(static_cast<size_t>(len) + 1, L'\0');
    if (::DragQueryFileW(hdrop, i, buf.data(), len + 1) > 0) {
      buf.resize(len);
      result.push_back(std::move(buf));
    }
  }
  return result;
}

int CountHDropFiles(IDataObject* data_obj) {
  if (!data_obj) return 0;
  FORMATETC fmt{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM med{};
  if (FAILED(data_obj->GetData(&fmt, &med))) {
    return 0;
  }
  int count = 0;
  if (med.tymed == TYMED_HGLOBAL && med.hGlobal) {
    auto* hdrop = static_cast<HDROP>(::GlobalLock(med.hGlobal));
    if (hdrop) {
      count = static_cast<int>(::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0));
      ::GlobalUnlock(med.hGlobal);
    }
  }
  ::ReleaseStgMedium(&med);
  return count;
}

std::vector<std::wstring> ExtractDroppedFilesFromDataObject(
    IDataObject* data_obj) {
  std::vector<std::wstring> paths;
  if (!data_obj) return paths;
  FORMATETC fmt{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM med{};
  if (FAILED(data_obj->GetData(&fmt, &med))) {
    return paths;
  }
  if (med.tymed == TYMED_HGLOBAL && med.hGlobal) {
    auto* hdrop = static_cast<HDROP>(::GlobalLock(med.hGlobal));
    if (hdrop) {
      paths = ExtractHDropPaths(hdrop);
      ::GlobalUnlock(med.hGlobal);
    }
  }
  ::ReleaseStgMedium(&med);
  return paths;
}

class DropHubTarget final : public IDropTarget {
 public:
  explicit DropHubTarget(DropHubChannel* owner) : ref_count_(1), owner_(owner) {}

  IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    if (!ppv) return E_POINTER;
    if (riid == IID_IUnknown || riid == IID_IDropTarget) {
      *ppv = static_cast<IDropTarget*>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }

  IFACEMETHODIMP_(ULONG) AddRef() override { return ++ref_count_; }

  IFACEMETHODIMP_(ULONG) Release() override {
    ULONG count = --ref_count_;
    if (count == 0) delete this;
    return count;
  }

  IFACEMETHODIMP DragEnter(IDataObject* data_obj, DWORD /*key_state*/,
                           POINTL /*pt*/, DWORD* effect) override {
    int count = CountHDropFiles(data_obj);
    has_supported_data_ = count > 0;
    if (effect) {
      *effect = has_supported_data_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    }
    if (has_supported_data_ && owner_) {
      owner_->NotifyDragState(true, count);
    }
    return S_OK;
  }

  IFACEMETHODIMP DragOver(DWORD /*key_state*/, POINTL /*pt*/,
                          DWORD* effect) override {
    if (effect) {
      *effect = has_supported_data_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    }
    return S_OK;
  }

  IFACEMETHODIMP DragLeave() override {
    if (has_supported_data_ && owner_) {
      owner_->NotifyDragState(false, 0);
    }
    has_supported_data_ = false;
    return S_OK;
  }

  IFACEMETHODIMP Drop(IDataObject* data_obj, DWORD /*key_state*/,
                      POINTL /*pt*/, DWORD* effect) override {
    std::vector<std::wstring> paths = ExtractDroppedFilesFromDataObject(data_obj);
    if (effect) {
      *effect = paths.empty() ? DROPEFFECT_NONE : DROPEFFECT_COPY;
    }
    if (owner_) {
      owner_->NotifyDragState(false, 0);
      if (!paths.empty()) {
        owner_->NotifyFilesDropped(paths);
      }
    }
    has_supported_data_ = false;
    return S_OK;
  }

 private:
  virtual ~DropHubTarget() = default;
  std::atomic<ULONG> ref_count_;
  DropHubChannel* owner_;
  bool has_supported_data_ = false;
};

}  // namespace

DropHubChannel::DropHubChannel(flutter::BinaryMessenger* messenger, HWND hwnd)
    : hwnd_(hwnd) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "feiyang_pet/drop_hub",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleMethodCall(call, std::move(result));
      });
  RegisterDropTarget(hwnd_);
}

DropHubChannel::~DropHubChannel() { RevokeDropTargets(); }

void DropHubChannel::RegisterDropTarget(HWND target_hwnd) {
  if (!target_hwnd) return;
  for (HWND existing : drop_targets_) {
    if (existing == target_hwnd) return;
  }
  auto* target = new DropHubTarget(this);
  HRESULT hr = ::RegisterDragDrop(target_hwnd, target);
  target->Release();
  if (SUCCEEDED(hr)) {
    drop_targets_.push_back(target_hwnd);
  }
}

void DropHubChannel::RevokeDropTargets() {
  for (HWND target_hwnd : drop_targets_) {
    if (target_hwnd && ::IsWindow(target_hwnd)) {
      ::RevokeDragDrop(target_hwnd);
    }
  }
  drop_targets_.clear();
}

void DropHubChannel::NotifyDragState(bool entering, int file_count) {
  if (!channel_) return;
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("entering")] =
      flutter::EncodableValue(entering);
  payload[flutter::EncodableValue("fileCount")] =
      flutter::EncodableValue(static_cast<int32_t>(file_count));
  channel_->InvokeMethod(
      "onDragStateChanged",
      std::make_unique<flutter::EncodableValue>(std::move(payload)));
}

void DropHubChannel::NotifyFilesDropped(
    const std::vector<std::wstring>& raw_paths) {
  if (!channel_ || raw_paths.empty()) return;
  flutter::EncodableList paths;
  paths.reserve(raw_paths.size());
  for (const auto& p : raw_paths) {
    paths.emplace_back(WideToUtf8(p));
  }
  channel_->InvokeMethod(
      "onFilesDropped",
      std::make_unique<flutter::EncodableValue>(std::move(paths)));
}

void DropHubChannel::NotifySecondInstance() {
  if (!channel_) return;
  channel_->InvokeMethod("onSecondInstanceLaunched", nullptr);
}

void DropHubChannel::HandleDropFiles(HDROP hdrop) {
  if (!hdrop || !channel_) return;
  auto raw_paths = ExtractHDropPaths(hdrop);
  ::DragFinish(hdrop);
  NotifyFilesDropped(raw_paths);
}

void DropHubChannel::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());

  if (call.method_name() == "startDragOut") {
    std::vector<std::wstring> paths;
    if (args) {
      auto it = args->find(flutter::EncodableValue("paths"));
      if (it != args->end()) {
        if (const auto* list = std::get_if<flutter::EncodableList>(&it->second)) {
          for (const auto& item : *list) {
            if (const auto* s = std::get_if<std::string>(&item)) {
              std::wstring w = Utf8ToWide(*s);
              if (!w.empty()) paths.push_back(std::move(w));
            }
          }
        }
      }
    }
    std::string status = StartDragOut(paths);
    result->Success(flutter::EncodableValue(status));
    return;
  }

  if (call.method_name() == "copyFilesToClipboard") {
    std::vector<std::wstring> paths;
    if (args) {
      auto it = args->find(flutter::EncodableValue("paths"));
      if (it != args->end()) {
        if (const auto* list = std::get_if<flutter::EncodableList>(&it->second)) {
          for (const auto& item : *list) {
            if (const auto* s = std::get_if<std::string>(&item)) {
              std::wstring w = Utf8ToWide(*s);
              if (!w.empty()) paths.push_back(std::move(w));
            }
          }
        }
      }
    }
    result->Success(flutter::EncodableValue(CopyFilesToClipboard(paths)));
    return;
  }

  if (call.method_name() == "readClipboardFiles") {
    result->Success(flutter::EncodableValue(ReadClipboardFiles()));
    return;
  }

  if (call.method_name() == "pickFiles") {
    result->Success(flutter::EncodableValue(PickFiles()));
    return;
  }

  if (call.method_name() == "getLockingProcesses") {
    std::wstring path;
    if (args) {
      auto it = args->find(flutter::EncodableValue("path"));
      if (it != args->end()) {
        if (const auto* s = std::get_if<std::string>(&it->second)) {
          path = Utf8ToWide(*s);
        }
      }
    }
    result->Success(flutter::EncodableValue(GetLockingProcesses(path)));
    return;
  }

  if (call.method_name() == "terminateProcess") {
    DWORD pid = 0;
    if (args) {
      auto it = args->find(flutter::EncodableValue("pid"));
      if (it != args->end()) {
        if (const auto* v32 = std::get_if<int32_t>(&it->second)) {
          pid = static_cast<DWORD>(*v32);
        } else if (const auto* v64 = std::get_if<int64_t>(&it->second)) {
          pid = static_cast<DWORD>(*v64);
        }
      }
    }
    result->Success(flutter::EncodableValue(TerminateTargetProcess(pid)));
    return;
  }

  if (call.method_name() == "forceDelete") {
    std::wstring path;
    bool unlock_processes = true;
    bool shred_content = true;
    bool schedule_on_reboot = false;
    if (args) {
      auto it = args->find(flutter::EncodableValue("path"));
      if (it != args->end()) {
        if (const auto* s = std::get_if<std::string>(&it->second)) {
          path = Utf8ToWide(*s);
        }
      }
      auto it_unlock = args->find(flutter::EncodableValue("unlockProcesses"));
      if (it_unlock != args->end()) {
        if (const auto* b = std::get_if<bool>(&it_unlock->second)) {
          unlock_processes = *b;
        }
      }
      auto it_shred = args->find(flutter::EncodableValue("shredContent"));
      if (it_shred != args->end()) {
        if (const auto* b = std::get_if<bool>(&it_shred->second)) {
          shred_content = *b;
        }
      }
      auto it_reboot = args->find(flutter::EncodableValue("scheduleOnReboot"));
      if (it_reboot != args->end()) {
        if (const auto* b = std::get_if<bool>(&it_reboot->second)) {
          schedule_on_reboot = *b;
        }
      }
    }
    result->Success(flutter::EncodableValue(ForceDeletePath(
        path, unlock_processes, shred_content, schedule_on_reboot)));
    return;
  }

  if (call.method_name() == "openInExplorer") {
    std::wstring path;
    if (args) {
      auto it = args->find(flutter::EncodableValue("path"));
      if (it != args->end()) {
        if (const auto* s = std::get_if<std::string>(&it->second)) {
          path = Utf8ToWide(*s);
        }
      }
    }
    result->Success(flutter::EncodableValue(OpenInExplorer(path)));
    return;
  }

  result->NotImplemented();
}

std::string DropHubChannel::StartDragOut(const std::vector<std::wstring>& paths) {
  if (paths.empty()) return "empty";
  auto* data_obj = new FileDataObject(paths);
  auto* drop_src = new FileDropSource();
  DWORD effect = DROPEFFECT_NONE;
  // Strictly allow COPY only so same-volume drops never move user files.
  HRESULT hr = ::DoDragDrop(data_obj, drop_src, DROPEFFECT_COPY, &effect);
  data_obj->Release();
  drop_src->Release();
  if (hr == DRAGDROP_S_DROP) return "dropped";
  if (hr == DRAGDROP_S_CANCEL) return "cancelled";
  return "failed";
}

bool DropHubChannel::CopyFilesToClipboard(
    const std::vector<std::wstring>& paths) {
  if (paths.empty()) return false;
  if (!::OpenClipboard(hwnd_)) return false;
  ::EmptyClipboard();

  HGLOBAL hdrop = CreateHDropGlobal(paths);
  if (!hdrop) {
    ::CloseClipboard();
    return false;
  }
  if (!::SetClipboardData(CF_HDROP, hdrop)) {
    ::GlobalFree(hdrop);
    ::CloseClipboard();
    return false;
  }

  UINT preferred_fmt = ::RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT);
  if (preferred_fmt != 0) {
    HGLOBAL effect_mem = ::GlobalAlloc(GHND | GMEM_SHARE, sizeof(DWORD));
    if (effect_mem) {
      auto* ptr = static_cast<DWORD*>(::GlobalLock(effect_mem));
      if (ptr) {
        *ptr = DROPEFFECT_COPY;
        ::GlobalUnlock(effect_mem);
        if (!::SetClipboardData(preferred_fmt, effect_mem)) {
          ::GlobalFree(effect_mem);
        }
      } else {
        ::GlobalFree(effect_mem);
      }
    }
  }

  ::CloseClipboard();
  return true;
}

flutter::EncodableList DropHubChannel::ReadClipboardFiles() {
  flutter::EncodableList list;
  if (!::IsClipboardFormatAvailable(CF_HDROP)) return list;
  if (!::OpenClipboard(hwnd_)) return list;
  HANDLE data = ::GetClipboardData(CF_HDROP);
  if (data) {
    auto* hdrop = static_cast<HDROP>(::GlobalLock(data));
    if (hdrop) {
      auto paths = ExtractHDropPaths(hdrop);
      ::GlobalUnlock(data);
      list.reserve(paths.size());
      for (const auto& p : paths) {
        list.emplace_back(WideToUtf8(p));
      }
    }
  }
  ::CloseClipboard();
  return list;
}

flutter::EncodableList DropHubChannel::PickFiles() {
  flutter::EncodableList list;
  IFileOpenDialog* dialog = nullptr;
  HRESULT hr = ::CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                                  CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog));
  if (FAILED(hr) || !dialog) return list;

  DWORD options = 0;
  if (SUCCEEDED(dialog->GetOptions(&options))) {
    dialog->SetOptions(options | FOS_ALLOWMULTISELECT | FOS_FILEMUSTEXIST |
                       FOS_FORCEFILESYSTEM);
  }
  dialog->SetTitle(L"\u9009\u62e9\u8981\u52a0\u5165\u4e2d\u8f6c\u7ad9\u7684\u6587\u4ef6");

  if (SUCCEEDED(dialog->Show(hwnd_))) {
    IShellItemArray* items = nullptr;
    if (SUCCEEDED(dialog->GetResults(&items)) && items) {
      DWORD count = 0;
      if (SUCCEEDED(items->GetCount(&count))) {
        for (DWORD i = 0; i < count; ++i) {
          IShellItem* item = nullptr;
          if (SUCCEEDED(items->GetItemAt(i, &item)) && item) {
            PWSTR raw_path = nullptr;
            if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &raw_path)) &&
                raw_path) {
              list.emplace_back(WideToUtf8(raw_path));
              ::CoTaskMemFree(raw_path);
            }
            item->Release();
          }
        }
      }
      items->Release();
    }
  }

  dialog->Release();
  return list;
}

flutter::EncodableList DropHubChannel::GetLockingProcesses(
    const std::wstring& path) {
  return EncodeLockingProcesses(QueryLockingProcessesInternal(path));
}

bool DropHubChannel::TerminateTargetProcess(DWORD pid) {
  if (pid == 0 || pid == 4 || pid == ::GetCurrentProcessId()) return false;
  HANDLE proc = ::OpenProcess(PROCESS_TERMINATE | SYNCHRONIZE, FALSE, pid);
  if (!proc) return false;
  BOOL ok = ::TerminateProcess(proc, 1);
  if (ok != FALSE) {
    ::WaitForSingleObject(proc, 600);
  }
  ::CloseHandle(proc);
  return ok != FALSE;
}

flutter::EncodableMap DropHubChannel::ForceDeletePath(
    const std::wstring& path,
    bool unlock_processes,
    bool shred_content,
    bool schedule_on_reboot) {
  flutter::EncodableMap resp;
  flutter::EncodableList killed_list;
  flutter::EncodableList remaining_list;

  if (IsProtectedSystemPath(path)) {
    resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(false);
    resp[flutter::EncodableValue("status")] =
        flutter::EncodableValue("protected");
    resp[flutter::EncodableValue("error")] =
        flutter::EncodableValue("Protected system or user root path cannot be shredded");
    resp[flutter::EncodableValue("killedProcesses")] = killed_list;
    resp[flutter::EncodableValue("remainingLocks")] = remaining_list;
    return resp;
  }

  DWORD attrs = ::GetFileAttributesW(path.c_str());
  if (attrs == INVALID_FILE_ATTRIBUTES) {
    resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(false);
    resp[flutter::EncodableValue("status")] =
        flutter::EncodableValue("not_found");
    resp[flutter::EncodableValue("error")] =
        flutter::EncodableValue("File or directory does not exist");
    resp[flutter::EncodableValue("killedProcesses")] = killed_list;
    resp[flutter::EncodableValue("remainingLocks")] = remaining_list;
    return resp;
  }

  // Fast path: attempt direct non-following shred/delete first.
  bool deleted = DeletePathNoFollow(path, shred_content);

  // If still present and unlocking is enabled, detect and terminate safe
  // user-space locking processes, wait for handle release, then retry.
  if (!deleted && unlock_processes &&
      (attrs & FILE_ATTRIBUTE_REPARSE_POINT) == 0) {
    auto locks = QueryLockingProcessesInternal(path);
    DWORD current_pid = ::GetCurrentProcessId();
    for (const auto& proc : locks) {
      if (proc.pid == 0 || proc.pid == 4 || proc.pid == current_pid) {
        continue;
      }
      // Never auto-terminate critical OS processes or the Windows Explorer shell.
      if (proc.app_type == static_cast<int32_t>(RmCritical) ||
          proc.app_type == static_cast<int32_t>(RmExplorer)) {
        continue;
      }
      if (TerminateTargetProcess(proc.pid)) {
        std::string label =
            WideToUtf8(proc.name) + " (PID: " + std::to_string(proc.pid) + ")";
        killed_list.emplace_back(std::move(label));
      }
    }

    for (int attempt = 0; attempt < 4 && !deleted; ++attempt) {
      ::Sleep(100);
      deleted = DeletePathNoFollow(path, shred_content);
    }
  }

  if (deleted) {
    resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(true);
    resp[flutter::EncodableValue("status")] =
        flutter::EncodableValue("deleted");
    resp[flutter::EncodableValue("scheduledOnReboot")] =
        flutter::EncodableValue(false);
    resp[flutter::EncodableValue("killedProcesses")] = killed_list;
    resp[flutter::EncodableValue("remainingLocks")] = remaining_list;
    return resp;
  }

  auto remaining = QueryLockingProcessesInternal(path);
  remaining_list = EncodeLockingProcesses(remaining);

  if (schedule_on_reboot) {
    if (::MoveFileExW(path.c_str(), nullptr, MOVEFILE_DELAY_UNTIL_REBOOT) !=
        FALSE) {
      resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(true);
      resp[flutter::EncodableValue("status")] =
          flutter::EncodableValue("scheduled_reboot");
      resp[flutter::EncodableValue("scheduledOnReboot")] =
          flutter::EncodableValue(true);
      resp[flutter::EncodableValue("killedProcesses")] = killed_list;
      resp[flutter::EncodableValue("remainingLocks")] = remaining_list;
      return resp;
    }
    DWORD err = ::GetLastError();
    std::string err_msg =
        err == ERROR_ACCESS_DENIED
            ? "Scheduling delete on reboot requires administrator privileges"
            : "Failed to schedule delete on reboot";
    resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(false);
    resp[flutter::EncodableValue("status")] =
        flutter::EncodableValue(err == ERROR_ACCESS_DENIED ? "need_admin" : "locked");
    resp[flutter::EncodableValue("scheduledOnReboot")] =
        flutter::EncodableValue(false);
    resp[flutter::EncodableValue("error")] = flutter::EncodableValue(err_msg);
    resp[flutter::EncodableValue("killedProcesses")] = killed_list;
    resp[flutter::EncodableValue("remainingLocks")] = remaining_list;
    return resp;
  }

  std::string err_msg =
      remaining.empty()
          ? "Failed to delete (may be locked by elevated/system process)"
          : "Path is still locked by remaining processes";
  resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(false);
  resp[flutter::EncodableValue("status")] = flutter::EncodableValue("locked");
  resp[flutter::EncodableValue("scheduledOnReboot")] =
      flutter::EncodableValue(false);
  resp[flutter::EncodableValue("error")] = flutter::EncodableValue(err_msg);
  resp[flutter::EncodableValue("killedProcesses")] = killed_list;
  resp[flutter::EncodableValue("remainingLocks")] = remaining_list;
  return resp;
}

bool DropHubChannel::OpenInExplorer(const std::wstring& path) {
  if (path.empty()) return false;
  DWORD attrs = ::GetFileAttributesW(path.c_str());
  if (attrs != INVALID_FILE_ATTRIBUTES &&
      (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    HINSTANCE res =
        ::ShellExecuteW(hwnd_, L"open", path.c_str(), nullptr, nullptr, SW_SHOW);
    return reinterpret_cast<INT_PTR>(res) > 32;
  }
  std::wstring params = L"/select,\"" + path + L"\"";
  HINSTANCE res = ::ShellExecuteW(hwnd_, L"open", L"explorer.exe",
                                  params.c_str(), nullptr, SW_SHOW);
  return reinterpret_cast<INT_PTR>(res) > 32;
}
