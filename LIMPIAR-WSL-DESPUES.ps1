#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$iso = Join-Path $projectDir 'output\NOVA-AIO-Edition.iso'
if (-not (Test-Path -LiteralPath $iso)) {
    throw 'No encuentro output\NOVA-AIO-Edition.iso. No borrare Debian porque aun no hay ISO exportada.'
}
$size = (Get-Item -LiteralPath $iso).Length
$hashFile = $iso + '.sha256'
if (-not (Test-Path -LiteralPath $hashFile)) { throw 'Falta el archivo SHA-256. No borrare Debian hasta verificar la ISO.' }
$expected = ((Get-Content -LiteralPath $hashFile -TotalCount 1) -split '\s+')[0].ToLower()
$actual = (Get-FileHash -LiteralPath $iso -Algorithm SHA256).Hash.ToLower()
if ($expected -ne $actual) { throw 'El SHA-256 no coincide. No borrare Debian.' }
if ($size -gt 3500000000) {
    throw 'La ISO supera 3.500.000.000 bytes; no la considero apta para el Kingston de 4 GB.'
}
Write-Host ('ISO encontrada: {0:N2} GB' -f ($size / 1GB))
$answer = Read-Host 'Esto elimina Debian WSL y su disco virtual. Escribe BORRAR DEBIAN para continuar'
if ($answer -cne 'BORRAR DEBIAN') { Write-Host 'Cancelado.'; exit 1 }
wsl.exe --shutdown
wsl.exe --unregister Debian
if ($LASTEXITCODE -ne 0) { throw 'No se pudo eliminar Debian WSL.' }
Write-Host 'Debian WSL eliminado. La ISO sigue guardada en output.' -ForegroundColor Green
Write-Host 'Para retirar tambien el componente WSL, ejecuta wsl --uninstall en PowerShell como administrador.'
