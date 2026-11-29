# Arquitectura objetivo — NOVAOS con entorno de escritorio propio

**Estado:** propuesta de arquitectura para el desarrollo de NOVAOS. Este documento describe el producto deseado; no afirma que los componentes estén ya implementados o probados.

## 1. Qué estamos construyendo

NOVAOS es una distribución/sistema operativo GNU/Linux propio basado en Debian 13 Trixie amd64. Debian aporta kernel, controladores, firmware, sistema base y compatibilidad de hardware. NOVA aporta la identidad, integración del sistema, herramientas, instalador, actualizaciones y, como objetivo central, **su propio entorno de escritorio: NOVA Desktop / NOVA Shell**.

macOS y Cutefish son referencias de diseño e interacción. NOVAOS no debe convertirse en una instalación de Cutefish con otro wallpaper, ni en XFCE con Plank/Picom y un tema. Tampoco se pretende reescribir el kernel de Linux: se construye una distribución diferenciada y una experiencia de escritorio propia sobre componentes Linux mantenibles.

## 2. Recuperar lo que ya existía

La rama `redesign/macos-inspired-desktop` contiene trabajo aprovechable que debe auditarse, corregirse y evolucionarse:

- `nova-launchpad.py`: primer launcher NOVA con búsqueda, categorías y cuadrícula.
- `nova-compositor`, `gtk.css`, tema `NOVA-Glass` y scripts de barra: prototipos visuales y de integración, no arquitectura final.
- Aplicaciones/entradas NOVA: Finder, Settings, About, Update y Hardware Report.
- Iconografía NOVA, fondos propios de naturaleza, generación de recursos Plymouth, sonido de inicio y scripts de configuración.
- Elementos del sistema: Debian 13, firmware y microcódigo, Mesa/Vulkan/VA-API, NetworkManager, PipeWire, Bluetooth, ZRAM, sincronización horaria y arranque BIOS/UEFI.

No borrar este trabajo al cambiar de arquitectura. Revisar cada componente y mantener lo que sea funcional, seguro y compatible.

## 3. Arquitectura de escritorio propia

La sesión debe tener un punto de entrada claro y comprobable: `nova-session`. Esa sesión inicia el compositor seleccionado y los procesos de interfaz propios de NOVA.

### Componentes de producto

- **NOVA Shell:** proceso principal que coordina la experiencia, configuración, estado y ciclo de vida de paneles.
- **NOVA Top Bar:** barra superior, menú/identidad NOVA, reloj y controles de estado.
- **NOVA Dock:** dock inferior centrado, flotante, translúcido, con auto-hide y animaciones.
- **NOVA Launcher:** evolución del launcher existente con búsqueda, categorías y teclado.
- **NOVA Control Center:** red, audio, Bluetooth, energía, pantalla, apariencia y ajustes rápidos.
- **NOVA Desktop / Overview:** fondo, escritorios, selector de ventanas, notificaciones y menú de sesión.
- **NOVA Finder:** gestor de archivos integrado con el diseño y acciones del sistema.
- **NOVA Greeter / Lock Screen:** acceso y bloqueo con fondo de naturaleza, reloj grande y perfil/entrada de contraseña.
- **NOVA Settings / Update / Hardware Report:** herramientas propias ya iniciadas, integradas como aplicaciones del sistema.

Cada módulo debe tener una interfaz definida y poder reiniciarse sin tumbar toda la sesión cuando sea viable.

### Compositor: decisión basada en pruebas

No acoplar NOVA a Cutefish Desktop. Hacer una prueba técnica comparativa en Debian 13 y el HP Ryzen 5 3500U/Vega antes de fijar el compositor. Priorizar una base Wayland ligera y mantenible (por ejemplo, labwc/wlroots) y comprobar explícitamente los protocolos necesarios para paneles/dock, ventanas, capturas, bloqueo, escalado y aceleración. Mantener una ruta X11 de respaldo si Wayland no supera la validación en el hardware objetivo.

El compositor es una dependencia técnica; el shell, paneles, dock, launcher, ajustes, identidad y comportamiento del escritorio son de NOVA. No declarar un stack ganador por preferencia: documentar dependencias, consumo, compatibilidad y pruebas.

## 4. Lenguaje visual

Inspirarse en la claridad, composición, animación y materiales de macOS y Cutefish, pero crear recursos NOVA originales:

- Barra superior con menú a la izquierda y reloj/estado a la derecha.
- Dock glass flotante, compacto y centrado; solo el dock debe ser translúcido. Evitar una banda borrosa permanente en el borde inferior.
- Ventanas con esquinas suaves, sombras moderadas, espaciado consistente y controles claros.
- Launcher a pantalla completa con búsqueda y cuadrícula.
- Centro de control desplegable y notificaciones coherentes.
- Finder con barra lateral, vistas y navegación consistentes.
- Login/lockscreen con reloj centrado, cuenta/avatar más abajo y campo de contraseña.
- Fondos seleccionables: ríos, costas, cascadas, lagos y dunas; identidad NOVA en inicio y apagado.

No usar logos ni recursos propietarios de Apple; no presentar mockups como capturas de software real.

## 5. Restricciones del producto

- Primera plataforma: PCs x86_64 Intel/AMD; validar especialmente HP All-in-One Ryzen 5 3500U con Radeon Vega y aproximadamente 4.7 GiB de RAM.
- Mantener compatibilidad con Debian 13 y sus actualizaciones de seguridad.
- Favorecer bajo consumo en reposo, arranque rápido, estabilidad y funcionamiento fluido en HDD; medir el resultado, no inventar cifras.
- Conservar firmware/microcódigo amplio, red, audio, Bluetooth, USB, suspensión y soporte gráfico.
- ISO máxima: 3,500,000,000 bytes para la Kingston USB de 4 GB.
- El instalador no debe particionar ni modificar discos sin una acción deliberada del usuario.

## 6. Fases y criterios de aceptación

1. **Inventario y arquitectura:** localizar cada activo previo, separar prototipos de componentes utilizables y comparar compositores.
2. **Sesión mínima:** entrar y salir de `nova-session` de forma repetible, con logs legibles y sin login loop.
3. **Shell funcional:** Top Bar, Dock, Launcher, Control Center, Overview y Finder integrados.
4. **Identidad completa:** Greeter/Lock Screen, iconos, ventanas, wallpapers, sonido y Plymouth.
5. **Rendimiento y hardware:** medir RAM, CPU, GPU, tiempos de arranque, estabilidad, vídeo, Wi-Fi, audio, cámara, Bluetooth, USB y suspensión.
6. **Release candidate:** generar ISO, verificar checksum/BIOS/UEFI/SquashFS y adjuntar capturas reales de la sesión arrancada.

Una compilación correcta o una lista de paquetes instalados no certifica el escritorio. No llamar terminada una versión hasta que el login funcione, NOVA Shell permanezca estable y exista evidencia del escritorio real.

## 7. Lo que se considera incorrecto

- Instalar `cutefish-desktop` como solución final del producto.
- Volver a usar XFCE + Plank + Picom como escritorio terminado.
- Cambiar únicamente tema, iconos o fondo y llamarlo NOVA Desktop.
- Publicar como verificada una ISO que no haya iniciado sesión.
- Sustituir pruebas reales por renders, mockups o capturas de una sesión distinta.
