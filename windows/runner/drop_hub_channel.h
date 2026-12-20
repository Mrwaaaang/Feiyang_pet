#ifndef RUNNER_DROP_HUB_CHANNEL_H_
#define RUNNER_DROP_HUB_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <shellapi.h>

#include <memory>
#include <string>
#include <vector>

class DropHubChannel {
 public:
  DropHubChannel(flutter::BinaryMessenger* messenger, HWND hwnd);
  ~DropHubChannel();

  // Registers an OLE IDropTarget on an additional HWND (e.g. child Flutter view).
  void RegisterDropTarget(HWND target_hwnd);

  // Handles WM_DROPFILES fallback from the host HWND and notifies Dart.
  void HandleDropFiles(HDROP hdrop);

  // Invoked by DropHubTarget when files enter, leave, or drop onto the window.
  void NotifyDragState(bool entering, int file_count);
  void NotifyFilesDropped(const std::vector<std::wstring>& paths);

  // Invoked when a second instance of the app attempts to launch.
  void NotifySecondInstance();

 private:
  void RevokeDropTargets();
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::string StartDragOut(const std::vector<std::wstring>& paths);
  bool CopyFilesToClipboard(const std::vector<std::wstring>& paths);
  flutter::EncodableList ReadClipboardFiles();
  flutter::EncodableList PickFiles();
  flutter::EncodableList GetLockingProcesses(const std::wstring& path);
  bool TerminateTargetProcess(DWORD pid);
  flutter::EncodableMap ForceDeletePath(const std::wstring& path,
                                        bool unlock_processes,
                                        bool shred_content,
                                        bool schedule_on_reboot);
  bool OpenInExplorer(const std::wstring& path);

  HWND hwnd_;
  std::vector<HWND> drop_targets_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_DROP_HUB_CHANNEL_H_
