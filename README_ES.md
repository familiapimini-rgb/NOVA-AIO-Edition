# NOVAOS 1.0 — experiencia Linux inspirada en macOS 27 Golden Gate

**Base:** Debian 13 Trixie amd64. **Escritorio:** XFCE 4.20 + XFWM + Plank. **Equipo principal:** HP All-in-One AMD Ryzen 5 / Radeon Vega 8. **ISO objetivo:** menos de 3.500.000.000 bytes para el USB Kingston de 4 GB.

NOVAOS toma como referencia el lenguaje visual de macOS 27 Golden Gate, pero continúa siendo un sistema operativo Linux independiente basado en Debian. Utiliza componentes libres y recursos originales NOVA; no instala macOS ni incorpora logotipos, sonidos o fondos propietarios de Apple.

## Escritorio NOVAOS

- Barra superior: botón NOVA, menú global para aplicaciones GTK/AppMenu compatibles, bandeja de notificaciones, Wi-Fi, audio, reloj digital y memoria RAM disponible.
- Batería: indicador dinámico solo cuando el equipo expone una batería en /sys/class/power_supply.
- Dock inferior Plank horizontal, centrado, translúcido, con zoom, rebote de lanzamiento, indicadores y ocultación inteligente. Finder NOVA, Firefox ESR, Terminal, Launchpad, ajustes, audio y centro de componentes.
- NOVA Finder: Thunar con icono propio, vista de detalles, miniaturas y carpetas primero.
- Tema oscuro WhiteSur azul, iconos/cursor WhiteSur, tipografía Inter, botones de ventana a la izquierda y sombras/composición XFWM.
- Wallpaper original NOVA de cintas de cristal azul/violeta.
- Pantalla de acceso LightDM con fondo NOVA, fecha y hora.
- Splash Plymouth con logotipo NOVA y barra de progreso; tono de inicio original al entrar a la sesión de escritorio.
- Acerca de este equipo: versión NOVAOS, CPU, GPU y driver, RAM libre, discos, red, batería, BIOS y comparación honesta de formato con MacBook/iMac/Mac mini/Mac Studio.
- Atajos Super+E (Finder), Super+Enter (Terminal), Super+Espacio (Launchpad), Super+L (bloquear), Super+Q (cerrar ventana), Super+Shift+3/4 (capturas).
- Español Colombia, America/Bogota y ZRAM zstd para equipos modestos.

El menú global solo puede mostrar menús de aplicaciones que exporten su interfaz mediante GTK/AppMenu. Navegadores y aplicaciones con interfaz propia pueden conservar sus menús internos. La barra de red usa NetworkManager; la batería se oculta en equipos de escritorio sin batería.

## Instalar en Debian actual

Desde una terminal abierta como usuario normal en la carpeta del repositorio:

    git pull --ff-only origin main
    chmod +x install-nova-desktop.sh
    sudo ./install-nova-desktop.sh

Cierra sesión y vuelve a entrar o reinicia. La instalación no particiona ni formatea discos. El perfil v3 se vuelve a aplicar a los usuarios que tenían versiones anteriores.

## ISO Live

build.sh construye una ISO Live híbrida BIOS + UEFI basada en Debian 13. config/ contiene paquetes, hooks, Plymouth, wallpaper y el perfil de usuario. install-nova-desktop.sh aplica la misma configuración en una instalación Debian existente. GitHub Actions compila y publica el artefacto cuando termina correctamente.

La ISO se rechaza si supera 3.500.000.000 bytes. Verifica el SHA-256 antes de grabarla. La compilación y las validaciones automáticas no sustituyen la prueba en el HP físico ni la instalación de Calamares.

## Límites técnicos

NOVAOS no es macOS. XFCE/Plank no implementan el efecto Genie/Magic Lamp exacto ni CoreAnimation. Se activan zoom, rebote, transparencias, sombras y auto-ocultación disponibles, priorizando estabilidad y bajo consumo. El menú global depende de la compatibilidad de cada aplicación. Plymouth necesita que el driver gráfico active KMS para mostrar el splash en una fase temprana; el tono suena cuando inicia la sesión XFCE, no durante BIOS/UEFI.

El centro de componentes compara formatos físicos, no inventa equivalencias de rendimiento entre CPU AMD x86-64 y Apple Silicon ARM.
