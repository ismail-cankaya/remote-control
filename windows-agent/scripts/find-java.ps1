# ReleaseTool.java'yı çalıştıracak Java 17 ya da yenisinin yolunu yazar. Önce RC_JAVA_HOME, sonra
# Android Studio'nun kendi Java'sı; PATH'teki "java" eski olabildiği için en son denenir.
$ErrorActionPreference = "Stop"
$candidates = @()
if ($env:RC_JAVA_HOME) { $candidates += Join-Path $env:RC_JAVA_HOME "bin\java.exe" }
$candidates += Join-Path $env:ProgramFiles "Android\Android Studio\jbr\bin\java.exe"
$onPath = Get-Command java.exe -ErrorAction SilentlyContinue
if ($onPath) { $candidates += $onPath.Source }
foreach ($c in $candidates) {
    if (-not (Test-Path $c)) { continue }
    $release = Join-Path (Split-Path (Split-Path $c)) "release"
    if ((Test-Path $release) -and (Select-String -Path $release -Pattern 'JAVA_VERSION="(\d+)' | ForEach-Object { [int]$_.Matches[0].Groups[1].Value -ge 17 })) {
        Write-Output $c
        exit 0
    }
}
throw "Java 17 ya da yenisi bulunamadı. Android Studio'yu kurun ya da RC_JAVA_HOME'u ayarlayın."
