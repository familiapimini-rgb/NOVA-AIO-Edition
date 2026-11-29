# Arquitectura de NOVAOS — Debian 13 + Cutefish personalizado como NOVA Desktop

**Producto:** NOVAOS, distribución GNU/Linux propia basada en Debian 13 Trixie amd64.  
**Experiencia:** escritorio NOVA inspirado en macOS y Cutefish.  
**Base gráfica:** código abierto del compositor y shell Cutefish, parcheado y configurado por NOVA.  
**Estado:** rama de integración y primer candidato de prueba; todavía requiere pruebas CI, VM y hardware real.

## 1. Definición del producto

No estamos fabricando macOS ni utilizando componentes propietarios de Apple. Tampoco estamos instalando un XFCE con tema. NOVAOS utiliza Debian para el kernel, el sistema base y los controladores; integra el código abierto de Cutefish para obtener el compositor Wayland, el menú global, el dock, el launcher, el control center y el login; y añade personalización NOVA a código, configuración, iconos, fondos, aplicaciones y herramientas de sistema.

La meta es una experiencia visual y funcional muy cercana a macOS + Cutefish, manteniendo marca y recursos NOVA. Safari de Apple no está disponible para Linux; NOVA Browser es Chromium con integración Wayland y marca NOVA.

## 2. Componentes visuales y funcionales requeridos

### Menu bar
- Superficie full-width de cristal, con blur del compositor.
- Alto 40 px y tipografía de 12 pt.
- Botón/logo NOVA en el extremo izquierdo; despliega menú Acerca de NOVAOS, Ajustes, Suspender, Reiniciar, Apagar, Bloquear y Cerrar sesión.
- Menús globales de la aplicación activa.
- Reloj, red, Bluetooth, audio, batería y estado del sistema a la derecha.

### Dock
- Dock centrado, flotante y translúcido, con blur real.
- Base 56 px, magnificación hasta 96 px, Intelligent Hide y márgenes 12 px.
- Glass tint 0.34, minimizados disponibles y separación visual limpia.
- No instalar Plank ni Picom.

### Login / Lock
- Cutefish DM y la pantalla de autenticación del compositor, con sesión Wayland nativa.
- La pantalla de autenticación de Cutefish incluye fecha, reloj centrado de 84 pt, avatar y contraseña; el fondo proviene del wallpaper del usuario.
- No activar autologin en el Live: el usuario debe ver y probar la pantalla de acceso.
- En Live: usuario `nova`, contraseña `live`. En el sistema instalado, utilizar la contraseña establecida durante la instalación.

### Apps
- Finder: Cutefish File Manager, presentado como NOVA Finder.
- Browser: Chromium en Wayland, presentado como NOVA Browser; no es Safari.
- Settings: Cutefish Settings bajo la marca NOVA.
- Terminal: Cutefish Terminal bajo la marca NOVA.
- NOVA Update, NOVA Hardware Report y Cutefish Installer.
- Sonido de inicio y Plymouth originales de NOVA.

## 3. Personalización upstream reproducible

La build fija el commit del repositorio público `cutefishos/cutefish-compositor`:
`1c0a07717e147d625dcd5cc7014a6af329006dcd`.

Durante la fase chroot:
1. instala las dependencias de compilación necesarias;
2. descarga la revisión fijada por HTTPS;
3. verifica que los puntos de parche esperados existan exactamente una vez;
4. aumenta altura y tipografía de la barra;
5. aplica blur a la superficie completa de la barra superior;
6. deja el dock flotante, con auto-hide inteligente, glass tint 0.34 y magnificación 96;
7. sustituye el icono de cuenta de la barra por el icono NOVA y localiza el menú del sistema;
8. compila e instala el compositor personalizado;
9. conserva el binario upstream desviado para recuperación y registra commit/licencias;
10. purga las herramientas de compilación para no cargarlas en el sistema final.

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
- contener Cutefish DM, Cutefish Wayland session, compositor parcheado, dock, menú, launcher, login, apps NOVA y fondos;
- excluir XFCE, Plank, Picom, LightDM, Calamares, labwc y greetd;
- mostrar un login con clave, sin autologin.

No marcar como terminado hasta que:
1. la build CI compile y verifique el compositor personalizado;
2. la sesión gráfica entre sin login loop en VM;
3. exista captura real de login y escritorio;
4. el HP Ryzen/Vega arranque y pase las pruebas de pantalla, aceleración, Wi-Fi, audio, cámara, Bluetooth, USB, suspensión, RAM y temperatura.

Una imagen renderizada, un mockup o una lista de paquetes no equivalen a un escritorio arrancado.
