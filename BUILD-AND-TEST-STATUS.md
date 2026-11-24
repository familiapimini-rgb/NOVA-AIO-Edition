# Estado de verificación de NOVAOS

- [x] Constructor Debian 13 Trixie e ISO híbrida.
- [x] Perfil WhiteSur, Inter, wallpaper NOVA y botones de ventana a la izquierda.
- [x] Corrección de panel duplicado: un panel superior y un dock inferior Plank.
- [x] Dock horizontal Plank con launchers, zoom, rebote y ocultación inteligente.
- [x] AppMenu global para aplicaciones compatibles con GTK.
- [x] Barra de estado con NetworkManager, audio, reloj digital y memoria libre.
- [x] Indicador de batería añadido solo en equipos que reportan batería.
- [x] Centro de componentes NOVAOS con RAM disponible, CPU, GPU/driver, discos, red, BIOS y referencia de formato Mac.
- [x] Tema Plymouth NOVAOS con logo generado localmente y barra de progreso.
- [x] Tono de inicio original al entrar en la sesión XFCE.
- [x] Atajos Super para Finder, Terminal, Launchpad, bloquear, cerrar y capturas.
- [x] ZRAM zstd con objetivo inicial del 50% de RAM.
- [x] Perfil v3 repetible para usuarios que ya habían aplicado versiones anteriores.
- [ ] Confirmar resolución de todos los paquetes en una compilación Debian 13 real.
- [ ] Compilar la última revisión de la ISO y verificar tamaño y SHA-256.
- [ ] Arranque BIOS y UEFI en VM y HP físico.
- [ ] Verificar Splash Plymouth, LightDM, barra superior, dock, sonido y AppMenu en PC real.
- [ ] Pruebas físicas de GPU/driver, Vulkan, audio, Wi-Fi, webcam, suspensión y Calamares.

## Límites conocidos

NOVAOS no es macOS ni ejecuta servicios propietarios de Apple. El menú global depende de que las aplicaciones exporten AppMenu. XFCE/Plank no incluyen el efecto Genie/Magic Lamp exacto. Plymouth necesita KMS/DRM temprano para mostrar el splash antes de que aparezcan mensajes de arranque; el sonido suena al iniciar XFCE, no en BIOS/UEFI.

La validación automatizada de scripts/SVG/archivos no equivale a prueba gráfica o de drivers en el hardware físico.
