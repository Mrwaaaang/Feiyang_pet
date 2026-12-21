; 飞扬娘桌面助手安装版：把 package_release.ps1 暂存好的绿色包打成单文件安装程序。
; 由 tool\build_installer.ps1 传入 /DMyAppVersion 调用，不建议在 IDE 里直接编译。
;
; 卸载以「不留残留」为目标：安装文件、快捷方式与卸载注册表项交给 Inno 安装日志精确
; 删除（不要通配符清空 {app}，官方文档明确反对）；[Code] 只负责应用在运行期写到
; 别处的痕迹，清单与依据见 docs/DECISIONS.md 的 ADR-016。

#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif
#ifndef MyArch
  ; x64 或 arm64；由 tool\build_installer.ps1 按本机架构传入
  #define MyArch "x64"
#endif
#ifndef MyArchAllowed
  #define MyArchAllowed "x64compatible"
#endif
#ifndef MyArchMode
  #define MyArchMode "x64compatible"
#endif

#define MyAppName "飞扬娘桌面助手"
#define MyAppExeName "feiyang_pet.exe"
#define MyAppPublisher "feiyang"
#define MyAppURL "https://github.com/gkxqh/Feiyang_pet"
; AppId 发布后不要再改，升级安装靠它识别为同一个应用。
#define MyAppGuid "8F6E3D2A-4B1C-4E9A-9D2B-7C5A1E3F0B42"
#define MyAppId "{{" + MyAppGuid + "}"
#define MyUninstallKey "Software\Microsoft\Windows\CurrentVersion\Uninstall\{{" + MyAppGuid + "}_is1"

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}/releases
VersionInfoVersion={#MyAppVersion}
VersionInfoProductVersion={#MyAppVersion}
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} 安装程序
VersionInfoProductName={#MyAppName}
DefaultDirName={autopf}\Feiyang Pet
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
UninstallDisplayName={#MyAppName}
UninstallDisplayIcon={app}\{#MyAppExeName}
; 仅当前用户安装：不弹 UAC，装到 %LOCALAPPDATA%\Programs，注册表只写 HKCU。
PrivilegesRequired=lowest
; 默认 x64 兼容包；ARM64 原生构建由构建脚本传入 arm64 常量。
ArchitecturesAllowed={#MyArchAllowed}
ArchitecturesInstallIn64BitMode={#MyArchMode}
MinVersion=10.0
OutputDir=..\..\build\release
OutputBaseFilename=FeiyangPet-v{#MyAppVersion}-windows-{#MyArch}-Setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
; 向导「许可协议」页：中文摘要在前、AGPL-3.0 英文原文在后（license.txt 为 UTF-8 BOM，保证中文渲染）。
LicenseFile=license.txt
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; 安装前由 PrepareToInstall 先礼貌关闭旧版本，这里是文件仍被占用时的兜底。
CloseApplications=yes
RestartApplications=no

; 官方安装包不再附带简体中文，随仓库带上社区翻译（同版本 issrc 的 Unofficial 目录）。
[Languages]
Name: "chinesesimplified"; MessagesFile: "ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "..\..\build\release\FeiyangPet-v{#MyAppVersion}-windows-{#MyArch}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  // 与 lib/core/autostart_service.dart 保持一致：开机自启写在这个值里。
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RunValueName = 'FeiyangPet';
  // 与 windows/runner/Runner.rc 的 CompanyName / ProductName 对应：
  // path_provider 据此推导出应用数据目录 %APPDATA%\feiyang\Feiyang Pet。
  DataDir = '{userappdata}\feiyang';
  // 与 lib/schedule/scu_online_schedule_service.dart 的 _credentialName 保持一致。
  CredentialName = 'FeiyangPet.SCU.Schedule';
  // 与 lib/plugins/plugin_registry.dart 的插件根目录保持一致（协议见 docs/PLUGIN_PROTOCOL.md）。
  PluginDataDir = '{userappdata}\feiyang\Feiyang Pet\plugins';
  CRED_TYPE_GENERIC = 1;

  TH32CS_SNAPPROCESS = $00000002;
  PROCESS_QUERY_LIMITED_INFORMATION = $00001000;
  PROCESS_TERMINATE = $00000001;
  WM_CLOSE = $0010;

type
  TProcessEntry32W = record
    dwSize: DWORD;
    cntUsage: DWORD;
    th32ProcessID: DWORD;
    th32DefaultHeapID: LongWord;
    th32ModuleID: DWORD;
    cntThreads: DWORD;
    th32ParentProcessID: DWORD;
    pcPriClassBase: LongInt;
    dwFlags: DWORD;
    szExeFile: array[0..259] of WideChar;
  end;

function CreateToolhelp32Snapshot(dwFlags, th32ProcessID: DWORD): THandle;
  external 'CreateToolhelp32Snapshot@kernel32.dll stdcall';
function Process32FirstW(hSnapshot: THandle; var lppe: TProcessEntry32W): BOOL;
  external 'Process32FirstW@kernel32.dll stdcall';
function Process32NextW(hSnapshot: THandle; var lppe: TProcessEntry32W): BOOL;
  external 'Process32NextW@kernel32.dll stdcall';
function OpenProcess(dwDesiredAccess: DWORD; bInheritHandle: BOOL; dwProcessId: DWORD): THandle;
  external 'OpenProcess@kernel32.dll stdcall';
function QueryFullProcessImageNameW(hProcess: THandle; dwFlags: DWORD; lpExeName: String;
  var lpdwSize: DWORD): BOOL;
  external 'QueryFullProcessImageNameW@kernel32.dll stdcall';
function TerminateProcess(hProcess: THandle; uExitCode: LongWord): BOOL;
  external 'TerminateProcess@kernel32.dll stdcall';
function CloseHandle(hObject: THandle): BOOL;
  external 'CloseHandle@kernel32.dll stdcall';
function GetCurrentProcessId(): DWORD;
  external 'GetCurrentProcessId@kernel32.dll stdcall';
function GetTickCount(): LongWord;
  external 'GetTickCount@kernel32.dll stdcall';
function GetTempPathW(nBufferLength: DWORD; lpBuffer: String): DWORD;
  external 'GetTempPathW@kernel32.dll stdcall';
function CredDeleteW(TargetName: String; CredType: DWORD; Flags: DWORD): BOOL;
  external 'CredDeleteW@advapi32.dll stdcall';
function EnumWindows(lpEnumFunc: LongWord; lParam: LongWord): BOOL;
  external 'EnumWindows@user32.dll stdcall';
function GetWindowThreadProcessId(hWnd: LongWord; var lpdwProcessId: DWORD): DWORD;
  external 'GetWindowThreadProcessId@user32.dll stdcall';
function PostMessageW(hWnd: LongWord; Msg: LongWord; wParam: LongWord; lParam: LongWord): BOOL;
  external 'PostMessageW@user32.dll stdcall';

var
  // 卸载时是否连同本地数据（课表、设置、已记住的教务账号）一起删除。
  DeleteUserData: Boolean;
  // 安装包自身的来源路径，卸载启动时从注册表读回。
  InstallerSourceExe: String;
  // 卸载开始时是否存在快捷方式，决定收尾阶段要不要等系统补写备份。
  HadShortcuts: Boolean;
  // EnumWindows 回调要关闭的进程，PID 以十进制字符串表示。
  TargetPids: TArrayOfString;

function ProcessImagePath(Pid: DWORD): String;
var
  hProcess: THandle;
  Path: String;
  Size: DWORD;
begin
  Result := '';
  hProcess := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, Pid);
  if hProcess = 0 then Exit;
  Path := StringOfChar(#0, 1024);
  Size := 1024;
  if QueryFullProcessImageNameW(hProcess, 0, Path, Size) then
    Result := Copy(Path, 1, Pos(#0, Path) - 1);
  CloseHandle(hProcess);
end;

// 找出映像位于 BaseDir 之下的进程（桌宠本体装在 {app}；插件 worker 装在
// 用户数据目录的 plugins 子目录，卸载删数据前单独关闭，见 PluginDataDir）。
// 卸载器自己也在 {app} 下，必须排除。
function ProcessesUnder(BaseDir: String): TArrayOfString;
var
  Snapshot: THandle;
  Entry: TProcessEntry32W;
  Prefix, Pid: String;
  Pids: TArrayOfString;
begin
  SetArrayLength(Pids, 0);
  Prefix := Lowercase(AddBackslash(BaseDir));
  Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  Entry.dwSize := SizeOf(Entry);
  if Process32FirstW(Snapshot, Entry) then
    repeat
      Pid := IntToStr(Entry.th32ProcessID);
      if (Entry.th32ProcessID <> GetCurrentProcessId()) and
         (Pos(Prefix, Lowercase(ProcessImagePath(Entry.th32ProcessID))) = 1) then
      begin
        SetArrayLength(Pids, GetArrayLength(Pids) + 1);
        Pids[GetArrayLength(Pids) - 1] := Pid;
      end;
    until not Process32NextW(Snapshot, Entry);
  CloseHandle(Snapshot);
  Result := Pids;
end;

function EnumWindowsProc(Wnd: LongWord; lParam: LongWord): BOOL;
var
  Pid: DWORD;
  I: Integer;
begin
  Result := True;
  Pid := 0;
  GetWindowThreadProcessId(Wnd, Pid);
  for I := 0 to GetArrayLength(TargetPids) - 1 do
    if TargetPids[I] = IntToStr(Pid) then
    begin
      PostMessageW(Wnd, WM_CLOSE, 0, 0);
      Break;
    end;
end;

// 关闭从 BaseDir 运行的进程：先发 WM_CLOSE 让应用走正常退出流程（保存位置、移除
// 托盘图标、释放热键）；面板态下第一次只会收回桌宠，所以中途再补一次；仍不退出才
// 强制结束。只按安装目录圈定范围，不碰从别处运行的便携版或调试版。
procedure StopProcessesUnder(BaseDir: String);
var
  Pids: TArrayOfString;
  I: Integer;
  hProcess: THandle;
begin
  TargetPids := ProcessesUnder(BaseDir);
  if GetArrayLength(TargetPids) = 0 then Exit;
  Pids := TargetPids;
  EnumWindows(CreateCallback(@EnumWindowsProc), 0);
  for I := 1 to 12 do
  begin
    Sleep(200);
    if GetArrayLength(ProcessesUnder(BaseDir)) = 0 then Exit;
    if I = 3 then EnumWindows(CreateCallback(@EnumWindowsProc), 0);
  end;
  for I := 0 to GetArrayLength(Pids) - 1 do
  begin
    hProcess := OpenProcess(PROCESS_TERMINATE, False, StrToInt(Pids[I]));
    if hProcess <> 0 then
    begin
      TerminateProcess(hProcess, 0);
      CloseHandle(hProcess);
    end;
  end;
  Sleep(300);
end;

// Windows 11 为每个托盘图标在 NotifyIconSettings 下建一个以 exe 路径标识的子键。
procedure DeleteTrayIconSettings(ExePath: String);
var
  SubKeys: TArrayOfString;
  I: Integer;
  Key, Path: String;
begin
  if not RegGetSubkeyNames(HKCU, 'Control Panel\NotifyIconSettings', SubKeys) then Exit;
  for I := 0 to GetArrayLength(SubKeys) - 1 do
  begin
    Key := 'Control Panel\NotifyIconSettings\' + SubKeys[I];
    Path := '';
    if RegQueryStringValue(HKCU, Key, 'ExecutablePath', Path) then
      if CompareText(Path, ExePath) = 0 then
        RegDeleteKeyIncludingSubkeys(HKCU, Key);
  end;
end;

function StartsWithText(const S, Prefix: String): Boolean;
begin
  Result := Copy(Lowercase(S), 1, Length(Prefix)) = Lowercase(Prefix);
end;

function ContainsAny(const S: String; const Needles: TArrayOfString): Boolean;
var
  I: Integer;
  Lower: String;
begin
  Result := False;
  Lower := Lowercase(S);
  for I := 0 to GetArrayLength(Needles) - 1 do
    if (Needles[I] <> '') and (Pos(Lowercase(Needles[I]), Lower) > 0) then
    begin
      Result := True;
      Break;
    end;
end;

// 从 [{"a":..},{"a":..}] 形式的文本里删掉含有任一标记的顶层对象。条目内部没有嵌套
// 对象，以 '{"' 作为起点即可可靠切分；全部删完时返回 "[]"。
function RemoveJsonObjectsContaining(const Json: String; const Markers: TArrayOfString): String;
var
  P, Q: Integer;
  Elem: String;
begin
  Result := '';
  P := Pos('{"', Json);
  while P > 0 do
  begin
    Q := Pos('{"', Copy(Json, P + 1, Length(Json)));
    if Q > 0 then
      Q := Q + P;
    if Q > 0 then
      Elem := Copy(Json, P, Q - P)
    else
      Elem := Copy(Json, P, Length(Json));
    // 元素尾部带着与下一个元素之间的分隔符，去掉只留对象本身。
    while (Elem <> '') and (Elem[Length(Elem)] <> '}') do
      Elem := Copy(Elem, 1, Length(Elem) - 1);
    if not ContainsAny(Elem, Markers) then
    begin
      if Result <> '' then
        Result := Result + ', ';
      Result := Result + Elem;
    end;
    P := Q;
  end;
  Result := '[' + Result + ']';
end;

// 「记住我的应用」的备份列表：应用出现在「应用和功能」时记一条应用，开始菜单里的
// 入口出现或消失时各记一条磁贴。内容是 JSON 文本，只能按内容挑出本应用的条目。
// 返回值是删掉的磁贴条数——收尾阶段靠它判断系统的异步补写是否已经落地。
function DeleteAppListBackup(const InstallPrefix, AppGuid, AppName: String): Integer;
var
  BackupRoot: String;
  SubKeys, ValueNames, Markers: TArrayOfString;
  I, J: Integer;
  Key, Json, Trimmed: String;
begin
  Result := 0;
  BackupRoot := 'Software\Microsoft\Windows\CurrentVersion\AppListBackup';
  if not RegGetSubkeyNames(HKCU, BackupRoot, SubKeys) then Exit;
  for I := 0 to GetArrayLength(SubKeys) - 1 do
  begin
    Key := BackupRoot + '\' + SubKeys[I];
    if not RegGetValueNames(HKCU, Key, ValueNames) then Continue;
    for J := 0 to GetArrayLength(ValueNames) - 1 do
    begin
      if not RegQueryStringValue(HKCU, Key, ValueNames[J], Json) then Continue;
      if Pos('ListOfEventDrivenBackedUpTiles', SubKeys[I]) = 1 then
      begin
        SetArrayLength(Markers, 1);
        Markers[0] := InstallPrefix;
        if ContainsAny(Json, Markers) then
        begin
          RegDeleteKeyIncludingSubkeys(HKCU, Key);
          Result := Result + 1;
        end;
      end
      else if Pos('ListOfEventDrivenBackedUpApps', SubKeys[I]) = 1 then
      begin
        SetArrayLength(Markers, 2);
        Markers[0] := AppGuid + '}_is1';
        // 旧版安装包用过别的 AppId，按应用名一并认领。
        Markers[1] := '"appName":"' + AppName;
        Trimmed := RemoveJsonObjectsContaining(Json, Markers);
        if Trimmed = '[]' then
          RegDeleteKeyIncludingSubkeys(HKCU, Key)
        else if Trimmed <> Json then
          RegWriteStringValue(HKCU, Key, ValueNames[J], Trimmed);
      end;
    end;
  end;
end;

// 开始菜单会为每个快捷方式记一条历史：多字符串值，依次是快捷方式路径、目标、参数。
procedure DeleteStartMenuHistory(const Prefixes: TArrayOfString);
var
  HistoryKey, Data: String;
  ValueNames: TArrayOfString;
  I, J: Integer;
begin
  HistoryKey := 'Software\Microsoft\Windows\CurrentVersion\UFH\SHC';
  if not RegGetValueNames(HKCU, HistoryKey, ValueNames) then Exit;
  for I := 0 to GetArrayLength(ValueNames) - 1 do
    if RegQueryMultiStringValue(HKCU, HistoryKey, ValueNames[I], Data) then
      for J := 0 to GetArrayLength(Prefixes) - 1 do
        if StartsWithText(Data, Prefixes[J]) or
           (Pos(Lowercase(#0 + Prefixes[J]), Lowercase(Data)) > 0) then
        begin
          RegDeleteValue(HKCU, HistoryKey, ValueNames[I]);
          Break;
        end;
end;

// 系统会给运行过的 exe 记账：MuiCache、兼容性助手、开始菜单使用次数、跳转列表的
// 「值名」就是 exe 的完整路径（MuiCache 另带 .FriendlyAppName 之类后缀）。Geek / HiBit
// 会把这些搜出来算作注册表残留，这里删掉落在安装目录下的和安装包自身的条目。
procedure DeleteOsBookkeeping(const InstallPrefix, InstallerExe: String);
var
  Keys, Names: TArrayOfString;
  I, J: Integer;
  Base: String;
begin
  SetArrayLength(Keys, 6);
  Keys[0] := 'Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache';
  Keys[1] := 'Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Compatibility Assistant\Store';
  Keys[2] := 'Software\Microsoft\Windows\CurrentVersion\Explorer\FeatureUsage\AppSwitched';
  Keys[3] := 'Software\Microsoft\Windows\CurrentVersion\Explorer\FeatureUsage\ShowJumpView';
  Keys[4] := 'Software\Microsoft\Windows\CurrentVersion\Explorer\FeatureUsage\AppLaunch';
  Keys[5] := 'Software\Microsoft\Windows\CurrentVersion\Search\JumplistData';

  for J := 0 to GetArrayLength(Keys) - 1 do
  begin
    if not RegGetValueNames(HKCU, Keys[J], Names) then Continue;
    for I := 0 to GetArrayLength(Names) - 1 do
    begin
      Base := Names[I];
      // 去掉 .FriendlyAppName 之类后缀，还原出 exe 路径。
      if CompareText(Copy(Base, Length(Base) - 3, 4), '.exe') <> 0 then
        Base := Copy(Base, 1, RPos('.', Base) - 1);
      if StartsWithText(Base, InstallPrefix) or
         ((InstallerExe <> '') and (CompareText(Base, InstallerExe) = 0)) then
        RegDeleteValue(HKCU, Keys[J], Names[I]);
    end;
  end;
end;

procedure RemoveUserData();
var
  TempDir: String;
begin
  // %APPDATA%\feiyang\Feiyang Pet：配置、课表缓存、crash.log 与托盘图标；父目录为空时一并移除。
  DelTree(ExpandConstant(DataDir), True, True, True);
  RemoveDir(ExpandConstant(DataDir));
  // 应用支持目录不可用时，托盘图标会落到用户临时目录。
  TempDir := StringOfChar(#0, 260);
  GetTempPathW(260, TempDir);
  TempDir := Copy(TempDir, 1, Pos(#0, TempDir) - 1);
  if TempDir <> '' then
    DeleteFile(AddBackslash(TempDir) + 'feiyang_tray.ico');
  // 勾选「记住密码」后存进凭据管理器的教务账号。
  CredDeleteW(CredentialName, CRED_TYPE_GENERIC, 0);
end;

// Inno 写卸载键前会先删掉同名旧键，[Registry] 段放不住这个值，只能在安装收尾补写。
procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    RegWriteStringValue(HKCU, ExpandConstant('{#MyUninstallKey}'), 'InstallSourceExe',
      ExpandConstant('{srcexe}'));
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  StopProcessesUnder(ExpandConstant('{app}'));
end;

function InitializeUninstall(): Boolean;
begin
  InstallerSourceExe := '';
  RegQueryStringValue(HKCU, ExpandConstant('{#MyUninstallKey}'), 'InstallSourceExe',
    InstallerSourceExe);

  // 默认删得干干净净；交互卸载时给一次保留的机会，静默卸载用 /KEEPDATA=1 保留。
  DeleteUserData := True;
  if UninstallSilent then
  begin
    if ExpandConstant('{param:KEEPDATA|0}') = '1' then
      DeleteUserData := False;
  end
  else if MsgBox('是否同时删除本地课表、设置和已记住的教务账号？' + #13#10 + #13#10 +
      '选「否」会保留 ' + ExpandConstant(DataDir) + '，以后重装时可以继续使用。',
      mbConfirmation, MB_YESNO) = IDNO then
    DeleteUserData := False;
  Result := True;
end;

// 卸载清理主体：应用在运行期写到别处的痕迹。Inno 6.7 在删除卸载数据文件时就让
// 第一阶段进程退出，外部据此认为卸载已结束，所以这里的工作必须放在 usUninstall
// 里做完。WaitForBackup 为真时轮询等待系统的异步补写（见下方磁贴备份）。
procedure RemoveAppTraces(WaitForBackup: Boolean);
var
  ExePath, RunCommand, InstallPrefix: String;
  Prefixes: TArrayOfString;
  Found: Boolean;
  Clean, StartTick: LongWord;
begin
  ExePath := ExpandConstant('{app}\{#MyAppExeName}');
  InstallPrefix := AddBackslash(ExpandConstant('{app}'));

  // 自启项只在确实指向本次安装时才删，避免误伤从别处运行的便携版。
  RunCommand := '';
  if RegQueryStringValue(HKCU, RunKey, RunValueName, RunCommand) then
    if CompareText(RemoveQuotes(RunCommand), ExePath) = 0 then
      RegDeleteValue(HKCU, RunKey, RunValueName);

  DeleteTrayIconSettings(ExePath);
  DeleteOsBookkeeping(InstallPrefix, InstallerSourceExe);
  SetArrayLength(Prefixes, 2);
  Prefixes[0] := InstallPrefix;
  Prefixes[1] := AddBackslash(ExpandConstant('{group}'));
  DeleteStartMenuHistory(Prefixes);
  DeleteAppListBackup(InstallPrefix, '{#MyAppGuid}', '{#MyAppName}');

  // 系统在快捷方式消失后 2～4 秒才异步补写「磁贴已移除」的备份：删到之后
  // 再留 1 秒给可能陆续出现的后续条目；一直没出现则最多等 5 秒。按真实时间
  // 计时，因为每轮枚举注册表本身也有开销。
  if WaitForBackup and HadShortcuts then
  begin
    Found := False;
    Clean := 0;
    StartTick := GetTickCount();
    while GetTickCount() - StartTick < 5000 do
    begin
      Sleep(250);
      if DeleteAppListBackup(InstallPrefix, '{#MyAppGuid}', '{#MyAppName}') > 0 then
      begin
        Found := True;
        Clean := 0;
      end
      else if Found then
      begin
        Inc(Clean);
        if Clean >= 4 then Break;
      end;
    end;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
  begin
    // 快捷方式越早删越好：系统在它消失几秒后才异步补写「磁贴已移除」的备份，
    // 后面要轮询等它出现再删。
    HadShortcuts := FileExists(ExpandConstant('{group}\{#MyAppName}.lnk')) or
      FileExists(ExpandConstant('{autodesktop}\{#MyAppName}.lnk'));
    DeleteFile(ExpandConstant('{group}\{#MyAppName}.lnk'));
    DeleteFile(ExpandConstant('{autodesktop}\{#MyAppName}.lnk'));
    StopProcessesUnder(ExpandConstant('{app}'));
    // 插件 worker 不在 {app} 下：删数据前把它也关掉，避免占用导致清理失败。
    if DeleteUserData then
      StopProcessesUnder(ExpandConstant(PluginDataDir));
    RemoveAppTraces(True);
    if DeleteUserData then
      RemoveUserData();
  end
  else if CurUninstallStep = usPostUninstall then
    // 文件删完后补扫一遍，兜住比轮询窗口更晚才落地的记录；不等待。
    RemoveAppTraces(False);
end;
