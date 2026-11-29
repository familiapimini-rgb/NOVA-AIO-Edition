# NOVAOS ULTIMATE — especificación maestra

**Base:** Debian 13 Trixie amd64.  
**Shell principal:** Cutefish Desktop nativo sobre Wayland.  
**Referencia:** experiencia macOS contemporánea, implementada con software libre y arte original NOVA.  
**Hardware inicial:** HP All-in-One Ryzen 5 3500U / Radeon Vega.

## Arquitectura obligatoria

NOVAOS debe utilizar Cutefish como escritorio real, no como skin. El compositor Wayland, dock, barra superior, menú global, lanzador, bloqueo de sesión y display manager deben ser componentes nativos de Cutefish. No deben cargarse simultáneamente XFCE, Plank, Picom ni LightDM.

Cutefish Installer es el instalador de la sesión Live. El autologin se habilita en la memoria temporal Live y no debe quedar activado después de la instalación.

## Identidad NOVA

Se mantienen Plymouth y marca NOVA, fondos de naturaleza originales (río, costa, cascada, lago y dunas), NOVA Update, NOVA Hardware Report, sincronización horaria y ZRAM. Se conservan firmware, microcódigo, Mesa, conectividad y servicios de audio.

## Rendimiento y validación

El objetivo es una experiencia fluida y eficiente en equipos Intel/AMD x86_64. Ninguna cifra de RAM, temperatura ni compatibilidad universal se publica sin medirla en hardware real. La CI debe inspeccionar la ISO final y rechazar paquetes del escritorio anterior. La prueba física debe validar Wayland, GPU, red, audio, cámara, suspensión, temperaturas y el instalador antes de escribir el disco interno.

## Principio de entrega

Una compilación exitosa no basta: la ISO debe contener el escritorio Cutefish real, pasar la inspección de SquashFS y arrancar en el hardware objetivo. No se presentará una ISO de XFCE disfrazada como macOS.
