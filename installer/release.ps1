# Yayımlanacak dosyaları hazırlar (ADR-0094): kurulum paketi, imzalı APK ve ikisinin özetini taşıyan
# imzalı bildirim -> installer/dist/release-<sürüm>/. Hiçbir şey yüklemez; GitHub sürümünü siz açarsınız.
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$keyProps = Join-Path $root "mobile-app\android\key.properties"
if (-not (Test-Path $keyProps)) { throw "mobile-app/android/key.properties yok (docs/user-guide.md, ADR-0033)" }

# 1. Kurulum paketi. Ajanın içine doğrulama anahtarının açık yarısı konur.
& (Join-Path $PSScriptRoot "build.ps1")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$version = (Get-Content (Join-Path $PSScriptRoot "stage\VERSION") -Raw).Trim()
$setup = Join-Path $PSScriptRoot "dist\RemoteControl-Setup-$version.exe"
if (-not (Test-Path $setup)) { throw "Kurulum paketi bulunamadı: $setup" }

# 2. İmzalı APK. Sürümü kurulum paketiyle aynı olmalı.
$pub = Select-String -Path (Join-Path $root "mobile-app\pubspec.yaml") -Pattern '^version:\s*([0-9.]+)\+\d+'
if ($pub.Matches[0].Groups[1].Value -ne $version) { throw "mobile-app sürümü $version değil" }
Push-Location (Join-Path $root "mobile-app")
try {
    flutter build apk --release
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}
$apk = Join-Path $root "mobile-app\build\app\outputs\flutter-apk\app-release.apk"

# 3. Bildirim.
$out = Join-Path $PSScriptRoot "dist\release-$version"
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force $out | Out-Null
Copy-Item $setup $out
Copy-Item $apk (Join-Path $out "RemoteControl-$version.apk")
$java = & (Join-Path $root "windows-agent\scripts\find-java.ps1")
& $java (Join-Path $PSScriptRoot "ReleaseTool.java") manifest $keyProps $version `
    (Join-Path $out "RemoteControl-Setup-$version.exe") (Join-Path $out "RemoteControl-$version.apk") `
    (Join-Path $PSScriptRoot "release-notes.tr.txt") (Join-Path $PSScriptRoot "release-notes.en.txt") `
    (Join-Path $out "update.json")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "Hazır: $out"
Write-Host "Yayımlamak için GitHub'da v$version etiketli bir sürüm açıp üç dosyayı da ekleyin."
