# NOVAOS CachyOS EAC — plan de migración

## Objetivo

Crear una edición NOVAOS ultraligera para ASUS VivoBook 15 X1502VA (Core i5-13420H, Intel iGPU, 16 GB RAM, MediaTek MT7902 PCI 14c3:7902, NVMe 512 GB), basada en CachyOS/Arch Linux y preparada para la beta Linux de Fortnite mediante EAC Linux v2.

Esta rama se separa de `novaos-gaming-eac`. No sustituye ni borra la edición Debian existente.

## Cambio de arquitectura de compilación

La rama Debian actual usa Debian Live Build, paquete-listas apt, hooks chroot y un contenedor Debian Trixie. Eso no construye CachyOS. La edición CachyOS debe migrarse a la herramienta/plantillas oficiales de CachyOS Live ISO o a un perfil archiso mantenible, con repositorios y claves de CachyOS. No reutilizar hooks apt ni fingir que cambiar el nombre de la distribución la convierte en Arch.

## Base y arranque

- CachyOS minimal, arquitectura x86_64.
- Preferir el kernel oficial `linux-cachyos-eac` y su cadena de arranque firmada cuando esté disponible en los repositorios oficiales.
- Mantener un perfil de arranque Secure Boot verificable. No borrar claves UEFI ni desactivar Secure Boot por defecto.
- Validar los requisitos EAC con `eac-status`; no declarar Fortnite compatible solo porque el paquete esté instalado.
- Mantener una ruta de arranque de rescate sin tocar Windows/BitLocker.

## Escritorio mínimo NOVA

- Openbox como gestor de ventanas.
- Tint2 como barra superior NOVA (reloj, red, audio, batería y sensores).
- Plank con auto-hide para el dock.
- Picom solo si la GPU/driver soporta composición fluida; ofrecer modo sin compositor.
- Thunar + gvfs como gestor de archivos.
- Gestor de sesiones ligero y NetworkManager.
- Navegador ligero seleccionable (Firefox/Firefox ESR o Chromium según disponibilidad y consumo medido); no incluir dos navegadores por defecto.
- Centro NOVA de actualizaciones que use el gestor nativo de paquetes, muestre cambios y solicite confirmación; nunca ejecutar actualizaciones silenciosas.

## Hardware y control térmico

- Intel iGPU: Mesa, Vulkan Intel, VA-API y firmware disponible en CachyOS.
- Intel CPU: microcode Intel, thermald opcional, sensores y power-profiles-daemon si no duplica controles.
- MT7902: primero probar el controlador upstream `mt7921e` y firmware Mediatek del kernel/paquete oficial. Confirmar PCI ID 14c3:7902, interfaz, escaneo, asociación WPA y DHCP en el ASUS físico. No usar instaladores comunitarios que creen módulos stub o sustituyan firmware con symlinks.
- PL1/PL2: interfaz NOVA sobre Intel RAPL/powercap, validar permisos, rangos, persistencia y lectura posterior antes de aplicar valores.
- PROCHOT: no ofrecer un deslizador para desactivar o elevar límites térmicos. Exponer solo lectura/estado y controles seguros que el firmware/kernel soporten; no escribir MSR arbitrarios ni neutralizar protecciones térmicas.
- Ventiladores: detectar primero capacidades reales del X1502VA. asusctl solo puede cambiar curvas en modelos compatibles; no prometer control manual universal. Si el EC no expone control soportado, conservar curva BIOS y mostrar que la función no está disponible.
- Temperaturas: lm_sensors + interfaz NOVA de lectura; no forzar módulos de sensores no identificados.

## Memoria y equivalencia ISLC

ISLC es una herramienta de Windows y no se debe empaquetar como si fuera nativa de Linux. Implementar una alternativa Linux ligera:
- zram con zstd y tamaño conservador;
- PSI/memoria disponible y presión en el panel;
- systemd-oomd o earlyoom, solo uno y con configuración prudente;
- limpieza de cachés bajo demanda, nunca vaciar page cache periódicamente;
- no ejecutar optimizadores milagrosos ni servicios residentes innecesarios.

## Paquetes de juego y gráficos

- Steam/Proton y bibliotecas Vulkan/32-bit necesarias.
- GameMode y MangoHud opcionales.
- No preinstalar Fortnite ni redistribuir componentes de Epic.
- EAC status/diagnóstico y guía de activación, sin afirmar certificación o compatibilidad hasta probar el flujo oficial en el equipo.

## Criterios de aceptación antes de publicar ISO

1. Build reproducible y checksum SHA256.
2. Arranque UEFI y Secure Boot documentados; comprobar que Windows sigue arrancable.
3. Live y sistema instalado probados por separado.
4. MT7902: `lspci -nnk`, módulo, firmware, interfaz, escaneo de redes, conexión WPA y DHCP.
5. Intel GPU: aceleración Mesa/Vulkan/VA-API comprobada.
6. Audio, touchpad, suspensión, brillo, batería y temperatura comprobados.
7. PL1/PL2: lectura/escritura segura y persistencia verificada; PROCHOT nunca se desprotege.
8. Ventilador: solo habilitar UI de curva si el firmware del modelo realmente la admite.
9. Medir RAM en reposo tras iniciar sesión y tamaño instalado en disco; publicar mediciones reales, no objetivos como resultados.
10. EAC: `eac-status` correcto y juego lanzado con la cadena firmada; si no se prueba, etiquetar como pendiente.

## Política de honestidad

Un build verde solo demuestra que se construyó la imagen. No demuestra que Wi-Fi, ventiladores, Secure Boot o Fortnite funcionen en el portátil. La ISO solo se marca como probada después de tests físicos, y los elementos no probados se enumeran expresamente.
