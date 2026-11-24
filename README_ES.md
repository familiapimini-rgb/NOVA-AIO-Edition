# NOVA AIO Edition — kit de construcción

**Proyecto:** NOVA AIO Edition  
**Base:** Debian 13 (Trixie), amd64  
**Equipo objetivo principal:** HP All-in-One 22-c106la, AMD Ryzen 5 3500U y Radeon Vega 8 (según las especificaciones compartidas para este proyecto).  
**Escritorio:** XFCE ligero, tema oscuro inspirado en macOS y dock Plank.  
**Arranque:** Live híbrido BIOS + UEFI.  
**Instalador:** Calamares, con los ajustes de Debian.  
**Límite de imagen:** 3.500.000.000 bytes (aprox. 3,26 GiB) para dejar margen en un Kingston vendido como 4 GB.

> **Estado honesto:** este ZIP contiene el proyecto, configuraciones y scripts. No incluye una ISO compilada. La compilación no se pudo ejecutar desde el entorno actual porque no hubo conexión con los repositorios Debian. El script compila, comprueba el tamaño y genera SHA-256 cuando se ejecuta en Debian 13 con Internet.

## Qué incluye

- `build.sh`: instala las herramientas necesarias, crea la ISO Live y rechaza la imagen si supera 3,5 GB.
- `config/`: paquetes, tema, wallpaper, autostart del dock y ajustes del sistema.
- `INICIAR-NOVA-EN-WINDOWS.ps1`: ejecuta la compilación desde Windows usando una Debian WSL ya instalada.
- `PREPARAR-WSL.ps1`: instala Debian en WSL si eliges el método local.
- `LIMPIAR-WSL-DESPUES.ps1`: elimina la distribución Debian WSL después de copiar la ISO a Windows.
- `.github/workflows/build-iso.yml`: alternativa para construir en GitHub Actions y bajar el artefacto sin instalar WSL en el VivoBook.
- `VALIDATE-PROJECT.sh`: valida la estructura y la sintaxis de los scripts.

## Método recomendado si no quieres volver a ocupar espacio en C:

Usa GitHub Actions siguiendo `BUILD-EN-GITHUB.md`. La compilación corre en un entorno temporal de GitHub; no instala WSL ni Debian en tu Windows.

## Método local

1. Necesitas Windows 11, conexión estable a Internet y **aproximadamente 15 GB libres temporales** en C: para WSL, los paquetes y el árbol de compilación. La ISO final se copiará a `output`.
2. Abre PowerShell como administrador y ejecuta:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass -Force
   .\PREPARAR-WSL.ps1
   ```

3. Si Windows pide reiniciar, reinicia. Abre Debian desde el menú Inicio y crea el usuario Linux cuando lo solicite.
4. Descomprime este proyecto en `Descargas\NOVA-AIO-Edition-Builder`.
5. En PowerShell normal, dentro de esa carpeta, ejecuta:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass -Force
   .\INICIAR-NOVA-EN-WINDOWS.ps1
   ```

6. Al terminar, la ISO aparecerá en `output\NOVA-AIO-Edition.iso` si quedó por debajo del límite.
7. Comprueba el SHA-256 y graba la ISO al Kingston según `GRABAR_USB.md`.
8. Después de verificar que la ISO está guardada en Windows, ejecuta `LIMPIAR-WSL-DESPUES.ps1` para borrar la distribución Debian y recuperar el espacio usado por WSL.

## Lo que se incluye para el hardware

El kernel Linux amd64 aporta el controlador `amdgpu`; la imagen solicita el firmware AMD, firmware de Wi-Fi comunes (Realtek, Intel, Atheros y Broadcom), Mesa, aceleración Vulkan/VA-API y el controlador Xorg AMDGPU. Esto mejora la compatibilidad esperada, pero no equivale a probar cada componente del HP físico. Un adaptador inalámbrico concreto puede requerir firmware adicional según su identificador PCI/USB.

## Decisiones para que quepa en 4 GB

- XFCE en lugar de GNOME/KDE.
- Sin suites ofimáticas, juegos, herramientas de desarrollo ni colecciones grandes de idiomas.
- Firefox no se incluye en la imagen mínima; puede instalarse después de instalar NOVA.
- SquashFS usa XZ nivel 9.
- Se desactivan las recomendaciones automáticas de APT y las cachés de compilación.
- Si el resultado excede 3.500.000.000 bytes, `build.sh` no lo marca como ISO apta para ese Kingston.

La inclusión de Calamares y firmware de AMD/redes se mantiene; no se eliminan para falsear el tamaño.
