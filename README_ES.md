# NOVA AIO Edition — kit de construcción

**Base:** Debian 13 (Trixie), amd64.  
**Equipo objetivo principal:** HP All-in-One 22-c106la, AMD Ryzen 5 3500U y Radeon Vega 8.  
**Escritorio:** XFCE con perfil visual inspirado en macOS, WhiteSur, iconos WhiteSur, cursores WhiteSur y dock NOVA Glass (Plank).  
**Arranque:** ISO híbrida BIOS + UEFI.  
**Límite de imagen:** 3.500.000.000 bytes para el USB Kingston de 4 GB.

## Perfil de escritorio NOVA

Al iniciar XFCE por primera vez, cada usuario recibe automáticamente:

- Tema oscuro WhiteSur azul, iconos WhiteSur, cursor WhiteSur y tipografía Inter.
- Fondo abstracto original de NOVA inspirado en los fondos de escritorio de macOS (no usa un wallpaper propietario de Apple).
- Botones de ventana a la izquierda, alineación centrada y sombras/composición XFCE.
- Barra principal superior, dock inferior centrado de cristal, auto-ocultación inteligente, ampliación de iconos al pasar el puntero y rebote al abrir aplicaciones.
- Accesos directos de Finder NOVA (Thunar), Terminal, volumen y configuración.
- Atajos Super+E (archivos), Super+Enter (terminal) y Super+L (bloquear).
- Cuatro espacios de trabajo; español Colombia y zona horaria America/Bogota.
- ZRAM con zstd para equipos modestos.

El perfil es idempotente y se aplica a cada usuario nuevo en su primer inicio de sesión. El instalador local permite aplicar el mismo diseño a una instalación Debian XFCE ya existente.

### Aplicarlo en tu Debian actual

Desde la carpeta raíz del repositorio:

```bash
git pull origin main
chmod +x install-nova-desktop.sh
sudo ./install-nova-desktop.sh
```

Después cierra sesión y vuelve a entrar en XFCE. El perfil se aplica automáticamente al primer inicio de sesión de ese usuario. El script no formatea discos ni modifica particiones.

## Animaciones y límites reales

Plank proporciona zoom de iconos, rebote de lanzamiento, transiciones de ocultación y auto-ocultación inteligente. XFWM aporta composición, sombras y transparencia de paneles/ventanas. El efecto Genie/Magic Lamp exacto de macOS y la barra de menús global por aplicación no son funciones nativas de XFCE/Plank; no se anuncian como implementadas ni se instala un gestor de ventanas experimental para simularlas.

El perfil utiliza componentes Linux de código abierto y una estética inspirada en macOS. No es macOS, no incluye código ni recursos propietarios de Apple y no garantiza compatibilidad idéntica de todas las aplicaciones.

## Constructor ISO

- `build.sh`: instala herramientas, crea la ISO Live y comprueba el límite estricto.
- `config/`: lista de paquetes, hooks, fondo, icono Finder y perfil predeterminado.
- `install-nova-desktop.sh`: aplica el perfil en una instalación Debian existente.
- `.github/workflows/build-iso.yml`: compilación en GitHub Actions y publicación del artefacto ISO.
- `VALIDATE-PROJECT.sh`: valida estructura y sintaxis.

## Compilar en GitHub

1. Abre la pestaña **Actions** del repositorio.
2. Ejecuta **Build NOVA AIO ISO** con **Run workflow**.
3. Descarga el artefacto **NOVA-AIO-ISO** cuando finalice correctamente.
4. Verifica el SHA-256 y el tamaño antes de grabarlo.

La compilación requiere Internet, permisos de contenedor y espacio temporal. Una ejecución correcta de los scripts no sustituye la prueba de arranque BIOS/UEFI ni la validación de audio, Wi-Fi, GPU y Calamares en el HP físico.

## Tamaño y hardware

Se conserva XFCE para mantener bajo el uso de RAM y el tamaño de la imagen. Firefox, suites ofimáticas, juegos y herramientas de desarrollo no se agregan a la ISO mínima. El kernel AMDGPU, Mesa y firmware de AMD/redes se incluyen para compatibilidad; no se promete un rendimiento específico ni se declara probado el hardware hasta realizar la prueba física.
