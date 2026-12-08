# Especificaciones de NOVAOS 1.0

| Área | Configuración |
|---|---|
| Base | Debian 13 Trixie |
| Arquitectura | amd64 |
| Escritorio | XFCE 4.20 + XFWM |
| Referencia visual | macOS 27 Golden Gate; recursos NOVA originales |
| Barra superior | Menú NOVA, AppMenu GTK compatible, bandeja, Wi-Fi, audio, reloj y RAM |
| Batería | Applet condicional cuando el equipo expone una batería |
| Dock | Plank NOVA Glass, horizontal, centrado, auto-ocultación inteligente, zoom y rebote |
| Finder | Thunar con identidad NOVA Finder |
| Wallpaper | Cintas abstractas originales NOVA azul/violeta |
| Acceso | LightDM GTK Greeter con fondo y reloj |
| Boot | Plymouth NOVA con marca original y barra de progreso |
| Sonido | Tono original generado localmente al iniciar XFCE |
| Componentes | CPU, hilos, RAM total/libre, GPU/driver, discos, BIOS, red y batería |
| Gráficos | AMDGPU + Intel iGPU, Mesa y firmware AMD/Intel |
| Red | NetworkManager, nm-applet y firmware común, incluido MediaTek |
| Audio | PipeWire, WirePlumber y Pavucontrol |
| Memoria | ZRAM zstd, porcentaje inicial 50 |
| Aplicaciones | Firefox ESR, Thunar, Terminal, App Finder, Pavucontrol, Mousepad |
| Idioma | es_CO.UTF-8 |
| Zona horaria | America/Bogota |
| Instalador | Calamares |
| ISO | Live híbrida BIOS + UEFI, Calamares, kernel Debian firmado desde backports |

## Perfil Gaming / EAC Linux v2
Incluye herramientas locales para revisar Secure Boot, TPM 2.0, registro de arranque medido, IOMMU, Lockdown integrity, kexec, BPF LSM y firma del kernel; incorpora firmware Intel/MediaTek y microcódigo. El resultado del script es diagnóstico, no certificación. Epic debe aceptar la cadena de confianza y el equipo al iniciar Fortnite.

## Comparación con familias Mac

El centro de componentes usa DMI y chasis para comparar el formato físico de la PC con MacBook, iMac, Mac mini o Mac Studio. No declara que una CPU AMD sea equivalente a un chip Apple Silicon ni inventa FPS, autonomía o potencia.

## Límites conocidos

El menú global solo puede extraer menús de aplicaciones compatibles con GTK/AppMenu. Aplicaciones Qt, navegadores y apps con menús propios pueden conservar su barra interna. XFCE/Plank no proporcionan el efecto Genie exacto de macOS. Plymouth necesita KMS/DRM temprano; el sonido se reproduce al entrar al escritorio. Ninguna de estas funciones se marcará como probada hasta verificarlo en hardware físico.

## Rendimiento

Se mantiene XFCE, se evita una suite de software pesada y se activa ZRAM zstd. Las animaciones usan el compositor y dock disponibles para conservar recursos en equipos modestos. No se promete un consumo fijo de RAM o rendimiento universal.
