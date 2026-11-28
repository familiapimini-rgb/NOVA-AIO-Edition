# NOVAOS 1.0 — Debian 13 con escritorio inspirado en macOS

NOVAOS es un sistema independiente basado en Debian 13 Trixie amd64, XFCE y Plank. Su presentación toma referencias visuales de macOS 27 Golden Gate usando temas y recursos originales NOVA. No es macOS ni instala componentes propietarios de Apple.

## Escritorio
- Barra superior NOVA con menú AppMenu/GTK compatible, bandeja, Wi-Fi, audio, reloj y memoria disponible.
- Dock Plank horizontal, centrado, translúcido, con ampliación de iconos, rebote y ocultación inteligente.
- NOVA Finder (Nemo), Launchpad, Terminal, Firefox, ajustes, NOVA Effects y centro de componentes.
- WhiteSur, Inter, wallpaper NOVA original, LightDM y Plymouth con logo y animación propios.
- Atajos Super+E Finder, Super+Enter Terminal, Super+Espacio Launchpad, Super+L bloqueo, Super+Q cerrar y Super+Shift+3/4 capturas.

## NOVA Effects: apariencia y rendimiento adaptativos

La instalación base ahora mantiene Magic Lamp como complemento opcional: ejecuta `bash scripts/install-nova-magic-lamp.sh` para instalar Compiz cuando quieras. Así el sistema base no carga esos paquetes si no los necesitas. Para registrar consumo sin modificar nada: `bash scripts/nova-idle-snapshot.sh`.
NOVA Effects añade perfiles Automático, Cristal, Equilibrado y Compatibilidad. Automático selecciona desenfoque dual-kawase con GLX acelerado y al menos 8 GiB de RAM; usa Equilibrado entre 4 y 8 GiB si hay aceleración; y recurre a XRender/XFWM en equipos modestos o sin aceleración directa. El perfil Cristal se puede solicitar manualmente, pero vuelve a un modo seguro si Picom/GLX no arranca. Magic Lamp de Compiz sigue disponible como opción avanzada cuando sus componentes y configuración existen.

El perfil Cristal limita el desenfoque a superficies translúcidas; no añade una banda borrosa fija al borde inferior ni difumina el escritorio completo. Los controladores, firmware, NetworkManager, audio, instalación y diagnóstico de hardware no se eliminan para reducir consumo.

La documentación técnica, los criterios de detección y el protocolo de medición están en [NOVA-PERFORMANCE-AND-GLASS.md](NOVA-PERFORMANCE-AND-GLASS.md). Los umbrales son reglas iniciales conservadoras, no resultados de benchmark; deben validarse en equipos reales.

## NOVA Update
Centro gráfico que muestra versiones NOVAOS, Debian y kernel, busca paquetes del sistema, kernel, firmware, Mesa y drivers, comprueba firmware compatible mediante fwupd y consulta la revisión de NOVAOS en GitHub.

Un temporizador systemd ejecuta comprobaciones diarias. Las comprobaciones no instalan nada automáticamente: instalar paquetes, firmware o revisiones NOVAOS requiere autorización y confirmación. No se realiza una actualización UEFI en segundo plano.

Como el repositorio de NOVAOS es privado, la búsqueda/actualización de su rama requiere un token Fine-grained de solo lectura (Contents: Read) guardado localmente en `/etc/novaos-updater-token` con permisos 0600. El token nunca se incluye en GitHub ni en la ISO.

## Compilación y validación de la ISO Live

Abre [GitHub Actions](https://github.com/familiapimini-rgb/NOVA-AIO-Edition/actions) y ejecuta **NOVAOS — Validate, Build, and Verify Live ISO**, o envía un commit/PR a las ramas supervisadas.

El pipeline tiene cuatro etapas:
1. **Validate:** estructura, Bash, Python, SVG, lanzadores, paquetes, recursos Plymouth, CrackLib y configuración.
2. **Build:** construye la ISO híbrida Debian 13 amd64 para BIOS/UEFI y genera SHA-256.
3. **Verify Live:** descarga la ISO de esa misma ejecución, extrae `live/filesystem.squashfs`, comprueba el arranque, paquetes instalados, componentes NOVA, hashes de archivos, Calamares/unpackfs y el commit de origen.
4. **Publish:** solo publica una prerelease desde la rama de rediseño cuando la verificación Live termina correctamente.

Artefactos por ejecución:
- `NOVAOS-Build-Diagnostics-…`: log de compilación, incluso cuando falla.
- `NOVAOS-Live-Candidate-…`: ISO y SHA-256 candidatos.
- `NOVAOS-Live-Parity-Report-…`: informe de inspección y paridad.

La instalación de Calamares despliega la raíz Live mediante `unpackfs`; así el escritorio instalado procede del mismo SquashFS que se probó en Live. Las diferencias intencionales son el usuario creado durante la instalación, el autologin exclusivo de Live (eliminado antes de LightDM en el primer arranque instalado) y la retirada de paquetes que solo necesita la sesión Live (`live-boot`, `live-config` y ajustes del instalador). Estas limpiezas no sustituyen ni reconstruyen el escritorio NOVA.

La prueba CI valida la estructura de la imagen y la igualdad de archivos, pero no sustituye el arranque físico en cada equipo. Sigue [PRUEBAS-LIVE-Y-PARIDAD.md](PRUEBAS-LIVE-Y-PARIDAD.md) para la validación de pantalla, gráficos, Wi-Fi, audio, cámara, suspensión y Calamares real.

## Instalación
La guía completa de USB, arranque HP, prueba Live y Calamares está en [GRABAR_USB.md](GRABAR_USB.md). Haz copia de seguridad antes del particionado y prueba el hardware en Live.

## Instalar el escritorio en Debian existente
    git pull --ff-only origin main
    chmod +x install-nova-desktop.sh
    sudo ./install-nova-desktop.sh

## Límites
La edición actual conserva XFCE/X11 para favorecer la compatibilidad con equipos antiguos y controladores heredados. Picom aplica efectos adaptativos; esto no es todavía un compositor Wayland propio como Cutefish y no implementa Genie exacto de macOS. El menú global depende de AppMenu en cada aplicación. fwupd solo ofrece firmware soportado por el dispositivo y su catálogo. El acceso remoto NOVAOS requiere credenciales locales para el repositorio privado.

 
## Compatibilidad de hardware (PC x86_64)
La ISO incluye el kernel amd64 de Debian Trixie Backports y firmware para familias Intel, AMD, NVIDIA/Nouveau, Realtek, MediaTek/Ralink, Qualcomm/Atheros, Broadcom/Cypress, Marvell y otros controladores incluidos en Debian. También incorpora microcódigo Intel/AMD, drivers Xorg de respaldo, Mesa/Vulkan, perfiles ALSA/PipeWire y soporte Bluetooth/NetworkManager.

Para diagnosticar un equipo, abre **NOVA Hardware Report** desde el menú o ejecuta `nova-hardware-report` en una terminal. El informe se guarda en tu carpeta personal e incluye IDs PCI/USB, módulos activos, estado de radio, audio, gráficos y mensajes relevantes de firmware.

**Alcance real:** esta edición ISO es amd64 para PCs Intel/AMD de 64 bits, incluyendo portátiles, sobremesas y equipos armados; no es una ISO ARM64. La cobertura mejora sustancialmente, pero no existe compatibilidad universal garantizada: algunos adaptadores Wi-Fi Broadcom/Realtek recientes, GPUs NVIDIA que requieren el controlador propietario, lectores biométricos, teclas especiales o dispositivos OEM pueden necesitar firmware/controlador adicional o un kernel posterior. El controlador NVIDIA propietario no se instala por defecto. Comprueba el informe de hardware antes de declarar un equipo incompatible.
