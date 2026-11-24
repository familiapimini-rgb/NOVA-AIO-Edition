#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'
Write-Host 'NOVA AIO - Preparacion del entorno WSL' -ForegroundColor Cyan
Write-Host 'Esto instala WSL y Debian. La compilacion puede usar varios GB temporales.' -ForegroundColor Yellow
$free = (Get-PSDrive -Name C).Free
Write-Host ('Espacio libre en C: {0:N1} GB' -f ($free / 1GB))
if ($free -lt 15GB) {
    throw 'No hay 15 GB libres en C:. No instalo WSL para evitar llenar el disco. Usa BUILD-EN-GITHUB.md.'
}
Write-Host 'Instalando WSL + Debian. Windows podria pedir reiniciar.'
wsl.exe --install -d Debian
if ($LASTEXITCODE -ne 0) {
    Write-Host 'La instalacion no termino. Revisa el mensaje de WSL y reinicia si lo solicita.' -ForegroundColor Yellow
    exit $LASTEXITCODE
}
Write-Host ''
Write-Host 'Cuando Debian se abra por primera vez, crea tu usuario Linux y su contrasena.' -ForegroundColor Green
Write-Host 'Despues vuelve a PowerShell y ejecuta INICIAR-NOVA-EN-WINDOWS.ps1 desde la carpeta del proyecto.'
