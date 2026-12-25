# windows-agent: vet, test ve derleme. Hata olursa sıfır olmayan kodla çıkar.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

go vet ./...
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

go test ./...
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# FFmpeg (LGPL, BtbN) — ekran yayını için (ADR-0027). Sürüm ve SHA-256 sabit; dosya varsa indirilmez.
$ffmpegUrl = "https://github.com/BtbN/FFmpeg-Builds/releases/download/autobuild-2026-11-30-12-45/ffmpeg-n9.1-7-gb19b76de55-win64-lgpl-9.1.zip"
$ffmpegSha256 = "b6542fbb6d391bab3c52f77210e2403b3804b90241c3099f8497d8f4ca772536"
New-Item -ItemType Directory -Force bin | Out-Null
if (-not (Test-Path bin/ffmpeg.exe)) {
    $zip = Join-Path ([IO.Path]::GetTempPath()) "rc-ffmpeg-$ffmpegSha256.zip"
    if (-not (Test-Path $zip) -or (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower() -ne $ffmpegSha256) {
        Write-Host "FFmpeg indiriliyor..."
        Invoke-WebRequest -Uri $ffmpegUrl -OutFile $zip -UseBasicParsing
    }
    $hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
    if ($hash -ne $ffmpegSha256) {
        Remove-Item $zip -Force
        throw "FFmpeg SHA-256 uyuşmuyor: $hash"
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($e in $archive.Entries) {
            if ($e.FullName -like "*/bin/ffmpeg.exe") {
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path (Get-Location) "bin/ffmpeg.exe"), $true)
            } elseif ($e.FullName -like "*/LICENSE.txt") {
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path (Get-Location) "bin/ffmpeg-LICENSE.txt"), $true)
            }
        }
    } finally {
        $archive.Dispose()
    }
    if (-not (Test-Path bin/ffmpeg.exe)) { throw "FFmpeg arşivinde bin/ffmpeg.exe yok" }
}

# Uygulama içi güncelleme (ADR-0094): yeni sürümler sürüm APK'sının anahtarıyla doğrulanır. Ajana
# yalnız anahtarın açık yarısı konur. key.properties yoksa ajan derlenir ama kendini güncellemez.
$ldflags = ""
$keyProps = Join-Path $PSScriptRoot "..\..\mobile-app\android\key.properties"
if (Test-Path $keyProps) {
    $java = & (Join-Path $PSScriptRoot "find-java.ps1")
    $tool = Join-Path $PSScriptRoot "..\..\installer\ReleaseTool.java"
    $publicKey = & $java $tool public-key $keyProps
    if ($LASTEXITCODE -ne 0 -or $publicKey -notmatch '^[A-Za-z0-9+/=]+$') { throw "Sürüm anahtarının açık yarısı okunamadı" }
    $ldflags = "-X remotecontrol/windows-agent/internal/driversetup.releaseKey=$publicKey"
} else {
    Write-Host "UYARI: mobile-app/android/key.properties yok; bu ajan yeni sürümleri doğrulayamaz, güncelleme kapalı olur."
}

go build "-ldflags=$ldflags" -o bin/ ./cmd/...
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "windows-agent: vet, test ve derleme başarılı -> bin/"
