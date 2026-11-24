# Estado de verificación

- [x] Estructura de proyecto y constructor Debian 13 creados.
- [x] Script de compilación con comprobación de espacio y límite de ISO.
- [x] Perfil visual de primer inicio: WhiteSur, iconos, cursor, wallpaper NOVA, barra superior y dock Plank.
- [x] Script local para aplicar el perfil a una instalación Debian XFCE existente.
- [x] Temas externos fijados a revisiones concretas y con fallback cuando la descarga no está disponible.
- [x] ZRAM zstd preparada en el hook y en el instalador local.
- [x] Validador ampliado para comprobar la nueva estructura y sintaxis.
- [ ] Resolución de todos los paquetes mediante APT en una compilación real.
- [ ] Compilación real de ISO en Debian 13/GitHub Actions.
- [ ] Verificación del tamaño y SHA-256 del artefacto construido.
- [ ] Arranque BIOS y UEFI en máquina virtual y en el HP físico.
- [ ] Pruebas físicas de Wi-Fi, GPU, audio, cámara, suspensión y Calamares.
- [ ] Verificación visual del dock, panel y temas después de iniciar sesión.

**Límite explícito:** XFCE/Plank no implementan el efecto Genie/Magic Lamp exacto de macOS ni un menú global para todas las aplicaciones. No se marcarán como funciones logradas. El perfil sí activa zoom, rebote, sombras, composición, auto-ocultación y accesos directos.

Una validación de sintaxis no equivale a una compilación, y una compilación no equivale a una prueba de hardware.
