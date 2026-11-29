# Especificaciones NOVAOS 1.0 — Cutefish Edition

| Área | Diseño |
|---|---|
| Base | Debian 13 Trixie |
| Arquitectura ISO | amd64 |
| Escritorio principal | Cutefish Desktop nativo |
| Sesión | Wayland; XWayland para compatibilidad X11 |
| Compositor / ventanas | Cutefish |
| Dock | Dock nativo Cutefish con ampliación |
| Barra superior | Menú global nativo Cutefish |
| Launcher | Lanzador Cutefish |
| Login / bloqueo | Cutefish DM y lock screen de Cutefish |
| Finder | Cutefish File Manager |
| Configuración | Cutefish Settings |
| Navegador | Firefox ESR |
| Fondos | Cutefish + paisajes originales NOVA |
| Arranque | Plymouth NOVA original |
| Instalador Live | Cutefish Installer |
| Gráficos | Mesa, Vulkan, VA-API y firmware AMD/Intel/NVIDIA |
| Red | NetworkManager y firmware de red |
| Audio | PipeWire, WirePlumber y ALSA |
| Memoria | ZRAM zstd, 50 % inicial |
| Hora | systemd-timesyncd, America/Bogota |
| Idioma | es_CO.UTF-8 |
| BIOS / UEFI | ISO híbrida |
| Límite ISO | 3.500.000.000 bytes |

## Requisitos gráficos

Cutefish utiliza un compositor Wayland nativo. El equipo debe proporcionar KMS y aceleración EGL/OpenGL ES. XWayland cubre aplicaciones X11; no convierte una GPU sin aceleración compatible en una GPU soportada.

## Criterios de aceptación

La ISO no debe incluir XFCE, XFWM, Plank, Picom, LightDM, Calamares ni Nemo. El Live debe incluir Cutefish Desktop, Cutefish DM, Cutefish Installer, firmware, Mesa, conectividad y audio. El inicio automático de Live no debe persistir tras instalar. El consumo y la compatibilidad se publican solo después de medirlos en hardware físico.
