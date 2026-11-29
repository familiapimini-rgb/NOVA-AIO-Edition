# NOVAOS — Debian 13 con escritorio NOVA inspirado en macOS y Cutefish

NOVAOS es un sistema GNU/Linux derivado de Debian 13 Trixie amd64. Debian aporta kernel, controladores, firmware, bibliotecas y servicios base. NOVA integra el sistema, la identidad visual, las aplicaciones, la actualización, el diagnóstico y una experiencia de escritorio propia.

El escritorio se construye sobre el código abierto del compositor y shell de Cutefish, **con personalización NOVA en el propio código y configuración**. No es XFCE con un tema ni un montaje de Plank/Picom. La referencia visual combina el lenguaje de macOS (barra de menús, dock, cristal, ventanas, launcher, Finder-like, login con reloj grande) y la interacción nativa de Cutefish.

NOVAOS no distribuye el código, el logotipo, los fondos propietarios ni Safari de Apple. En Linux, el navegador se llama **NOVA Browser** y usa Chromium; la interfaz y los recursos visuales son propios.

## Escritorio y experiencia visual

### Barra superior NOVA Glass
- Barra de 42 px con fondo de cristal y desenfoque real del compositor.
- Menú superior izquierdo con icono NOVA propio.
- Menús de aplicación globales y contextualizados, como en macOS.
- Reloj superior derecho de 17 pt y estados del sistema; tipografía general de la barra a 13 pt.
- Red, Bluetooth, audio, batería, centro de control y bandeja.

### Dock inferior Glass
- Dock flotante, centrado, con fondo translúcido, desenfoque pronunciado y ampliación al pasar el puntero.
- Iconos base de 60 px, ampliación al pasar el puntero de hasta 104 px.
- Ocultación inteligente al acercar ventanas o aplicaciones al borde.
- Separación, márgenes y esquinas suaves.
- No se usa Plank ni una franja permanente de Picom.

### Launcher, ventanas y bloqueo
- Launcher de Cutefish en pantalla completa con búsqueda.
- Gestor de ventanas/compositor Wayland Cutefish con animaciones, sombras y esquinas continuas.
- Centro de control y ajustes Cutefish integrados y renombrados en la experiencia NOVA.
- Pantalla de acceso y bloqueo nativa del compositor: fecha, reloj central de 84 pt, avatar, usuario y contraseña.
- El fondo de login y bloqueo sigue el wallpaper de la cuenta.
- Sonido original NOVA al iniciar sesión y splash Plymouth NOVAOS.

### Aplicaciones NOVA
- **NOVA Finder:** Cutefish File Manager, con alias y nombre NOVA.
- **NOVA Browser:** Chromium en Wayland, con nombre/icono NOVA. No es Safari.
- **NOVA Settings:** Cutefish Settings.
- **NOVA Terminal:** Cutefish Terminal.
- **NOVA Update:** comprobación de actualizaciones NOVAOS, Debian, kernel y firmware.
- **NOVA Hardware Report:** inventario PCI/USB, gráficos, red, audio y controladores.
- **NOVA Installer:** Cutefish Installer; la instalación en disco se hace solo cuando el usuario la solicita.

## Fondos originales NOVA

La ISO incluye fondos vectoriales originales de río, costa, lago y dunas. El constructor los rasteriza a 2560×1440 para el selector de wallpapers de Cutefish. No se redistribuyen fondos propietarios de Apple. El mismo wallpaper de cuenta puede utilizarse en el escritorio, login y bloqueo.

## Componentes y soporte de hardware

La base mantiene firmware amplio AMD/Intel/NVIDIA/Nouveau, microcódigo Intel/AMD, Mesa/Vulkan/VA-API, NetworkManager, Bluetooth, PipeWire/ALSA, ZRAM zstd y sincronización horaria. La primera validación de hardware se centra en el HP All-in-One Ryzen 5 3500U con Radeon Vega y alrededor de 4.7 GiB de RAM.

La ISO es amd64 para equipos Intel/AMD de 64 bits. No se garantiza compatibilidad universal: cada GPU, Wi-Fi, cámara, suspensión y periférico requiere prueba en el equipo real.

## NOVA compositor — personalización del código Cutefish

El build descarga una revisión fijada del código abierto `cutefish-compositor`, aplica parches NOVA comprobados y lo compila contra las bibliotecas Cutefish de Debian 13. La revisión queda escrita en `/usr/share/doc/novaos/cutefish-compositor-source-commit.txt`.

Parches NOVA aplicados:
- Barra superior más alta y tipografía más grande.
- Desenfoque de cristal en la superficie completa de la barra.
- Dock por defecto flotante, con glass tint 0.72, base de 60 px, magnificación 104 px e Intelligent Hide.
- Icono propio NOVA en el menú superior izquierdo y etiquetas del menú de sistema en español.

La pantalla de autenticación de Cutefish ya proporciona reloj y fecha grandes, avatar y campo de contraseña. Los avisos y licencias del compositor upstream se conservan en `/usr/share/doc/cutefish-compositor/copyright` y en `/usr/share/doc/novaos`.

## Estado de la versión

La rama `architecture/novaos-own-shell` está construyendo la primera ISO de escritorio NOVA personalizado. La ISO Cutefish anterior #115 tuvo un login loop y **no debe instalarse**. La nueva rama cambia el gestor/sesión Live a Cutefish DM nativo, configura login con clave (sin autologin) y añade inspección de paquetes, archivos, sesión, dock, wallpapers y compositor parcheado.

Un build correcto o una revisión estática no demuestra por sí sola el inicio gráfico. Antes de declarar una versión estable faltan:
1. build CI completo con el compositor NOVA parcheado;
2. inicio de sesión gráfico en VM;
3. arranque y prueba física en el HP Ryzen/Vega;
4. evidencia real de escritorio, dock, barra, launcher, login, Finder y Browser;
5. medidas de RAM, temperatura, GPU, Wi-Fi, audio, cámara y suspensión.

## Compilar la ISO

Desde Debian 13 amd64 con Internet y al menos 10 GiB libres:

```bash
sudo ./VALIDATE-PROJECT.sh
sudo ./build.sh
```

Se genera `output/NOVA-AIO-Edition.iso` y su SHA-256. El límite de 3.500.000.000 bytes está pensado para la Kingston USB de 4 GB.

## Instalar NOVA Desktop en Debian 13 existente

```bash
chmod +x install-nova-desktop.sh
sudo ./install-nova-desktop.sh
```

Esto instala Cutefish integrado como NOVA, manteniendo inicialmente el gestor de acceso actual. Para activar Cutefish DM:

```bash
sudo ./install-nova-desktop.sh --activate
```

Conserva el escritorio previo como recuperación hasta confirmar que el nuevo inicio gráfico funciona. La contraseña Live de la ISO es usuario `nova`, contraseña `live`; la instalación normal utiliza la contraseña que elijas durante el instalador.
