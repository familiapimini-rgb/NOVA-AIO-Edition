# NOVAOS 1.0 — Debian 13 con escritorio inspirado en macOS

NOVAOS es un sistema independiente basado en Debian 13 Trixie amd64, XFCE y Plank. Su presentación toma referencias visuales de macOS 27 Golden Gate usando temas y recursos originales NOVA. No es macOS ni instala componentes propietarios de Apple.

## Escritorio
- Barra superior NOVA con menú AppMenu/GTK compatible, bandeja, Wi-Fi, audio, reloj y memoria disponible.
- Dock Plank horizontal, centrado, translúcido, con ampliación de iconos, rebote y ocultación inteligente.
- NOVA Finder (Thunar), Launchpad, Terminal, Firefox, ajustes y centro de componentes.
- WhiteSur, Inter, wallpaper NOVA original, LightDM y Plymouth con logo y animación propios.
- Atajos Super+E Finder, Super+Enter Terminal, Super+Espacio Launchpad, Super+L bloqueo, Super+Q cerrar y Super+Shift+3/4 capturas.

## Perfil NOVA Gaming / ASUS
- Mantiene la base NOVA AIO (Debian 13 Trixie, XFCE, Calamares, escritorio y actualizador).
- Añade kernel Debian firmado desde trixie-backports y firmware Intel, MediaTek, SOF, microcódigo Intel y firmware gráfico/audio.
- Añade diagnóstico local de TPM 2.0, Secure Boot, arranque medido, IOMMU/VT-d, Lockdown integrity, kexec y BPF LSM.
- Incluye acceso al instalador oficial de Epic Games Launcher. La aceptación de Fortnite/EAC depende de la validación real de Epic en el equipo; el diagnóstico local no equivale a certificación.

## NOVA Update
Centro gráfico que muestra versiones NOVAOS, Debian y kernel, busca paquetes del sistema, kernel, firmware, Mesa y drivers, comprueba firmware compatible mediante fwupd y consulta la revisión de NOVAOS en GitHub.

Un temporizador systemd ejecuta comprobaciones diarias. Las comprobaciones no instalan nada automáticamente: instalar paquetes, firmware o revisiones NOVAOS requiere autorización y confirmación. No se realiza una actualización UEFI en segundo plano.

Como el repositorio de NOVAOS es privado, la búsqueda/actualización de su rama requiere un token Fine-grained de solo lectura (Contents: Read) guardado localmente en `/etc/novaos-updater-token` con permisos 0600. El token nunca se incluye en GitHub ni en la ISO.

## Fortnite y Warframe
- Fortnite está en beta para Linux desde el 2 de diciembre de 2026 mediante Epic Games Launcher + Proton + EAC Linux v2. NOVA incorpora los parámetros de seguridad y un diagnóstico local, pero Epic debe aceptar la cadena Secure Boot/TPM del equipo. No se promete acceso a torneos ni aceptación automática.
- Warframe se instala desde Steam y se ejecuta mediante Proton. NOVA incluye Steam, integración de dispositivos y bibliotecas gráficas Vulkan/OpenGL de 32 bits.
- El perfil Gaming incorpora kernel Debian firmado de trixie-backports, firmware Intel/MediaTek y herramientas de verificación. La prueba final debe hacerse en el ASUS X1502VA.

Guías oficiales: [Fortnite en Linux](https://www.epicgames.com/help/c-34254770/c-38015632/puedo-jugar-fortnite-en-linux-a22610900) · [Epic EAC Linux v2](https://onlineservices.epicgames.com/news/introducing-easy-anti-cheat-linux-v2) · [Warframe en Steam](https://store.steampowered.com/app/230410/Warframe/).

## Construcción de la ISO
Abre GitHub Actions y ejecuta **Build NOVA AIO ISO**. El workflow prepara Python, valida scripts y estructura y compila una ISO híbrida BIOS/UEFI de Debian 13. El artefacto incluye ISO y SHA-256 solo cuando el build termina correctamente y la imagen queda por debajo de 3.500.000.000 bytes.

## Instalación
La guía completa de USB, arranque HP, prueba Live y Calamares está en [GRABAR_USB.md](GRABAR_USB.md). Haz copia de seguridad antes del particionado y prueba el hardware en Live.

## Instalar el escritorio en Debian existente
    git pull --ff-only origin main
    chmod +x install-nova-desktop.sh
    sudo ./install-nova-desktop.sh

## Límites
El menú global depende de AppMenu en cada aplicación. XFCE/Plank no implementan Genie exacto de macOS. fwupd solo ofrece firmware soportado por el dispositivo y su catálogo. El acceso remoto NOVAOS requiere credenciales locales para el repositorio privado. El perfil Gaming usa la rama `novaos-gaming-eac`.


## Wi-Fi y compatibilidad de adaptadores

NOVA incluye los módulos Wi-Fi del kernel Linux para Intel, MediaTek, Realtek, Qualcomm/Atheros y Broadcom, junto con los paquetes de firmware redistribuibles de Debian. No existe un único controlador genérico que pueda sustituir los drivers específicos de cada chipset.

Para el ASUS X1502VA con MediaTek MT7902 (PCI 14c3:7902), se usa el driver mainline `mt7921e` del kernel Debian 7.1+; no se instalan módulos externos sin firmar, para preservar Secure Boot y el perfil EAC. El perfil NOVA configura el dominio regulatorio CO, desactiva el ahorro de energía Wi-Fi y ASPM de mt7921e, evita MAC aleatoria durante el escaneo, desbloquea y activa el radio al inicio.

En el escritorio Live está disponible «Diagnóstico y reparación Wi-Fi NOVA». Puede activar el radio y guardar un informe local de firmware, escaneo, autenticación, NetworkManager y mensajes del kernel. El diagnóstico todavía requiere una prueba física del equipo y no certifica conectividad antes de ejecutarse.
