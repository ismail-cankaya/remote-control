# Windows kurulum paketi derlemesi (ADR-0032): ajan + masaüstü uygulaması -> installer/stage/,
# Inno Setup betiği varsa -> installer/dist/RemoteControl-Setup-<sürüm>.exe.
# Sürüm uyuşmazlığında ya da herhangi bir adım hata verirse sıfır olmayan kodla çıkar.
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$stage = Join-Path $PSScriptRoot "stage"
$dist = Join-Path $PSScriptRoot "dist"

# 1. Sürüm: ajan (internal/version) tek kaynak; masaüstü uygulamasının pubspec sürümü aynı olmalı.
$goVersion = Select-String -Path (Join-Path $root "windows-agent\internal\version\version.go") -Pattern 'Version = "([0-9.]+)"'
if (-not $goVersion) { throw "Ajan sürümü okunamadı" }
$version = $goVersion.Matches[0].Groups[1].Value
$pub = Select-String -Path (Join-Path $root "desktop-app\pubspec.yaml") -Pattern '^version:\s*([0-9.]+)\+\d+'
if (-not $pub) { throw "desktop-app/pubspec.yaml sürümü okunamadı" }
if ($pub.Matches[0].Groups[1].Value -ne $version) {
    throw "Sürüm uyuşmuyor: ajan $version, desktop-app $($pub.Matches[0].Groups[1].Value)"
}
Write-Host "Sürüm: $version"

# 2. Ajan: vet, test (sürüm testi dahil), FFmpeg, derleme.
& (Join-Path $root "windows-agent\scripts\build.ps1")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 3. Masaüstü uygulaması.
Push-Location (Join-Path $root "desktop-app")
try {
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}

# 4. Aşama klasörü: kurulumdaki yerleşimin aynısı.
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force (Join-Path $stage "app") | Out-Null
$bin = Join-Path $root "windows-agent\bin"
foreach ($f in "rc-service.exe", "rc-session.exe", "ffmpeg.exe", "ffmpeg-LICENSE.txt") {
    Copy-Item (Join-Path $bin $f) $stage
}
$release = Join-Path $root "desktop-app\build\windows\x64\runner\Release"
if (-not (Test-Path (Join-Path $release "rc_desktop.exe"))) { throw "Masaüstü derlemesi bulunamadı: $release" }
# C++ testleri de aynı klasöre derlenir; pakete girmesinler.
Copy-Item (Join-Path $release "*") (Join-Path $stage "app") -Recurse -Exclude "*_test.exe"
Copy-Item (Join-Path $PSScriptRoot "THIRD-PARTY-NOTICES.txt") $stage
Set-Content -Path (Join-Path $stage "VERSION") -Value $version -Encoding ascii
Write-Host "Aşama klasörü hazır: $stage"

# 5. Kurulum paketi (Inno Setup betiği eklenince).
$iss = Join-Path $PSScriptRoot "remote-control.iss"
if (-not (Test-Path $iss)) {
    Write-Host "remote-control.iss yok; kurulum paketi derlenmedi."
    exit 0
}
$iscc = @(
    (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"),
    (Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"),
    (Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe")
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw "Inno Setup 6 (ISCC.exe) bulunamadı: winget install --id JRSoftware.InnoSetup -e" }
New-Item -ItemType Directory -Force $dist | Out-Null
& $iscc /Q "/DAppVersion=$version" "/DStageDir=$stage" "/O$dist" $iss
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "Kurulum paketi: $(Join-Path $dist "RemoteControl-Setup-$version.exe")"
