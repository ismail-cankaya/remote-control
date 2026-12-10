# windows-agent: vet, test ve derleme. Hata olursa sıfır olmayan kodla çıkar.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

go vet ./...
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

go test ./...
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

go build -o bin/ ./cmd/...
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "windows-agent: vet, test ve derleme başarılı -> bin/"
