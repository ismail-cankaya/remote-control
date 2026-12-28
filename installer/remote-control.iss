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
; Kurulum bitince Explorer'a SHCNE_ASSOCCHANGED gider: exe aynı yolda değişince görev çubuğu ve
; kısayollar önbellekteki eski simgeyi göstermesin.
ChangesAssociations=yes

[Languages]
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"

[Tasks]
Name: "desktopicon"; Description: "Masaüstü kısayolu oluştur"; Flags: unchecked
Name: "defender"; Description: "Kurulum klasörünü Microsoft Defender taramasından hariç tut (yalnız bu klasör). Program imzasız ve ekranı yakalayıp fare/klavye gönderdiği için Defender onu yanlışlıkla uzaktan erişim aracı sanıp engelleyebilir; engellenirse bunu seçin."; GroupDescription: "Microsoft Defender:"; Flags: unchecked
; Eklentiler (ADR-0100) varsayılan işaretli. Uygulama içinden güncellemede sayfa görünmez: sorulmadan
; kurulmasınlar diye görevler orada yoktur. İşareti kaldırmak kurulu eklentiyi kaldırmaz.
Name: "digitalbalance"; Description: "Dijital denge'yi indir ve kur (yaklaşık 9 MB). Bu bilgisayarda geçen süreyi sayar ve koyduğunuz sınırları uygular. Kurmak yeni sınır koymaz; önceden koyduğunuz sınırlar varsa geri gelir."; GroupDescription: "Eklentiler (kuruluysa güncellenir; sonradan uygulamadan da kurulabilir):"; Check: not IsAppUpdate
Name: "networkguard"; Description: "Güvenlik ağı'nı indir ve kur. Seçtiğiniz siteleri bu bilgisayarda kapatır. Kurmak tek başına hiçbir siteyi kapatmaz; kuralları seçtiğiniz yönetici belirler."; GroupDescription: "Eklentiler (kuruluysa güncellenir; sonradan uygulamadan da kurulabilir):"; Check: not IsAppUpdate
Name: "gamepad"; Description: "Oyun kolu sürücüsünü indir ve kur (telefonu oyun kolu olarak kullanmak için; yaklaşık 40 MB). usbip-win2 ve VIIPER resmî GitHub sayfalarından indirilir. Kurulurken USB aygıtları kısa süre kopabilir ve sonunda bilgisayarı yeniden başlatmanız gerekir. Sürücü Windows çekirdeğinde çalışır; hatalı bir sürüm mavi ekrana yol açabilir. Sonradan Ayarlar'dan da kurulabilir."; GroupDescription: "Oyun kolu:"; Flags: unchecked; Check: PadDriverMissing

[Files]
; rc-service.exe ayrı: kurulumdan önce eski servisi kaldırmak için geçici klasöre de çıkarılır.
Source: "{#StageDir}\rc-service.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\*"; DestDir: "{app}"; Excludes: "\rc-service.exe,\app\rc_camera.dll"; Flags: ignoreversion recursesubdirs createallsubdirs

; Sanal kameranın COM kaynağı (ADR-0061). Bir uygulama kamerayı kullanırken Windows'un kamera
; hizmeti dosyayı açık tutar: değiştirme ve silme gerekirse yeniden başlatmaya kalır.
Source: "{#StageDir}\app\rc_camera.dll"; DestDir: "{app}\app"; Flags: ignoreversion restartreplace uninsrestartdelete

[Registry]
; Kamera hizmeti LocalService olarak çalışır: kayıt HKLM'de olmalı. Kimlik:
; desktop-app/windows/virtual_camera/camera_ids.h. Windows 10'da sanal kamera yoktur.
Root: HKLM64; Subkey: "Software\Classes\CLSID\{{5F0D7C1E-2B64-4C0A-9C3E-718AD426B953}"; ValueType: string; ValueData: "Remote Control Kamera"; Flags: uninsdeletekey; MinVersion: 10.0.22000
Root: HKLM64; Subkey: "Software\Classes\CLSID\{{5F0D7C1E-2B64-4C0A-9C3E-718AD426B953}\InprocServer32"; ValueType: string; ValueData: "{app}\app\rc_camera.dll"; Flags: uninsdeletekey; MinVersion: 10.0.22000
Root: HKLM64; Subkey: "Software\Classes\CLSID\{{5F0D7C1E-2B64-4C0A-9C3E-718AD426B953}\InprocServer32"; ValueType: string; ValueName: "ThreadingModel"; ValueData: "Both"; MinVersion: 10.0.22000

[InstallDelete]
; 5.5.0'a kadarki paketlere yanlışlıkla giren C++ test programları.
Type: files; Name: "{app}\app\*_test.exe"

[UninstallDelete]
; İndirilen VIIPER ve kurulum durumu. usbip-win2 ayrı bir programdır; Windows'un uygulama
; listesinden kaldırılır.
Type: filesandordirs; Name: "{app}\drivers"
Type: filesandordirs; Name: "{app}\netguard-setup"
Type: filesandordirs; Name: "{app}\digitalbalance-setup"
Type: filesandordirs; Name: "{app}\update"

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

var
  // PrepareToInstall'da kaldırılan servisin exe'si; kurulum ssPostInstall'a ulaşmadan
  // biterse (iptal, kopyalama hatası) servis bununla geri kurulur.
  OldServiceExe: String;
  ServiceRemoved: Boolean;
  ServiceReplaced: Boolean;
  // Kol sürücüsü yeniden başlatma istiyor (rc-service çıkış kodu 10).
  PadNeedsRestart: Boolean;

// Kayıtlı servisin exe yolu (ImagePath: "C:\...\rc-service.exe" run); yoksa ''.
function ServiceImagePath(): String;
var
  Raw: String;
  P: Integer;
begin
  Result := '';
  if not RegQueryStringValue(HKLM, 'SYSTEM\CurrentControlSet\Services\RemoteControlAgent', 'ImagePath', Raw) then
    Exit;
  Raw := Trim(Raw);
  if (Length(Raw) > 0) and (Raw[1] = '"') then
  begin
    Delete(Raw, 1, 1);
    P := Pos('"', Raw);
    if P > 0 then
      Result := Copy(Raw, 1, P - 1);
  end
  else
  begin
    P := Pos(' ', Raw);
    if P > 0 then
      Result := Copy(Raw, 1, P - 1)
    else
      Result := Raw;
  end;
end;

// Uygulama içinden güncelleme (ADR-0094): rc-service sessiz kipte başlatır. Biten kurulumdan sonra
// uygulamayı kullanıcının kendi hesabıyla oturum yardımcısı (rc-session) yeniden açar.
function IsAppUpdate(): Boolean;
begin
  Result := ExpandConstant('{param:RCUPDATE|0}') = '1';
end;

// Kurulu servis (geliştirme klasöründen kurulmuş olsa da) dosyalar kopyalanmadan kaldırılır;
// eşleşmeler ve kimlik %ProgramData%'da olduğu için korunur.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Code: Integer;
begin
  Result := '';
  if IsAppUpdate() then
    // Pencere kapalıyken de saat yanında çalışıyor olabilir; dosyaları kilitlemesin.
    Exec(ExpandConstant('{app}\app\rc_desktop.exe'), '--quit', '', SW_HIDE, ewWaitUntilTerminated, Code);
  OldServiceExe := ServiceImagePath();
  ExtractTemporaryFile('rc-service.exe');
  Code := RunService(ExpandConstant('{tmp}\rc-service.exe'), 'uninstall');
  if Code = 0 then
    ServiceRemoved := True
  else if Code <> 3 then
    Result := 'Kurulu Remote Control servisi kaldırılamadı. ' + ServiceMessage(Code);
end;

// Kurulum iptal edildi ya da yarıda kaldıysa (Inno dosyaları geri alır, servis kaydını
// almaz) kaldırılan servis eski exe'siyle geri kurulur: uzaktan yönetilen PC erişilemez kalmasın.
procedure DeinitializeSetup();
var
  Code: Integer;
begin
  if ServiceRemoved and not ServiceReplaced and (OldServiceExe <> '') and FileExists(OldServiceExe) then
  begin
    Code := RunService(OldServiceExe, 'install');
    if Code <> 0 then
      SuppressibleMsgBox('Kurulum tamamlanmadı ve önceki Remote Control servisi geri kurulamadı. ' +
        ServiceMessage(Code), mbError, MB_OK, IDOK);
  end;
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

// usbip-win2 kurulu değilse kol seçeneği görünür (kayıt anahtarı kurulum programının AppId'si).
function PadDriverMissing(): Boolean;
begin
  Result := not RegKeyExists(HKLM64,
    'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{199505b0-b93d-4521-a8c7-897818e0205a}_is1') or
    not FileExists(ExpandConstant('{autopf}\RemoteControl\drivers\viiper.exe'));
end;

function PadDriverMessage(Code: Integer): String;
begin
  case Code of
    11: Result := 'Dosyalar indirilemedi; internet bağlantısını denetleyin.';
    12: Result := 'İndirilen dosya güvenlik denetiminden geçmedi.';
    13: Result := 'Sürücünün kurulum programı hata verdi.';
    14: Result := 'Başka bir sürücü kurulumu sürüyor.';
  else
    Result := 'Kurulum tamamlanamadı (kod ' + IntToStr(Code) + ').';
  end;
end;

// Uygulamanın ayarlarındaki "Kur" ile aynı komut (ADR-0044). Hata Remote Control kurulumunu bozmaz.
procedure InstallPadDriver();
var
  Code: Integer;
  Page: TOutputMarqueeProgressWizardPage;
begin
  if not WizardIsTaskSelected('gamepad') then
    Exit;
  Page := CreateOutputMarqueeProgressPage('Oyun kolu sürücüsü',
    'Sürücü indiriliyor ve kuruluyor. Bağlantı hızına göre birkaç dakika sürebilir.');
  Page.Show;
  try
    Page.Animate;
    Code := RunService(ExpandConstant('{app}\rc-service.exe'), 'install-gamepad-driver');
  finally
    Page.Hide;
  end;
  if Code = 10 then
    PadNeedsRestart := True
  else if Code <> 0 then
    SuppressibleMsgBox('Remote Control kuruldu ama oyun kolu sürücüsü kurulamadı. ' + PadDriverMessage(Code) + #13#10#13#10 +
      'Sonra yeniden denemek için: Ayarlar > Bu PC''ye erişim > Oyun kolu sürücüsü.',
      mbInformation, MB_OK, IDOK);
end;

// rc-service plugins.go'daki çıkış kodları.
function PluginMessage(Code: Integer): String;
begin
  case Code of
    11: Result := 'İndirilemedi; internet bağlantısını denetleyin.';
    12: Result := 'İndirilen dosya beklenen dosya değil.';
    13: Result := 'Eklentinin kurulum programı hata verdi.';
    14: Result := 'Başka bir kurulum sürüyor.';
    15: Result := 'Bu sürüm indirme sayfasında bulunamadı.';
  else
    Result := 'Kurulum tamamlanamadı (kod ' + IntToStr(Code) + ').';
  end;
end;

// Uygulamadaki "Kur" ile aynı komut. Güncel eklentiye dokunmaz; hata Remote Control kurulumunu bozmaz.
procedure InstallPlugin(Task, Title, Cmd: String);
var
  Code: Integer;
  Page: TOutputMarqueeProgressWizardPage;
begin
  if not WizardIsTaskSelected(Task) then
    Exit;
  Page := CreateOutputMarqueeProgressPage(Title,
    'Eklenti indiriliyor ve kuruluyor. Bağlantı hızına göre birkaç dakika sürebilir.');
  Page.Show;
  try
    Page.Animate;
    Code := RunService(ExpandConstant('{app}\rc-service.exe'), Cmd);
  finally
    Page.Hide;
  end;
  if Code <> 0 then
    SuppressibleMsgBox('Remote Control kuruldu ama ' + Title + ' kurulamadı. ' + PluginMessage(Code) + #13#10#13#10 +
      'Sonra yeniden denemek için: Ayarlar > Bu PC''ye erişim > ' + Title + '.',
      mbInformation, MB_OK, IDOK);
end;

function NeedRestart(): Boolean;
begin
  Result := PadNeedsRestart;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Code: Integer;
begin
  if CurStep = ssPostInstall then
  begin
    // İstisna servis başlamadan: Defender ilk çalıştırmada engellemesin.
    ApplyDefender();
    // Dosyalar yerinde; bundan sonra eski servis geri kurulmaz (yeni exe kurulur).
    ServiceReplaced := True;
    Code := RunService(ExpandConstant('{app}\rc-service.exe'), 'install');
    if Code <> 0 then
      SuppressibleMsgBox('Remote Control servisi kurulamadı. ' + ServiceMessage(Code), mbError, MB_OK, IDOK);
    InstallPlugin('digitalbalance', 'Dijital denge', 'install-digital-balance');
    InstallPlugin('networkguard', 'Güvenlik ağı', 'install-network-guard');
    InstallPadDriver();
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Code: Integer;
  Data: String;
begin
  if CurUninstallStep = usUninstall then
  begin
    // Uygulama penceresi kapalıyken de saat yanında çalışıyor olabilir (ADR-0039).
    Exec(ExpandConstant('{app}\app\rc_desktop.exe'), '--quit', '', SW_HIDE, ewWaitUntilTerminated, Code);
    RegDeleteValue(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\CurrentVersion\Run', 'RemoteControl');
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
