# Especificaciones de NOVA AIO Edition

| Área | Configuración |
|---|---|
| Base | Debian 13 Trixie |
| Arquitectura | amd64 |
| Kernel | Linux `linux-image-amd64` |
| Escritorio | XFCE + XFWM |
| Apariencia | WhiteSur oscuro azul, iconos WhiteSur, cursor WhiteSur, fuente Inter |
| Fondo | Wallpaper vectorial original NOVA, estilo abstracto inspirado en macOS |
| Dock | Plank NOVA Glass, abajo, centrado, zoom 150%, auto-ocultación inteligente y rebote |
| Panel | Barra principal superior de XFCE |
| Gestor de archivos | Thunar con icono NOVA Finder |
| Gráficos | AMDGPU, Mesa, firmware AMD |
| Red | NetworkManager y firmware Realtek, Intel, Atheros y Broadcom |
| Audio | PipeWire, PipeWire Pulse, WirePlumber y Pavucontrol |
| Memoria | zram-tools con zstd y objetivo inicial de 50% RAM |
| Idioma | Español Colombia (`es_CO.UTF-8`) |
| Zona horaria | `America/Bogota` |
| Instalador | Calamares + configuración Debian |
| Arranque | ISO híbrida BIOS + UEFI |

## Comportamiento visual

Plank habilita zoom de iconos, rebote al lanzar, indicador de aplicaciones activas y auto-ocultación inteligente. XFWM habilita composición, sombras y controles de ventana a la izquierda. El perfil se aplica al primer inicio de XFCE de cada usuario.

## Límites conocidos

XFCE/Plank no implementan el efecto Genie/Magic Lamp exacto de macOS ni un menú global compartido por todas las aplicaciones. Las aplicaciones GTK4/libadwaita pueden ignorar algunos aspectos de WhiteSur. La apariencia puede variar según el monitor, la GPU y la versión de la aplicación.

## Hardware y validación

La Radeon Vega 8 usa AMDGPU y Mesa. Se incluye firmware AMD y de adaptadores de red comunes, pero la compatibilidad Wi-Fi depende del identificador PCI/USB concreto. Se requiere probar arranque BIOS/UEFI, audio, Wi-Fi, vídeo y Calamares en el HP real.
