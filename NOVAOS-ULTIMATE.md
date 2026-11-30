# NOVAOS ULTIMATE — especificación histórica del prototipo XFCE

> **DOCUMENTO LEGADO — NO DEFINE NOVAOS 1.0.0.**
> Sus referencias a XFCE/XFWM, LightDM, Plank y Picom pertenecen a una etapa anterior del prototipo.
> La arquitectura vigente es [ARQUITECTURA-NOVAOS-OWN-SHELL.md](ARQUITECTURA-NOVAOS-OWN-SHELL.md), que define el fork del shell Cutefish con identidad NOVA.

# NOVAOS ULTIMATE
## Especificación maestra, arquitectura y criterios de aceptación

**Proyecto:** NOVAOS AIO Edition  
**Edición objetivo:** ULTIMATE  
**Base técnica:** Debian 13 Trixie, amd64, XFCE/XFWM, LightDM, Plank y Picom  
**Referencia visual:** macOS 27 Golden Gate / Liquid Glass  
**Documento maestro histórico:** no usar esta especificación como arquitectura vigente. Los criterios visuales macOS permanecen como referencia, pero la implementación actual se documenta en `ARQUITECTURA-NOVAOS-OWN-SHELL.md`.

---

## 1. Qué es NOVAOS ULTIMATE

NOVAOS es un sistema operativo independiente construido sobre Debian GNU/Linux. Su objetivo es ofrecer una experiencia de escritorio de alta calidad inspirada en macOS 27 Golden Gate, manteniendo compatibilidad con Linux, controladores de PC y herramientas abiertas.

**No es macOS, no contiene el kernel de Apple, no ejecuta automáticamente aplicaciones exclusivas de macOS y no instala componentes propietarios de Apple.** La meta es aproximar la experiencia visual y funcional con implementación propia y recursos originales de NOVA.

Apple identifica macOS 27 como *Golden Gate*. Su evolución visual incluye Liquid Glass configurable, toolbars unificadas, sidebars de borde a borde y refinamientos en ventanas y símbolos de la barra de menús. Esos son los conceptos de referencia, no código ni recursos que NOVA deba copiar.  
Referencias: [macOS 27 Golden Gate — Apple](https://www.apple.com/os/macos/) · [Información de seguridad de macOS Golden Gate 27 — Apple](https://support.apple.com/en-us/149035).

## 2. Objetivos de diseño

1. Una interfaz coherente, rápida y legible; el efecto cristal nunca debe ocultar texto, botones, reloj ni controles.
2. Un escritorio ligero que pueda funcionar en el AIO objetivo y que luego pueda ampliarse a otros equipos.
3. Aplicaciones reales y operativas; no iconos decorativos que no hagan nada.
4. Instalación Live verificable, con opción de probar el hardware antes de instalar.
5. Actualizaciones con autorización explícita; nunca flashear firmware ni reemplazar el sistema silenciosamente.
6. No anunciar como terminada una función que no haya pasado su prueba de aceptación.

## 3. Apariencia ULTIMATE: Liquid Glass NOVA

### 3.1 Barra superior

Una barra horizontal superior, translúcida y discreta, con tres zonas:

- **Izquierda:** menú NOVA, nombre/icono de la aplicación cuando AppMenu sea compatible y accesos del sistema.
- **Centro:** reloj y fecha realmente centrados, independientemente del ancho de los elementos laterales.
- **Derecha:** bandeja, Wi-Fi/red, audio, uso de RAM y batería solo cuando el equipo tenga una batería detectable.

Debe mantener contraste legible, altura reducida, iconos consistentes y fondo adaptable. Las aplicaciones incompatibles con AppMenu pueden conservar su propia barra de menús; no se debe ocultar un menú funcional para simular una barra global.

### 3.2 Dock inferior NOVA Glass

Dock horizontal inferior, centrado, con fondo translúcido, bordes redondeados, borde interior luminoso, sombra y desenfoque cuando el hardware lo soporte.

**Accesos previstos:** Finder, Browser, Terminal, Configuración, Launchpad, Componentes/Acerca de este equipo, Actualizaciones, audio y utilidades principales.

**Comportamiento:** ampliación de iconos al pasar el puntero, indicador de aplicaciones abiertas, rebote de lanzamiento, tooltips, auto-ocultación inteligente y recuperación estable al cambiar de pantalla o resolución. No debe existir un segundo dock de XFCE.

### 3.3 Ventanas y controles

- Barras de título unificadas y limpias, con controles de ventana agrupados a la izquierda.
- Esquinas visualmente suaves, sombras discretas y separación clara entre ventanas.
- Toolbars coherentes, sidebars de borde a borde cuando la aplicación lo permita, menús y popovers con materiales translúcidos.
- Botones, campos, pestañas, listas, selectores y barras de progreso con el mismo lenguaje visual.
- Estados enfocado, inactivo, seleccionado, deshabilitado y de error claramente diferenciados.
- Fondo NOVA original azul/violeta; iconos y sonidos propios.

El compositor debe intentar desenfoque GLX/dual-kawase y utilizar XRender o la composición de XFWM como respaldo. En equipos sin aceleración suficiente debe priorizar fluidez y legibilidad sobre transparencias costosas.

### 3.4 Control de transparencia

**Criterio ULTIMATE pendiente:** añadir en Configuración una opción de apariencia con niveles *Cristal*, *Equilibrado* y *Tintado*, ajustando la opacidad de barra, dock y superficies sin perder contraste. El tema actual ya proporciona superficies translúcidas, pero este control unificado no debe anunciarse como implementado hasta que tenga interfaz, persistencia y prueba.

## 4. Arranque, bienvenida e inicio de sesión

### 4.1 Arranque

- Plymouth con marca NOVA centrada, fondo NOVA y barra de progreso real.
- Los fotogramas de progreso deben representar el avance; no mostrar una animación falsa que siempre avance igual.
- Sonido de inicio original de NOVA al entrar en el escritorio, sin bloquear el inicio de sesión si el audio no está disponible.

### 4.2 Inicio de sesión

- LightDM GTK Greeter con fondo NOVA.
- Reloj centrado en la parte superior de la pantalla de bienvenida.
- Selector de cuentas visible y centrado en la zona inferior, con avatar, nombre y selección de sesión.
- Opciones de accesibilidad, apagado y reinicio disponibles.
- El autologin de la sesión Live no debe quedar activado en una instalación normal.

El sonido actualmente se reproduce al iniciar la sesión de escritorio; no se debe presentar como sonido previo al formulario de acceso.

## 5. Aplicaciones esenciales

| Aplicación | Función requerida | Estado en el árbol actual |
|---|---|---|
| Finder NOVA | Navegación de archivos, carpetas, papelera, dispositivos y favoritos | Implementado con Nemo y perfil NOVA |
| Browser | Navegación web y descargas | Firefox ESR incluido |
| Terminal | Shell y administración del sistema | XFCE Terminal incluido |
| Configuración | Pantallas, teclado, ratón, red, sonido, apariencia y energía | XFCE Settings Manager enlazado desde NOVA |
| Launchpad | Cuadrícula de aplicaciones, búsqueda, categorías y lanzamiento | Aplicación GTK de NOVA |
| Componentes | Inventario real del hardware y comparación de formato Mac | NOVA About / Componentes |
| Actualizaciones | Paquetes, kernel, drivers, firmware y revisión NOVAOS | NOVA Update |
| Audio | Volumen y selección de dispositivos | PipeWire, WirePlumber y Pavucontrol |
| Editor/Utilidades | Herramientas ligeras del escritorio | Mousepad y utilidades XFCE |

Los accesos del dock deben apuntar a archivos .desktop existentes. La prueba de aceptación consiste en abrir cada aplicación desde el dock, el Launchpad y el menú, sin errores ni procesos duplicados.

## 6. Centro de componentes y equivalencia de formato Mac

Debe mostrar datos detectados del equipo, no valores inventados:

- Marca/modelo y nombre del equipo.
- Placa base, BIOS/UEFI, versión y fecha de firmware.
- Arquitectura, CPU, núcleos/hilos disponibles.
- RAM total y disponible.
- GPU/controlador, almacenamiento y unidades.
- Interfaces de red y estado de conexión.
- Batería/capacidad cuando exista; en un AIO de escritorio puede indicar que no hay batería.

La pestaña de comparación traduce **el formato físico**, no la potencia del procesador:

- AIO/All-in-One → familia de formato iMac.
- Portátil → familia de formato MacBook.
- Mini/compacto → familia de formato Mac mini.
- Workstation → familia de formato Mac Studio.

No debe afirmar que AMD, Intel o NVIDIA equivalen directamente a Apple Silicon ni inventar rendimiento, FPS, autonomía o benchmarks. Cuando no haya datos DMI suficientes, debe decir “No identificado”.

## 7. NOVA Update: actualización y mantenimiento

La aplicación debe separar las fuentes y las acciones:

1. **Debian:** actualizar índices APT y simular cambios antes de instalarlos.
2. **Kernel y drivers:** identificar paquetes de kernel, firmware, Mesa, DRM, DKMS y controladores de vídeo/red.
3. **Firmware del dispositivo:** consultar fwupd; instalar solo si hay un dispositivo soportado, con confirmación y advertencia de alimentación/reinicio.
4. **NOVAOS:** consultar la rama/revisión configurada de GitHub y descargar el código de NOVA solo desde el repositorio esperado.
5. **Registro:** mostrar última comprobación, progreso, resultado y errores con mensajes comprensibles.

Las comprobaciones automáticas diarias no equivalen a instalar automáticamente. La instalación de paquetes, firmware y cambios de NOVAOS requiere autorización del usuario y confirmación.

El repositorio de NOVA es privado: para consultar/descargar el código se requiere un Fine-grained Personal Access Token limitado al repositorio, con Metadata y Contents de solo lectura. El token se configura en el propio actualizador, se guarda localmente con permisos estrictos (0600) y nunca se incrusta en Git, en el artefacto ni en la ISO.

## 8. Compatibilidad de hardware y edición AIO

La imagen actual se construye para Debian 13 amd64 e incluye soporte gráfico AMDGPU/Mesa y firmware común de red AMD/Realtek/Intel/Atheros/Broadcom. También incluye herramientas para NTFS, FAT y Btrfs.

La edición AIO debe probarse en el equipo físico objetivo antes de declararse certificada. El inventario DMI, la salida de `lspci -nn`, `lsusb`, `lscpu`, `lsblk` y los registros de arranque deben confirmar modelo, placa, GPU, Wi-Fi, audio, cámara, USB, almacenamiento y resolución. No se deben inferir especificaciones del AIO por el nombre comercial.

**Pruebas físicas obligatorias:** pantalla y brillo, aceleración gráfica, Wi-Fi/Ethernet, Bluetooth cuando exista, audio/auriculares/micrófono, cámara, suspensión/reanudación, USB, lector de tarjetas cuando exista, teclas especiales y apagado/reinicio.

## 9. Rendimiento y optimización

- Mantener XFCE/XFWM por su menor carga relativa frente a escritorios más pesados.
- ZRAM con zstd y configuración inicial del 50% cuando el servicio esté disponible.
- No cargar dos compositores ni dos docks.
- Activar animaciones y blur solo si el controlador y el equipo los soportan de manera estable.
- Evitar servicios residentes que no aporten una función necesaria.
- No imponer valores fijos de uso de RAM o velocidad: deben medirse en el hardware real.
- No desactivar seguridad, actualizaciones, swap/ZRAM o controladores para mejorar una cifra artificial.

## 10. Seguridad

- Elevación administrativa con pkexec/sudo y confirmación antes de instalar.
- Credenciales privadas fuera del repositorio, ISO, logs y capturas de diagnóstico.
- Ninguna modificación destructiva de particiones sin acción explícita en Calamares y copia de seguridad previa.
- El actualizador no debe ejecutar scripts descargados de una fuente distinta de la rama/repo configurados ni sobrescribir archivos del usuario sin un flujo controlado.
- **Centro antimalware: requisito pendiente de una fase específica.** Debe integrar motor y firmas mantenibles (por ejemplo, escaneo bajo demanda con ClamAV), cuarentena con confirmación y registro de detecciones. No se debe afirmar que NOVA tiene protección antivirus en tiempo real ni que es infalible hasta implementar y probar esas funciones.
- Firewall y auditoría de seguridad deben tener una configuración visible y verificable; no presentarlos como activos si no están instalados/configurados.

## 11. Instalador e imagen Live

- ISO Live híbrida para arranque BIOS heredado y UEFI en amd64.
- Calamares como instalador gráfico.
- Permitir probar NOVA en modo Live antes de instalar.
- Comprobar disco, red, teclado, resolución y componentes antes de iniciar instalación.
- Presentar claramente destino, particionado y consecuencias; no formatear ni alterar otro disco de forma silenciosa.
- Instalar el perfil NOVA en el usuario creado y eliminar políticas temporales exclusivas de Live.
- Entregar ISO y checksum SHA-256 solo si la compilación termina bien y el archivo existe.

## 12. Validación automática y control de versiones

La canalización debe comprobar estructura de archivos, sintaxis Bash, compilación Python, generación de recursos Plymouth, sonido, SVG, dependencias y diccionario CrackLib de Calamares. Después debe construir en Debian 13 Trixie y publicar ISO/checksum como artefactos.

**Reglas de higiene de Actions:**
- Una compilación que ya comenzó no se cancela por cada actualización del PR; las ejecuciones posteriores esperan su turno.
- No eliminar ejecuciones exitosas ni activas/en cola.
- Depurar solo ejecuciones NOVA ya finalizadas con error, timeout o cancelación.
- La depuración elimina también los artefactos/logs asociados a esas ejecuciones defectuosas; los artefactos de ejecuciones exitosas permanecen.
- El commit que se instala debe ser exactamente el SHA que generó la ISO.

## 13. Matriz de aceptación para publicar ULTIMATE

La versión solo puede declararse lista cuando todas estas pruebas hayan pasado:

- [ ] CI de estructura, sintaxis, dependencias y recursos.
- [ ] ISO Debian 13 construida y checksum SHA-256 generado.
- [ ] Arranque Live validado en UEFI y BIOS cuando el equipo lo admita.
- [ ] Pantalla, GPU, red, audio y periféricos del AIO probados físicamente.
- [ ] Login con reloj centrado, selector de cuenta y sin autologin instalado.
- [ ] Barra superior con reloj verdaderamente centrado y estado de red/audio correcto.
- [ ] Dock único, centrado, cristal, responsive y con lanzadores funcionales.
- [ ] Finder, Browser, Terminal, Configuración, Launchpad y Componentes funcionales.
- [ ] Apariencia coherente de ventanas, controles, menús, popovers y diálogos.
- [ ] Blur GLX estable y respaldo sin fallos en hardware incompatible.
- [ ] NOVA Update: búsqueda APT, drivers, fwupd y NOVAOS con autorización.
- [ ] Calamares probado en máquina virtual y luego en el AIO con respaldo de datos.
- [ ] Pruebas de suspensión, reanudación, energía y estabilidad.
- [ ] Seguridad documentada; antimalware y firewall solo se anuncian cuando hayan pasado sus pruebas.

## 14. Estado conocido al consolidar esta especificación

Ya existen en el árbol: Debian 13 Live builder, XFCE, Plank NOVA Glass, compositor GLX/XRender, GTK CSS, perfil de escritorio v8, menú superior con reloj centrado, Finder basado en Nemo, Launchpad, NOVA About/Componentes, LightDM, Plymouth, tono de inicio, ZRAM y NOVA Update con consulta de APT/fwupd/GitHub.

La validación automatizada del commit `1ef8b015` pasó, pero la prueba de arranque en el AIO físico no está certificada por CI. La ISO exitosa más nueva consultada antes de esta revisión es un candidato de una revisión anterior; la revisión final debe producir su propio artefacto y checksum antes de ser la recomendada para instalar.

**Regla final:** NOVAOS ULTIMATE se publica cuando la matriz de aceptación esté completa, no solo porque el código compile o el escritorio se vea bien.
