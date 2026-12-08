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
- [x] NOVA ASUS Control: perfiles ACPI/power-profiles-daemon, Intel RAPL 18/30 W solo si el hardware lo permite, thermald y estado fwupd.
- [x] ZRAM zstd al 50% y panel de memoria; no vacía manualmente page cache.
- [x] Validación de kernel firmado >= 7.1, driver mt7921e y firmware MT7902.
- [ ] Ejecutar el nuevo build de ISO en GitHub Actions.
- [ ] Verificar tamaño, checksum y artefacto publicado.
- [ ] Probar arranque UEFI/BIOS, Calamares y hardware en la HP All-in-One.

## Limitaciones
G-Helper, ThrottleStop e ISLC son utilidades Windows, no aplicaciones Linux. NOVA incluye equivalentes nativos. El control de perfil/ventilador depende del firmware ASUS. RAPL solo escribe límites cuando sysfs lo permite; no se altera PROCHOT ni se fuerza undervolt.
NOVAOS es Linux, no macOS. AppMenu solo funciona con aplicaciones compatibles. fwupd solo muestra firmware disponible para el hardware y los catálogos configurados. La consulta remota NOVAOS necesita token local cuando el repositorio es privado. La prueba CI no sustituye la prueba física del HP.
