; 飞扬娘桌面助手 - Windows 安装程序（Inno Setup 6.5+）
;
; 由 tool/build_installer.ps1 调用：
;   ISCC.exe /DMyAppVersion=0.1.0 /DMyVersion4=0.1.0.0 tool\installer\FeiyangPet.iss
;
; 默认按当前用户安装到 %LOCALAPPDATA%\Programs\Feiyang Pet，不需要管理员权限。
; 卸载时保留用户课表、设置与暂存路径，只移除程序、快捷方式、自启项和卸载登记。

#ifndef MyAppVersion
  #define MyAppVersion "0.1.0"
#endif
#ifndef MyVersion4
  #define MyVersion4 "0.1.0.0"
#endif
#ifndef MyArchAllowed
  ; x64 构建：x64compatible；Windows ARM64 构建：arm64
  #define MyArchAllowed "x64compatible"
#endif
#ifndef MyArchMode
  #define MyArchMode "x64compatible"
#endif
#ifndef MyOutputSuffix
  ; x64 保持原文件名；ARM64 构建由构建脚本传入 -arm64
  #define MyOutputSuffix ""
#endif

#define MyAppName "飞扬娘桌面助手"
#define MyAppPublisher "Feiyang Pet"
#define MyAppURL "https://github.com/gkxqh/Feiyang_pet"
#define MyAppExeName "feiyang_pet.exe"
#define MyStageDir "..\..\build\release\FeiyangPet"

[Setup]
AppId={{7C5E3395-6E42-4B3A-A82B-5D6C0E5E4C91}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppComments=住在桌面角落的川大课表与工具箱搭档
VersionInfoVersion={#MyVersion4}
VersionInfoProductVersion={#MyAppVersion}
VersionInfoProductName={#MyAppName}
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} 安装程序
VersionInfoCopyright=Copyright (C) 2026 Feiyang Pet
DefaultDirName={localappdata}\Programs\Feiyang Pet
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
MinVersion=10.0.17763
ArchitecturesAllowed={#MyArchAllowed}
ArchitecturesInstallIn64BitMode={#MyArchMode}
OutputDir=..\..\dist
OutputBaseFilename=FeiyangPet-Setup-{#MyAppVersion}{#MyOutputSuffix}
SetupLogging=yes
SetupMutex=FeiyangPetSetup
WizardStyle=modern
WizardImageFile=assets\wizard.bmp
WizardSmallImageFile=assets\wizard-small.bmp
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName} {#MyAppVersion}
LicenseFile=..\..\LICENSE
Compression=lzma2/ultra64
SolidCompression=yes
CloseApplications=yes
CloseApplicationsFilter={#MyAppExeName},csmark_remover.exe
RestartApplications=no
RestartIfNeededByRun=no
AllowNoIcons=yes
UsePreviousAppDir=yes
UsePreviousTasks=yes
ShowLanguageDialog=no
DisableReadyMemo=no
DisableWelcomePage=no

[Languages]
Name: "chinesesimp"; MessagesFile: "languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加任务："; Flags: checkedonce
Name: "autostart"; Description: "登录 Windows 时自动启动飞扬娘（可随时在应用设置中关闭）"; GroupDescription: "附加任务："; Flags: unchecked

[Files]
; 整个发布目录都是自包含的：Flutter DLL/数据、PDF 去水印 worker 与许可文本。
Source: "{#MyStageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Comment: "启动飞扬娘桌面助手"
Name: "{group}\卸载 {#MyAppName}"; Filename: "{uninstallexe}"; Comment: "卸载飞扬娘桌面助手"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Comment: "住在桌面角落的川大课表与工具箱搭档"; Tasks: desktopicon

[Registry]
; 与应用内 AutostartService 使用同一个值名，避免出现两条重复的开机启动项。
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "FeiyangPet"; ValueData: """{app}\{#MyAppExeName}"""; Tasks: autostart; Flags: uninsdeletevalue

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "启动飞扬娘桌面助手"; Flags: nowait postinstall skipifsilent
Filename: "{#MyAppURL}"; Description: "访问项目主页"; Flags: shellexec postinstall skipifsilent unchecked

[UninstallDelete]
; 仅删除安装器自己存放的版本清单与空目录；不触碰 %APPDATA% 下的用户数据。
Type: files; Name: "{app}\version.json"

[Code]
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
  begin
    { 用户可能在应用内开启过开机自启，这里一并清理同一个 Run 值。 }
    RegDeleteValue(
      HKCU,
      'Software\Microsoft\Windows\CurrentVersion\Run',
      'FeiyangPet'
    );
  end;
end;
