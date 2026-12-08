# Perfil NOVA AIO Gaming para ASUS VivoBook X1502VA

## Base
Derivada del último commit con build correcta de NOVA AIO XFCE en main:
8c89ce4a7d9967a45a468d2957241462df692d20 (build #69, 24-11-2026).
El binario ISO de esa ejecución ya no figura entre los artefactos retenidos por GitHub. Esta derivada se prepara desde el código fuente estable, no editando directamente el ISO desaparecido.

## Juegos
- Steam + Proton y bibliotecas Mesa/Vulkan de 64 y 32 bits para Warframe.
- Epic Games Launcher Preview para Debian, descargado desde el dominio oficial de Epic; Fortnite corre bajo Proton.
- EAC Linux v2 exige Secure Boot con una clave reconocida, kernel firmado, TPM 2.0, measured boot, IOMMU, lockdown integrity, kexec deshabilitado y BPF LSM.
- Debian Secure Boot CA aparece en la lista de claves reconocidas por Epic. La cadena debe usar kernel, shim y GRUB firmados de Debian.
- Calamares transmite los parámetros de IOMMU, lockdown integrity, BPF LSM y firma de módulos al GRUB instalado; también quedan persistidos en /etc/default/grub.d y /etc/sysctl.d.
- El perfil instala explícitamente grub-efi-amd64-signed y shim-signed porque live-build desactiva las recomendaciones de APT.
- La aceptación se confirma solo al arrancar el portátil y probar Fortnite; NOVA no afirma estar certificada por Epic.

## ASUS / ThrottleStop / G-Helper
G-Helper y ThrottleStop son utilidades de Windows, no aplicaciones Linux. NOVA incluye NOVA ASUS Control:
- platform_profile ACPI o power-profiles-daemon para perfiles cuando el firmware los publica.
- Intel RAPL para PL1/PL2 18 W / 30 W solo si kernel/BIOS exponen controles escribibles; si no, informa y mantiene el control del fabricante.
- thermald para gestión térmica.
- No toca PROCHOT offset, undervolt, voltajes ni curvas de ventilador.
asusctl no se incluye: el proyecto ASUS-Linux no declara Debian como distribución oficialmente soportada.

## ISLC / memoria
ISLC es una utilidad Windows. Linux administra caché y memoria recuperable. NOVA conserva ZRAM zstd al 50% de RAM y muestra free/zramctl. No vacía periódicamente page cache, porque puede degradar el rendimiento.

## BIOS y drivers
- Kernel y firmware Intel/MediaTek/Mesa desde Debian Trixie y Trixie Backports, paquetes firmados.
- El sistema instalado conserva un pin APT para que el kernel y los firmwares Intel/MediaTek/SOF de Trixie Backports sigan recibiendo actualizaciones; se incluye microcódigo Intel y AMD.
- BIOS/UEFI mediante fwupd/LVFS solo si ASUS publica una cápsula compatible con el modelo.
- MT7902 usa driver mainline mt7921e en Linux 7.1+ y firmware MediaTek; el hook exige versión/kernel config y archivos MT7902.
- No se instalan .exe Windows ni BIOS de otro modelo.


## Hardware específico del X1502VA

- ASUS publica BIOS 306 para EZ Flash con fecha 27-06-2025. Como el equipo indicado ya usa BIOS 306, NOVA no debe intentar reflashearla ni degradarla. La página de ASUS también ofrece el paquete Windows; no se incorpora el ejecutable Windows a Linux.
- ASUS publica los controladores de este modelo para Windows, no un conjunto de controladores Linux. NOVA usa los controladores del kernel Debian y firmware redistribuible compatible, sin forzar instaladores Windows.
- El lector ELAN USB 04f3:0c90 no figura en la lista actual de dispositivos USB admitidos por libfprint. Por eso no se promete inicio de sesión por huella ni se instala un driver Windows bajo Linux.
- El Centro de actualizaciones puede consultar fwupd/LVFS, pero solo instalará cápsulas de firmware compatibles que el propio dispositivo publique.

## Actualizaciones NOVA

El repositorio de NOVA está público en esta revisión: la comprobación de commits y la descarga de las fuentes no requieren token. El archivo `/etc/novaos-updater-token` queda como opción para instalaciones futuras si el repositorio vuelve a ser privado; nunca se incrustan credenciales en la ISO.
