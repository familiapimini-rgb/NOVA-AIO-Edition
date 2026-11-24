# Especificaciones de NOVA AIO Edition

| Área | Configuración |
|---|---|
| Base | Debian 13 Trixie |
| Arquitectura | amd64 (PC de 64 bits) |
| Kernel | Linux `linux-image-amd64` de Debian |
| Escritorio | XFCE |
| Apariencia | Arc-Dark, Papirus, wallpaper NOVA y dock Plank |
| Gráficos | Kernel `amdgpu`, `firmware-amd-graphics`, Mesa, Xorg AMDGPU |
| Red | NetworkManager; firmware Realtek, Intel, Atheros y Broadcom |
| Audio | PipeWire, WirePlumber, Pavucontrol |
| Instalador | Calamares + ajustes empaquetados de Debian |
| Sistemas de arranque | BIOS heredado + UEFI mediante ISO híbrida |
| Idioma Live predeterminado | Español Colombia (`es_CO.UTF-8`) |
| Teclado | Latinoamericano (`latam`) |
| Zona horaria | `America/Bogota` |
| USB objetivo | Kingston de 4 GB comercial; límite ISO 3,5 GB |

## Sobre la aceleración gráfica

La Radeon Vega 8 usa el controlador de kernel `amdgpu` y Mesa para OpenGL/Vulkan. El paquete de firmware AMD se incluye desde `non-free-firmware`. No se promete un rendimiento FPS específico ni temperaturas concretas: eso depende del equipo, refrigeración, RAM, BIOS y carga.

## Limitación conocida

Este kit todavía requiere que se ejecute la construcción y se valide el arranque en el HP físico. La comprobación de sintaxis de los scripts no es una prueba de arranque, de Calamares ni de drivers.
