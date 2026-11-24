$ErrorActionPreference = 'Stop'
$projectDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$debian = @(wsl.exe --list --quiet 2>$null | ForEach-Object { $_.Trim() } | Where-Object { $_ -eq 'Debian' })
if (-not $debian) {
    Write-Host 'No encuentro Debian instalado en WSL.' -ForegroundColor Yellow
    Write-Host 'Abre PowerShell como administrador y ejecuta .\PREPARAR-WSL.ps1; despues completa el primer inicio de Debian.'
    exit 2
}
$drive = $env:SystemDrive.TrimEnd(':').ToLower()
$projectRelative = $projectDir.Substring(2).Replace('\','/')
$projectWsl = "/mnt/$drive$projectRelative"
$quoted = $projectWsl.Replace("'", "'\''")
$command = "cd '$quoted' && bash ./VALIDATE-PROJECT.sh && bash ./build.sh"
Write-Host 'Iniciando compilacion NOVA dentro de Debian WSL...' -ForegroundColor Cyan
& wsl.exe -d Debian -- bash -lc $command
$code = $LASTEXITCODE
if ($code -ne 0) {
    Write-Host "La compilacion termino con codigo $code. Revisa output/build.log." -ForegroundColor Red
    exit $code
}
Write-Host 'Compilacion completada. Revisa output\NOVA-AIO-Edition.iso y el SHA-256.' -ForegroundColor Green
