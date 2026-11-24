# Estado de compilación y pruebas de NOVAOS

- [x] Perfil visual XFCE + WhiteSur, iconos, Inter, wallpaper NOVA y controles de ventana a la izquierda.
- [x] Dock Plank horizontal, centrado, zoom, rebote y ocultación inteligente.
- [x] Barra superior con reloj, Wi-Fi, audio, RAM y batería cuando existe.
- [x] Finder NOVA y centro de componentes.
- [x] Plymouth con logotipo y animación NOVA, LightDM y sonido de inicio.
- [x] Atajos Super para operaciones comunes.
- [x] ZRAM zstd para equipos modestos.
- [x] NOVA Update con búsqueda diaria programada, clasificación de paquetes Debian/kernel/drivers, fwupd y consulta remota NOVAOS.
- [x] Comprobaciones automáticas no instalan actualizaciones; instalar requiere autorización.
- [x] Instalador local acepta el usuario objetivo para actualización remota NOVAOS.
- [ ] Ejecutar el nuevo build de ISO en GitHub Actions.
- [ ] Verificar tamaño, checksum y artefacto publicado.
- [ ] Probar arranque UEFI/BIOS, Calamares y hardware en la HP All-in-One.

## Limitaciones
NOVAOS es Linux, no macOS. AppMenu solo funciona con aplicaciones compatibles. fwupd solo muestra firmware disponible para el hardware y los catálogos configurados. La consulta remota NOVAOS necesita token local cuando el repositorio es privado. La prueba CI no sustituye la prueba física del HP.
