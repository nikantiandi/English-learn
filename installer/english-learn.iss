#define MyAppName "English-learn"
#ifndef MyAppVersion
  #define MyAppVersion "1.2.0"
#endif
#define MyAppPublisher "English-learn"
#define MyAppExeName "bilisub_studio.exe"
#define MyAppId "{{B7C4D9E2-4F61-4E73-9B0D-84E2F0A6C111}"

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppMutex=EnglishLearnStudioSingleInstanceMutex
CloseApplications=yes
RestartApplications=no
DefaultDirName={localappdata}\Programs\English-learn
DefaultGroupName=English-learn
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
DisableProgramGroupPage=yes
OutputDir=..\dist
OutputBaseFilename=English-learn-setup-{#MyAppVersion}
UninstallDisplayIcon={app}\{#MyAppExeName}

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加任务:"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Excludes: "*.exp,*.lib,*.pdb"; Flags: recursesubdirs createallsubdirs ignoreversion
#ifdef BackendDir
Source: "{#BackendDir}\*"; DestDir: "{app}\backend"; Flags: recursesubdirs createallsubdirs ignoreversion
#endif

[Icons]
Name: "{group}\English-learn"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\卸载 English-learn"; Filename: "{uninstallexe}"
Name: "{autodesktop}\English-learn"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "启动 English-learn"; Flags: nowait postinstall skipifsilent

[Code]
#ifndef BackendDir
var
  BackendDirPage: TInputDirWizardPage;

function LoadExistingBackendPath(): String;
var
  PointerFile: String;
  RawBytes: AnsiString;
  Decoded: String;
  LineEnd: Integer;
begin
  Result := ExpandConstant('{localappdata}\BiliSub');
  PointerFile := ExpandConstant('{userappdata}\English-learn\backend_path.txt');
  if FileExists(PointerFile) and LoadStringFromFile(PointerFile, RawBytes) then
  begin
    Decoded := Utf8ToString(RawBytes);
    LineEnd := Pos(#10, Decoded);
    if LineEnd > 0 then
      Decoded := Copy(Decoded, 1, LineEnd - 1);
    Decoded := Trim(Decoded);
    if (Length(Decoded) > 0) and (Decoded[1] = #$FEFF) then
      Delete(Decoded, 1, 1);
    Decoded := Trim(Decoded);
    if Decoded <> '' then
      Result := Decoded;
  end;
end;

procedure InitializeWizard;
begin
  BackendDirPage := CreateInputDirPage(
    wpSelectDir,
    'BiliSub 后端目录',
    '请选择已安装的 BiliSub 后端目录。',
    '生成精听材料时需要 BiliSub 目录中的 Python 环境与 main.py。尚未安装后端时可保留默认路径，阅读与考研练习无需后端即可使用。',
    False,
    ''
  );
  BackendDirPage.Add('BiliSub 目录');
  BackendDirPage.Values[0] := LoadExistingBackendPath();
end;
#endif

procedure CurStepChanged(CurStep: TSetupStep);
var
  DataDir: String;
  BackendPath: String;
begin
  if CurStep = ssPostInstall then
  begin
    DataDir := ExpandConstant('{userappdata}\English-learn');
    ForceDirectories(DataDir);
#ifdef BackendDir
    BackendPath := ExpandConstant('{app}\backend');
#else
    BackendPath := Trim(BackendDirPage.Values[0]);
#endif
    if BackendPath <> '' then
      SaveStringToUTF8File(DataDir + '\backend_path.txt', BackendPath, False);
  end;
end;
