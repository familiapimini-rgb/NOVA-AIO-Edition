# Especificaciones de NOVAOS CachyOS Secure Boot

| Área | Implementación |
|---|---|
| Base | CachyOS / Arch Linux x86_64 |
| Fuente Live | CachyOS Live ISO fijada al commit 03b8f5ea37907f2cd9b1752d83e1d26b5358684f |
| Constructor | ArchISO / mkarchiso |
| Escritorio | Openbox + Tint2 + Plank + Picom |
| Inicio de sesión | LightDM GTK Greeter |
| Gestor de archivos | Thunar + GVFS |
| Navegador | Firefox |
| Gráficos | Mesa, Vulkan Intel y bibliotecas de 32 bits para juegos |
| Audio | PipeWire + WirePlumber + ALSA |
| Red | NetworkManager, wpa_supplicant, iw, rfkill, firmware Intel/MediaTek |
| Wi‑Fi objetivo | MediaTek MT7902 PCI 14c3:7902, driver mt7921e |
| Kernel | linux-cachyos y kernel linux-cachyos-eac de CachyOS |
| Instalador | Calamares |
| Memoria | ZRAM zstd + supervisor PSI NOVA |
| Actualizaciones | Pacman/CachyOS; NOVA Update y fwupd para estado del sistema/firmware compatible |
| Medio | ISO híbrida BIOS/UEFI; Secure Boot aplica a UEFI |

## Cadena de arranque Secure Boot

UEFI valida shim firmado por Microsoft. Shim valida el GRUB Live firmado con la MOK pública NOVA; GRUB comprueba que shim_lock esté activo y carga el kernel Live firmado con la misma MOK. El usuario enrola esa clave pública en MokManager durante el primer arranque.

En instalación UEFI con Secure Boot activo, Calamares ejecuta el hook NOVA después del bootloader estándar. El hook crea una MOK independiente por instalación, firma el kernel regular y una plantilla GRUB de NOVA, programa el enrolamiento en MokManager y añade una entrada UEFI independiente. Windows Boot Manager y el archivo EFI fallback se conservan.

La ruta Syslinux Legacy se mantiene por compatibilidad BIOS; no proporciona Secure Boot.

## Componentes NOVA

- Panel Tint2, dock Plank NOVA Glass, Openbox, Picom y accesos de escritorio.
- NOVA Finder, Settings, Update, Hardware Assistant y diagnóstico Wi‑Fi.
- NOVA ASUS Control: perfiles de energía y límites Intel RAPL solo cuando la plataforma expone interfaces compatibles.
- NOVA Memory Guard: PSI y políticas de memoria; ZRAM zstd.
- NOVA Fortnite/EAC Assistant: configuración e informes; no sustituye la verificación del servicio de Epic.

## Hardware objetivo

ASUS VivoBook 15 X1502VA, Intel Core i5-13420H, 16 GB de RAM, SSD NVMe 512 GB, MediaTek MT7902. El perfil se desarrolla para este equipo, pero los componentes pueden variar entre revisiones del portátil.

## Límites y validación

Un paquete presente o un alias PCI validado durante el build no demuestra que un dispositivo funcione físicamente. La compatibilidad Wi‑Fi, Secure Boot en firmware ASUS, suspensión, control del ventilador, rendimiento de juegos y preservación de Windows deben probarse en el equipo real. No se modifican PROCHOT, voltajes ni curvas EC no soportadas.
