# Arquitectura de NOVAOS — Debian 13 + Cutefish personalizado como NOVA Desktop

**Producto:** NOVAOS, distribución GNU/Linux propia basada en Debian 13 Trixie amd64.  
**Experiencia:** NOVA Desktop, una réplica visual/funcional de macOS construida como fork del shell Cutefish.  
**Base gráfica:** código fuente Cutefish fijado y recompilado con parches propios de NOVA; Debian aporta el sistema base.  
**Estado:** fork en desarrollo. La ejecución #290 compiló la ISO, pero falló la inspección estática de Live; esa imagen no está aprobada. El CI no exige inicio gráfico en VM: la prueba de arranque, login y escritorio se realiza manualmente en el HP de destino.

## 1. Definición del producto

No estamos fabricando macOS ni utilizando componentes propietarios de Apple. Tampoco estamos instalando un XFCE con tema. NOVAOS utiliza Debian para el kernel, el sistema base y los controladores; integra el código abierto de Cutefish para obtener el compositor Wayland, el menú global, el dock, el launcher, el control center y el login; y añade personalización NOVA a código, configuración, iconos, fondos, aplicaciones y herramientas de sistema.

La meta es una experiencia visual y funcional muy cercana a macOS + Cutefish, manteniendo marca y recursos NOVA. Safari de Apple no está disponible para Linux; NOVA Browser es Chromium con integración Wayland y marca NOVA.

## 2. Componentes visuales y funcionales requeridos

### Menu bar
- Superficie full-width de cristal, con blur del compositor.
- Alto 42 px y tipografía de 13 pt.
- Botón/logo NOVA en el extremo izquierdo; despliega menú Acerca de NOVAOS, Ajustes, Suspender, Reiniciar, Apagar, Bloquear y Cerrar sesión.
- Menús globales de la aplicación activa.
- Reloj, red, Bluetooth, audio, batería y estado del sistema a la derecha.

### Dock
- Dock centrado, flotante y translúcido, con blur real.
- Base 60 px, magnificación hasta 104 px, Intelligent Hide y márgenes 12 px.
- Glass tint 0.72, minimizados disponibles y separación visual limpia.
- No instalar Plank ni Picom.

### Login / Lock
- Cutefish DM aporta autenticación/gestión VT, pero la sesión visible es `NOVA Desktop` (`nova.desktop` y `nova-session`).
- El AuthScreen C++ está modificado para NOVA: wordmark, reloj centrado de 96 pt, fecha, avatar y prompt `Contraseña`; usa el wallpaper de la cuenta.
- No activar autologin en el Live: el usuario debe ver y probar la pantalla de acceso.
- En Live: usuario `nova`, contraseña `live`. En el sistema instalado, utilizar la contraseña establecida durante la instalación.

### Apps
- NOVA Finder, Browser, Settings y Terminal tienen accesos e iconos propios; sus implementaciones todavía parten de Cutefish/Chromium y se irán bifurcando por componentes.
- NOVA Launcher: usa actualmente la base Cutefish Launchpad; su rediseño completo está pendiente, no se debe anunciar como terminado.
- Browser: Chromium en Wayland; no es Safari.
- NOVA Update, NOVA Hardware Report y Cutefish Installer.
- Sonido de inicio y Plymouth originales de NOVA.

## 3. Personalización upstream reproducible

La build fija el commit del repositorio público `cutefishos/cutefish-compositor`:
`1c0a07717e147d625dcd5cc7014a6af329006dcd`.

NOVAOS no pretende distribuir Cutefish con otro nombre. Los binarios internos conservan nombres/API upstream donde otros servicios dependen de ellos, pero la sesión, AuthScreen, barra, dock, menú e identidad visual se modifican antes de compilar.

Durante la fase chroot:
1. instala las dependencias de compilación necesarias;
2. descarga la revisión fijada por HTTPS;
3. verifica que los puntos de parche esperados existan exactamente una vez;
4. aumenta altura y tipografía de la barra;
5. aplica blur a la superficie completa de la barra superior;
6. modifica el dock a flotante, con auto-hide inteligente, glass tint 0.72 y magnificación 104;
7. modifica AuthScreen en C++: wordmark NOVA, reloj 96 pt y prompt en español;
8. sustituye el icono de cuenta de la barra por el icono NOVA y localiza el menú;
9. crea la sesión visible `NOVA Desktop` con `nova-session` y entorno `NOVA:Cutefish`;
10. compila e instala el compositor personalizado;
11. conserva el binario upstream desviado para recuperación y registra commit/licencias/parches;
12. purga las herramientas de compilación para no cargarlas en el sistema final.

La revisión upstream y las licencias se documentan en `/usr/share/doc/novaos`. Los avisos de terceros siguen en `/usr/share/doc/cutefish-compositor/copyright`.

## 4. Sistema base y rendimiento

- Debian 13 Trixie amd64 y kernel Debian.
- Firmware AMD/Intel/NVIDIA/Nouveau y otras familias; microcódigo Intel/AMD.
- Mesa/Vulkan/VA-API, NetworkManager, Bluetooth, PipeWire/ALSA, ZRAM zstd y sincronización horaria.
- Objetivo prioritario: HP All-in-One Ryzen 5 3500U/Radeon Vega con 4–8 GB RAM y disco HDD.
- No declarar cifras fijas de memoria, temperatura o FPS sin medir el equipo real.

## 5. Identidad visual y fondos

Se incluyen cuatro paisajes originales NOVA (río, costa, lago y dunas), se rasterizan para el selector nativo de Cutefish y se elige el río como fondo inicial. Estos recursos se crearon para NOVA; no son copias de fondos propietarios de Apple.

El escritorio, el login y el lock screen comparten la preferencia de wallpaper por cuenta.

## 6. Entrega y criterios de aceptación

La ISO debe:
- ser híbrida BIOS/UEFI;
- caber en 3.500.000.000 bytes para la USB Kingston de 4 GB;
- pasar checksum, SquashFS, política de paquetes y verificaciones de archivos;
- contener `NOVA Desktop` (`nova.desktop`), `nova-session`, Cutefish DM como backend de autenticación, compositor parcheado, dock, menú, launcher, AuthScreen, apps y fondos NOVA;
- excluir XFCE, Plank, Picom, LightDM, Calamares, labwc y greetd;
- mostrar un login con clave, sin autologin.

No marcar la réplica NOVAOS 1.0.0 como terminada hasta que:
1. la build CI compile la ISO y apruebe la inspección estática BIOS/UEFI, SquashFS, paquetes, sesión NOVA, permisos y checksum;
2. el HP Ryzen/Vega arranque desde la ISO Live y permita iniciar sesión;
3. se comprueben en el equipo real el escritorio, dock, barra, launcher, AuthScreen, Finder y Browser;
4. el HP pase las pruebas de aceleración, Wi-Fi, audio, cámara, Bluetooth, USB, suspensión, RAM y temperatura.

Una imagen renderizada, un mockup o una lista de paquetes no equivalen a un escritorio arrancado.
