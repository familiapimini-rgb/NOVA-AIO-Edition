# Descargar, grabar y probar NOVAOS CachyOS Secure Boot

## 1. Descargar la versión

Abre el [release NOVAOS CachyOS Secure Boot build 32](https://github.com/familiapimini-rgb/NOVA-AIO-Edition/releases/tag/novaos-cachyos-sb-mok-48643627366-1) y descarga todos estos archivos:

- NOVAOS-CachyOS.iso.part-00
- NOVAOS-CachyOS.iso.part-01
- NOVAOS-CachyOS.iso.sha256
- NOVAOS-CachyOS-MOK.cer (certificado público de la edición Live)

Guárdalos en una misma carpeta. No necesitas descargar ni instalar herramientas del constructor.

## 2. Reconstruir la ISO

En Windows, abre CMD en esa carpeta y ejecuta:

    copy /b NOVAOS-CachyOS.iso.part-00+NOVAOS-CachyOS.iso.part-01 NOVAOS-CachyOS.iso
    certutil -hashfile NOVAOS-CachyOS.iso SHA256

El resultado SHA-256 debe ser exactamente:

    059e092b322e73e734f77835e1bdf6a286b7223e00e1becc5cf129f08c3af717

Compáralo también con el contenido de NOVAOS-CachyOS.iso.sha256. Si no coincide, no grabes la memoria: vuelve a descargar las partes.

En Linux:

    cat NOVAOS-CachyOS.iso.part-* > NOVAOS-CachyOS.iso
    sha256sum -c NOVAOS-CachyOS.iso.sha256

La imagen ocupa 1.932.525.568 bytes; cabe en la memoria Kingston de 4 GB del proyecto.

## 3. Grabar la memoria USB

1. Conecta la Kingston y verifica por nombre y capacidad que seleccionas la unidad USB correcta. El proceso borra su contenido.
2. Abre Rufus, selecciona NOVAOS-CachyOS.iso y pulsa Empezar.
3. Cuando Rufus pregunte el modo de escritura, selecciona DD Image mode.
4. Espera a que termine y expulsa la USB de forma segura.

Descarga Rufus desde https://rufus.ie/. No selecciones el SSD interno.

## 4. Primer arranque UEFI y enrolamiento de la MOK del Live

Mantén Secure Boot activado. En el menú de arranque del ASUS selecciona la entrada UEFI correspondiente a Kingston (no Legacy/CSM).

En el primer arranque, shim puede mostrar una pantalla de seguridad/MokManager porque todavía no conoce la clave pública que firmó el GRUB de NOVA. Es el proceso esperado de enrolamiento de la clave propia:

1. En MokManager elige Enroll key from disk.
2. Selecciona el volumen EFI de la memoria (normalmente identificado como ARCHISO_EFI).
3. Selecciona MOK.cer en la raíz del volumen.
4. Confirma el enrolamiento y reinicia.
5. Vuelve a seleccionar la Kingston en modo UEFI. Secure Boot debe seguir activado.

Shim está diseñado para iniciar MokManager cuando no reconoce la firma MOK del siguiente cargador; la clave se almacena en la lista MOK del equipo. Consulta también la [documentación de Secure Boot de ArchWiki](https://wiki.archlinux.org/title/Unified_Extensible_Firmware_Interface/Secure_Boot#shim).

Si no aparece MokManager, el certificado no se muestra o aparece un error distinto, detente y guarda una foto del mensaje. No desactives Secure Boot como solución improvisada.

## 5. Probar el modo Live antes de instalar

Comprueba primero que el escritorio abre y que funcionan, en la medida posible, pantalla, teclado, touchpad, brillo, audio, Ethernet y Wi‑Fi. Para el MT7902 abre NOVA Wi‑Fi Diagnostic y guarda el informe si no detecta redes o no conecta.

La inclusión estática del driver y del firmware pasó el build, pero el escaneo, autenticación WPA y DHCP no han sido probados físicamente en este ASUS. No instales todavía si algún componente esencial no funciona.

## 6. Instalar conservando Windows

**La unidad interna del VivoBook usa GPT y contiene Windows. No la conviertas a MBR. No elijas “borrar disco”.**

En Calamares:

1. Selecciona particionado manual.
2. Identifica por capacidad y modelo el SSD interno correcto.
3. Conserva las particiones de Windows.
4. Reutiliza la partición EFI System Partition existente como partición EFI del sistema instalado, sin formatearla.
5. Crea la partición Linux de NOVAOS únicamente en espacio libre o espacio que hayas preparado previamente.
6. Antes de confirmar, revisa el resumen de particiones y operaciones. Cancela si aparece una acción que borre o formatee Windows o la ESP.

El instalador NOVA conserva Windows Boot Manager y no sobrescribe el archivo EFI fallback. NOVAOS tendrá una entrada de arranque propia. El GRUB de NOVA no encadena directamente el cargador de Windows; para volver a Windows elige Windows Boot Manager desde el menú de arranque UEFI.

## 7. Segundo enrolamiento: MOK del sistema instalado

Cuando Calamares termina con Secure Boot activo, NOVAOS crea una segunda clave MOK local para el kernel y GRUB del SSD, y deja una solicitud pendiente. En el primer arranque desde el SSD, MokManager presentará el segundo enrolamiento:

1. Selecciona Enroll MOK y luego Continue.
2. Confirma con Yes.
3. Introduce la contraseña temporal que muestra el instalador: NOVA-MOK-2026.
4. Reinicia.

Esta contraseña solo confirma el enrolamiento de la MOK local; no es la contraseña de Windows, de usuario ni de BIOS. La clave privada de instalación queda guardada localmente en el SSD y no se publica.

## 8. Límites conocidos

- La ISO y sus firmas tienen verificación automatizada; el arranque real en el X1502VA todavía no está certificado.
- BIOS/Legacy conserva una ruta Syslinux, pero Secure Boot solo existe en UEFI.
- El comportamiento del ventilador y los límites RAPL dependen de las interfaces que exponga el firmware.
- NOVA incluye asistente Fortnite/EAC, pero no declara que Epic haya certificado este equipo ni que el juego haya sido probado.
- Haz una copia de seguridad antes de tocar particiones.

Release: https://github.com/familiapimini-rgb/NOVA-AIO-Edition/releases/tag/novaos-cachyos-sb-mok-48643627366-1
