# NOVAOS 1.0 — Debian 13 + Cutefish Desktop

NOVAOS es un sistema GNU/Linux independiente basado en Debian 13 Trixie amd64. Su escritorio principal es **Cutefish nativo sobre Wayland**: no es XFCE con un tema, ni una combinación de Plank y Picom.

La interfaz de Cutefish proporciona el compositor/gestor de ventanas, barra de menú global, dock con ampliación, lanzador de aplicaciones, centro de control, bloqueo de sesión y el gestor de inicio Cutefish DM. NOVAOS añade identidad visual propia, fondos de naturaleza, herramientas de hardware, updater, firmware amplio, microcódigo y ajustes para equipos de escritorio y portátiles.

## Escritorio

- **Cutefish Desktop** instalado desde el repositorio firmado trixie-nightly para Debian 13.
- Compositor y sesión **Wayland nativos**, con XWayland para aplicaciones X11 heredadas.
- Dock, barra superior, menú global, launcher y lock screen pertenecen a Cutefish; no se recrean con paneles GTK.
- **Cutefish DM** controla el login. El inicio automático de la sesión Live se escribe solo en el overlay temporal de RAM.
- Cutefish File Manager y Cutefish Settings; Firefox ESR como navegador.
- NOVA conserva su identificador, Plymouth original, utilidades NOVA Update y NOVA Hardware Report.
- Fondos originales NOVA de río, costa, cascada, lago y dunas, además de los wallpapers incluidos por Cutefish.

El objetivo es una experiencia Linux con lenguaje visual tipo macOS, inspirada en Cutefish. NOVAOS no es macOS, no utiliza el kernel ni recursos propietarios de Apple y no garantiza ejecutar aplicaciones exclusivas de Apple.

## Paquetes y hardware

La imagen conserva firmware AMD/Intel/NVIDIA/Nouveau, Realtek, Intel Wi-Fi, Atheros, Broadcom y otras familias incluidas por Debian; microcódigo Intel/AMD; Mesa, Vulkan y VA-API; NetworkManager; Bluetooth; PipeWire/ALSA; fwupd y diagnóstico PCI/USB. La presencia de un paquete de firmware no garantiza que cada adaptador u ordenador funcione sin pruebas.

El objetivo inicial de hardware incluye el HP All-in-One con Ryzen 5 3500U y Vega. Cutefish requiere una GPU con KMS y aceleración gráfica; el arranque real debe comprobarse en cada equipo. La sesión Wayland no se certifica por una compilación de CI.

## Memoria, temperatura y tamaño

Se conserva ZRAM zstd con un porcentaje inicial del 50 % y sincronización horaria mediante systemd-timesyncd. El objetivo de NOVA es mantener un sistema ligero, pero **no se anuncia un consumo de RAM fijo**: Cutefish, el controlador gráfico, la resolución y la GPU influyen. Debe medirse en el HP después del arranque.

La ISO se limita a 3.500.000.000 bytes para que pueda escribirse en la memoria USB Kingston de 4 GB. La publicación se bloquea si supera ese límite.

## Instalación

La ISO Live utiliza **Cutefish Installer**. El acceso Instalar NOVAOS abre su instalador nativo; no se usa Calamares. Antes de instalar, inicia el modo Live y comprueba vídeo, Wi-Fi, audio, cámara, Bluetooth, USB, suspensión y el comportamiento de Cutefish.

Para crear la USB, verificar SHA-256 y arrancar el HP, sigue GRABAR_USB.md. Haz copia de seguridad antes de modificar el disco interno.

## Compilación y aceptación

GitHub Actions ejecuta:
1. Validación de paquetes, huella GPG, archivos, Bash, Python y aplicaciones.
2. Compilación de Debian 13 amd64 con Cutefish desde el repositorio firmado.
3. Inspección de la ISO híbrida BIOS/UEFI y extracción de filesystem.squashfs.
4. Comprobación de que el Live lleva cutefish-desktop, cutefish-dm y cutefish-installer, y que no contiene XFCE, Plank, Picom, LightDM, Calamares ni Nemo.
5. Publicación de prerelease solo cuando pasan las pruebas automatizadas.

El resultado de CI comprueba el contenido de la imagen y sus archivos; no sustituye las pruebas físicas de arranque, periféricos, Wayland, rendimiento y consumo de memoria.

## Instalar Cutefish en Debian 13 existente

El script install-nova-desktop.sh añade el repositorio con comprobación de huella, instala el escritorio Cutefish y habilita Cutefish DM. No purga XFCE automáticamente: lo conserva como recuperación hasta que el usuario haya confirmado que Wayland funciona.
