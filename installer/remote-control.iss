; Remote Control Windows kurulum paketi (ADR-0032). Derleme: installer\build.ps1
; (ISCC /DAppVersion=<sürüm> /DStageDir=<aşama klasörü>). rc-service çıkış kodları:
; 0 tamam, 1 diğer, 3 kurulu değil, 4 silinmek üzere işaretli, 5 yönetici gerekli, 6 zaten kurulu
; (windows-agent/cmd/rc-service exitCode).

#ifndef AppVersion
  #error AppVersion verilmeli: installer\build.ps1 ile derleyin
#endif
#ifndef StageDir
  #define StageDir "stage"
#endif

[Setup]
AppId={{8F3B2C1E-6A4D-4E8B-9C2F-7D1E5A3B9C40}
AppName=Remote Control
AppVersion={#AppVersion}
AppVerName=Remote Control {#AppVersion}
AppPublisher=Remote Control
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\RemoteControl
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputBaseFilename=RemoteControl-Setup-{#AppVersion}
SetupIconFile=..\desktop-app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\app\rc_desktop.exe
UninstallDisplayName=Remote Control
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
; Açık masaüstü uygulaması dosyaları kilitlemesin (Yeniden Başlatma Yöneticisi kapatır).
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"

[Tasks]
Name: "desktopicon"; Description: "Masaüstü kısayolu oluştur"; Flags: unchecked
Name: "defender"; Description: "Kurulum klasörünü Microsoft Defender taramasından hariç tut (yalnız bu klasör). Program imzasız ve ekranı yakalayıp fare/klavye gönderdiği için Defender onu yanlışlıkla uzaktan erişim aracı sanıp engelleyebilir; engellenirse bunu seçin."; GroupDescription: "Microsoft Defender:"; Flags: unchecked

[Files]
; rc-service.exe ayrı: kurulumdan önce eski servisi kaldırmak için geçici klasöre de çıkarılır.
Source: "{#StageDir}\rc-service.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\*"; DestDir: "{app}"; Excludes: "\rc-service.exe"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Remote Control"; Filename: "{app}\app\rc_desktop.exe"
Name: "{autodesktop}\Remote Control"; Filename: "{app}\app\rc_desktop.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\app\rc_desktop.exe"; Description: "Remote Control'ü aç"; Flags: nowait postinstall skipifsilent runasoriginaluser

[Code]
const
  DefenderMarker = 'defender-exclusion';

function ServiceMessage(Code: Integer): String;
begin
  case Code of
    4: Result := 'Eski servis kaydı silinmeyi bekliyor. Bilgisayarı yeniden başlatıp kurulumu tekrar çalıştırın.';
    5: Result := 'Servis işlemi yönetici yetkisi istiyor.';
  else
    Result := 'Servis işlemi başarısız oldu (kod ' + IntToStr(Code) + '). Ayrıntı: Olay Görüntüleyicisi ve ' +
      ExpandConstant('{commonappdata}') + '\RemoteControl\logs\service.log';
  end;
end;

function RunService(Exe, Cmd: String): Integer;
begin
  if not Exec(Exe, Cmd, '', SW_HIDE, ewWaitUntilTerminated, Result) then
    Result := 1;
end;

function RunPowerShell(Command: String): Boolean;
var
  Code: Integer;
begin
  Result := Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "' + Command + '"',
    '', SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0);
end;

function ExclusionCommand(Verb: String): String;
begin
  Result := Verb + '-MpPreference -ExclusionPath ''' + ExpandConstant('{app}') + '''';
end;

// Kurulu servis (geliştirme klasöründen kurulmuş olsa da) dosyalar kopyalanmadan kaldırılır;
// eşleşmeler ve kimlik %ProgramData%'da olduğu için korunur.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Code: Integer;
begin
  Result := '';
  ExtractTemporaryFile('rc-service.exe');
  Code := RunService(ExpandConstant('{tmp}\rc-service.exe'), 'uninstall');
  if (Code <> 0) and (Code <> 3) then
    Result := 'Kurulu Remote Control servisi kaldırılamadı. ' + ServiceMessage(Code);
end;

procedure ApplyDefender();
var
  Marker: String;
begin
  Marker := ExpandConstant('{app}\' + DefenderMarker);
  if WizardIsTaskSelected('defender') then
  begin
    if RunPowerShell(ExclusionCommand('Add')) then
      SaveStringToFile(Marker, ExpandConstant('{app}'), False)
    else
      SuppressibleMsgBox('Defender istisnası eklenemedi (Defender kapalı ya da başka bir virüs koruması kullanılıyor olabilir). Kurulum sürüyor.',
        mbInformation, MB_OK, IDOK);
  end
  else if FileExists(Marker) then
  begin
    // Önceki kurulumda eklenmişti, bu kez seçilmedi: kaldırılır.
    RunPowerShell(ExclusionCommand('Remove'));
    DeleteFile(Marker);
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Code: Integer;
begin
  if CurStep = ssPostInstall then
  begin
    // İstisna servis başlamadan: Defender ilk çalıştırmada engellemesin.
    ApplyDefender();
    Code := RunService(ExpandConstant('{app}\rc-service.exe'), 'install');
    if Code <> 0 then
      SuppressibleMsgBox('Remote Control servisi kurulamadı. ' + ServiceMessage(Code), mbError, MB_OK, IDOK);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Code: Integer;
  Data: String;
begin
  if CurUninstallStep = usUninstall then
  begin
    Code := RunService(ExpandConstant('{app}\rc-service.exe'), 'uninstall');
    if (Code <> 0) and (Code <> 3) then
      SuppressibleMsgBox('Servis kaldırılamadı. ' + ServiceMessage(Code), mbError, MB_OK, IDOK);
    if FileExists(ExpandConstant('{app}\' + DefenderMarker)) then
    begin
      RunPowerShell(ExclusionCommand('Remove'));
      DeleteFile(ExpandConstant('{app}\' + DefenderMarker));
    end;
  end;
  if CurUninstallStep = usPostUninstall then
  begin
    Data := ExpandConstant('{commonappdata}\RemoteControl');
    // Varsayılan: koru (yeniden kurulumda eşleşmeler kalır); sessiz kaldırmada da korunur.
    if DirExists(Data) and (SuppressibleMsgBox(
      'Ayarlar, cihaz kimliği, eşleşmeler ve loglar silinsin mi?' + #13#10#13#10 +
      Data + #13#10#13#10 +
      'Hayır derseniz yeniden kurduğunuzda eşleşmeler kalır.',
      mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDNO) = IDYES) then
      DelTree(Data, True, True, True);
  end;
end;
