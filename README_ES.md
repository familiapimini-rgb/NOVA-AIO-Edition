# NOVAOS · CachyOS Secure Boot

NOVAOS es un sistema Linux independiente basado en CachyOS/Arch Linux, con un escritorio ligero y herramientas propias para hardware, rendimiento, memoria, Wi‑Fi y Secure Boot. No es macOS ni un producto oficial de CachyOS, Arch Linux, ASUS o Microsoft.

**Versión preliminar · Build 32**

## Imagen publicada

La compilación **NOVAOS CachyOS Secure Boot build 32** terminó correctamente en GitHub Actions y sus verificaciones de construcción y empaquetado pasaron.

- [Abrir la versión y descargar los archivos](https://github.com/familiapimini-rgb/NOVA-AIO-Edition/releases/tag/novaos-cachyos-sb-mok-48643627366-1)
- Tamaño de la ISO reconstruida: **1.932.525.568 bytes**
- SHA-256: **059e092b322e73e734f77835e1bdf6a286b7223e00e1becc5cf129f08c3af717**
- La ISO se distribuye en dos partes; no se almacena el binario de casi 2 GB dentro del repositorio.
- La clave privada usada para firmar la imagen no se publica. El release incluye solamente el certificado público MOK.

Descarga ambas partes, el checksum y sigue [la guía de creación de USB e instalación](GRABAR_USB.md).

## Plataforma y escritorio

- Base x86_64: CachyOS/Arch Linux, construida sobre un commit fijado del proyecto CachyOS Live ISO.
- Escritorio ligero: Openbox, Tint2, Plank y Picom; LightDM como gestor de inicio de sesión.
- Thunar como gestor de archivos; Firefox como navegador.
- PipeWire/WirePlumber para audio.
- Calamares para la instalación.
- Kernel CachyOS regular y kernel especializado EAC distribuidos por CachyOS.
- ZRAM zstd y herramientas NOVA para supervisar memoria y presión del sistema.

## Secure Boot

La cadena UEFI de la edición Live usa shim firmado por Microsoft, GRUB firmado con la MOK pública de NOVA y kernel CachyOS firmado con esa misma clave. En el primer arranque UEFI, shim puede abrir MokManager porque aún no reconoce la clave de NOVA; allí se enrola el certificado público del USB y se reinicia. Este procedimiento no requiere desactivar Secure Boot.

Durante la instalación, Calamares conserva el cargador estándar para compatibilidad y después el hook NOVA prepara una cadena propia para el sistema instalado: genera una MOK local, firma el kernel regular y GRUB, y programa el enrolamiento de esa nueva MOK. En el siguiente arranque desde el SSD se confirma la segunda clave en MokManager.

**No se debe formatear la partición EFI existente ni borrar Windows Boot Manager.** Consulta la guía antes de particionar. La ruta Secure Boot aplica a UEFI; el medio conserva compatibilidad Legacy BIOS mediante Syslinux, pero Legacy BIOS no ofrece Secure Boot.

## Componentes NOVA incluidos

- NOVA Finder, Launchpad/menú, ajustes y utilidades del escritorio.
- NOVA ASUS Control para perfiles de energía y límites Intel RAPL cuando el kernel y el firmware los exponen.
- Asistente de hardware y firmware; fwupd solo muestra actualizaciones compatibles que el dispositivo publique.
- Diagnóstico y preparación del adaptador MediaTek MT7902 mediante el driver del kernel mt7921e y firmware MediaTek.
- Supervisor de memoria con PSI y ZRAM; no fuerza limpiezas periódicas de caché.
- Herramientas informativas de Fortnite/EAC y configuración de CachyOS.

## Estado de pruebas

El build verde demuestra que se creó la ISO, se comprobaron estáticamente los componentes y se verificaron las firmas y el checksum. **No sustituye una prueba física.** El arranque Secure Boot en el ASUS X1502VA, la conexión real del MT7902, la instalación con Windows preservado, el arranque del SSD y la ejecución de juegos/EAC aún deben probarse en el equipo. No se afirma certificación de Epic ni compatibilidad garantizada de Fortnite.

Ver [estado detallado de construcción y pruebas](BUILD-AND-TEST-STATUS.md) y [arquitectura técnica](ARQUITECTURA-CACHYOS.md).
