# NOVA Effects — perfiles visuales y presupuesto de recursos

## Objetivo

Objetivo de ingeniería: llevar la memoria en reposo hacia **550 MiB o menos** y mantener la ISO alrededor de **2 GB o menos**. Son metas pendientes de medición física repetible; no se anuncian como resultados hasta medir el equipo real. El consumo depende de GPU, kernel, firmware, resolución y sesión Live. Comparar `MemAvailable` y procesos RSS en condiciones idénticas, no solo `MemFree`.

Mantener la sesión actual Debian 13 + XFCE/X11 + Plank, pero adaptar la composición al hardware. La prioridad es que las máquinas modernas puedan mostrar superficies NOVA Glass con desenfoque moderado, mientras que equipos con GPU antigua, renderizado por software o poca memoria conserven una sesión fluida y legible.

Esta fase no reemplaza XFCE, no cambia Xorg, no elimina el firmware, no desinstala controladores y no altera los servicios de batería, audio, red, Bluetooth ni el instalador.

## Perfiles

| Perfil | Compositor | Efectos | Uso |
|---|---|---|---|
| Automático | Selección por hardware | Cristal / Equilibrado / Legacy | Predeterminado |
| Cristal | Picom GLX | Dual-Kawase de intensidad 2 en superficies translúcidas | GPU con GLX acelerado y suficiente memoria |
| Equilibrado | Picom GLX | Transparencia sin desenfoque | Equipos medianos y modernos |
| Compatibilidad | Picom XRender; XFWM como último respaldo | Sin desenfoque | GPU antigua, GLX no disponible o equipos modestos |
| Magic Lamp | Compiz opcional | Animación de lámpara mágica | Solo cuando Compiz y su configuración existen |

### Selección automática inicial

- 4 GiB o más y GLX acelerado con renderizado directo no software: Cristal ligero (dual-kawase 2).
- Entre 3 y 4 GiB y GLX acelerado: Equilibrado, sin desenfoque.
- Menos de 3 GiB, GLX ausente o renderizado por software: Compatibilidad.

Estos valores son heurísticas conservadoras para seleccionar efectos, no requisitos mínimos de instalación ni promesas de consumo. El perfil Cristal reduce la intensidad del blur para que también sea viable en equipos de 4–8 GiB. El usuario puede elegir otro perfil desde **NOVA Effects**; si el hardware no soporta GLX, Picom no arranca y el script baja a un perfil menos exigente.

## Cristal sin franja borrosa

El archivo `picom-glass.conf` utiliza el backend GLX y el método dual-kawase de Picom, con intensidad baja. El desenfoque se activa para fondos de ventanas ARGB/translúcidas. No se configura una región rectangular permanente en el borde de la pantalla. El dock mantiene sus propios píxeles RGBA y su tema NOVA Glass.

El efecto depende de la GPU, el controlador y el backend. Si Picom devuelve error, NOVA intenta el perfil Equilibrado, después XRender y finalmente la composición nativa de XFWM. La legibilidad y el acceso al escritorio tienen prioridad sobre el desenfoque.

## Interfaz

La aplicación **NOVA Effects** está disponible en el menú de configuración y en el Dock. Guarda la elección del usuario en:

`~/.config/nova-aio/effects-profile`

Valores válidos: `auto`, `glass`, `balanced`, `legacy`, `magic-lamp`.

El perfil `magic-lamp` solo se ofrece en la interfaz si Compiz, gtk-window-decorator y la configuración Magic Lamp están disponibles. No se usa como compositor predeterminado porque sustituye XFWM y puede consumir más recursos.

## Compresión y compatibilidad

El constructor mantiene:
- Debian 13 Trixie y arquitectura amd64.
- Arranque híbrido BIOS + UEFI.
- Kernel amd64 de Trixie Backports.
- Microcódigos Intel/AMD, firmware y paquetes de red/audio/gráficos.
- Mesa, Vulkan, Xorg y herramientas de diagnóstico.
- `--apt-recommends false` para evitar dependencias recomendadas innecesarias.
- Compiz se mueve fuera de la instalación base; Magic Lamp se instala optativamente con `bash scripts/install-nova-magic-lamp.sh`.
- El perfil Equilibrado usa damage tracking de Picom para evitar repintados completos cuando sea posible.
- SquashFS con compresión XZ para reducir el tamaño de la ISO.

No se quitan controladores ni firmware para mejorar una cifra de RAM. La compresión XZ afecta principalmente al tamaño de la imagen y al almacenamiento; no significa que todo el contenido se mantenga comprimido en RAM durante la sesión.

## Cómo medir de forma comparable

Usa `bash scripts/nova-idle-snapshot.sh` para obtener una captura sin modificar servicios: memoria, principales procesos, compositor/dock y tamaño instalado de paquetes.

No comparar una cifra de Cutefish con otra de NOVA tomada en distinto equipo. Para una comparación válida:

1. Usar el mismo equipo, BIOS, resolución, escala, conexión, brillo y estado de batería.
2. Arrancar desde frío, iniciar sesión y esperar cinco minutos sin abrir aplicaciones.
3. Registrar `free -h`, `systemd-analyze`, `glxinfo -B` y `ps -eo pid,comm,rss --sort=-rss | head -20`.
4. Repetir tres veces cada perfil, alternando el orden.
5. Registrar RAM disponible además de usada: Linux utiliza memoria libre como caché recuperable.
6. Repetir una prueba de desplazamiento de ventanas, vídeo 1080p, transparencia del Dock y suspensión/reanudación.

No anunciar un valor de RAM fijo hasta obtener mediciones repetibles en hardware físico. Los efectos Glass deben medirse por separado del perfil Equilibrado para conocer su coste real de GPU y energía.

## Estado de validación

Esta rama incorpora la lógica, la configuración de Picom y la interfaz. La compilación CI debe validar sintaxis Bash/Python y archivos .desktop. Antes de publicar una ISO estable, también hay que probar físicamente los cuatro perfiles en:
- Intel integrado moderno (por ejemplo, VivoBook X1502VA).
- AMD Vega del HP All-in-One.
- GPU NVIDIA con Nouveau cuando corresponda.
- AMD FX u otro PC antiguo con GPU compatible.
- Equipo limitado de 4 GiB o menos.

La prueba física de cada GPU sigue siendo necesaria; que el modo XRender o XFWM exista no demuestra que cada controlador proporcione aceleración.
