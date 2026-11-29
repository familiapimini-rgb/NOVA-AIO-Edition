# NOVAOS — Sistema propio basado en Debian 13

NOVAOS es un sistema operativo GNU/Linux derivado de Debian 13 Trixie amd64. Debian aporta el kernel, los controladores, el firmware, las bibliotecas y los servicios de base. NOVA desarrolla su propia identidad, integración, aplicaciones, sesión y entorno de escritorio.

**NOVAOS no es macOS, no instala el escritorio Cutefish y no es XFCE con un tema.** macOS y Cutefish son referencias de experiencia y diseño. El shell y los componentes visuales principales pertenecen al proyecto NOVA.

## NOVA Desktop — MVP en desarrollo

La rama de trabajo `architecture/novaos-own-shell` contiene la primera implementación de la sesión:

- `nova-session`: entrada de sesión Wayland propia.
- `labwc`: compositor/gestor de ventanas ligero sobre wlroots.
- `nova-shell`: barra superior, dock glass flotante, menú de estado y launcher propio, implementados en GTK 3 + gtk-layer-shell.
- `nova-launcher`: búsqueda y cuadrícula de aplicaciones con atajo Super+Espacio.
- `nova-control-center`: ventana propia de ajustes rápidos que conecta con los servicios de red, audio, Bluetooth y herramientas del sistema.
- `greetd + tuigreet`: gestor de acceso inicial. El greeter es todavía de consola; el greeter gráfico NOVA con reloj, avatar y fondo de naturaleza es una fase posterior.
- `swaybg`, `mako`, `swaylock`: fondo, notificaciones y bloqueo de sesión.

El compositor es una base técnica intercambiable; NOVA Shell es la interfaz del producto. El proyecto debe probar compositor, sesión, hardware y protocolos en cada ISO antes de marcarla como estable.

## Recuperación de trabajo anterior

La implementación reutiliza y adapta los recursos propios creados en `redesign/macos-inspired-desktop`: iconografía NOVA, wallpapers de naturaleza, Plymouth, scripts de diagnóstico de hardware y NOVA Update. Los prototipos XFCE/Plank/Picom se consideran referencias de diseño y no forman parte del escritorio final.

## Estado honesto

Esta rama contiene un **MVP de código** para construir y probar el escritorio NOVA. Todavía no es una versión estable ni una ISO certificada en hardware real. El inicio de sesión de la ISO Cutefish #115 falló y esa imagen no debe instalarse.

El primer ISO de esta rama debe tratarse como Live preview hasta validar:
1. autenticación del usuario Live y entrada a `nova-session`;
2. compositor estable, barra, dock y launcher visibles;
3. apertura/cierre de aplicaciones y sesión sin retorno al greeter;
4. Wi-Fi, Ethernet, audio, Bluetooth, cámara, USB, suspensión y reanudación;
5. consumo real de RAM/CPU y aceleración gráfica en el HP Ryzen 5 3500U/Vega.

El greeter inicial usa las credenciales estándar de Debian Live configuradas por `live-config`: usuario `nova`, contraseña `live`. No se activa autologin para evitar ocultar errores de inicio de sesión.

## Construir la ISO

La imagen se compila con Debian Live Build:

```bash
sudo ./VALIDATE-PROJECT.sh
sudo ./build.sh
```

El límite de tamaño es 3.500.000.000 bytes para la Kingston de 4 GB. La salida será `output/NOVA-AIO-Edition.iso` junto con su SHA-256. La compilación y las pruebas estáticas no sustituyen el arranque real de la sesión.

## Instalar NOVA Desktop sobre Debian 13 existente

Desde el directorio del repositorio:

```bash
chmod +x install-nova-desktop.sh
sudo ./install-nova-desktop.sh
```

Esto instala la sesión NOVA, pero conserva el gestor de acceso actual. Para establecer greetd como gestor predeterminado:

```bash
sudo ./install-nova-desktop.sh --activate
```

El segundo comando deshabilita otros gestores de acceso; conserva tu sesión anterior como recuperación antes de usarlo.

## Hardware y mantenimiento

La primera plataforma objetivo es PC x86_64, con validación prioritaria en el HP All-in-One Ryzen 5 3500U con Radeon Vega. La imagen conserva firmware AMD/Intel/NVIDIA y familias de red, microcódigo, Mesa/Vulkan/VA-API, NetworkManager, PipeWire, Bluetooth, ZRAM y sincronización horaria. Ninguna lista de paquetes garantiza compatibilidad universal; cada dispositivo requiere prueba real.

NOVAOS prioriza bajo consumo, estabilidad y compatibilidad con HDD y equipos modestos. No se publican cifras de RAM o temperatura sin medirlas en el equipo real.
