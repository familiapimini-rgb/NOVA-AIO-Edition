# Instalar NOVAOS en la HP All-in-One desde una USB

## Antes de comenzar

Necesitas la ISO resultante de una ejecución **exitosa** de GitHub Actions, el archivo SHA-256 y el Kingston USB de 4 GB. Conecta el HP a la corriente y, de ser posible, usa Ethernet durante la instalación.

**Haz copia de seguridad de tus archivos antes de instalar.** El particionado puede borrar el disco interno. No selecciones borrar disco hasta haber comprobado el destino y confirmado que no necesitas conservar Windows ni sus datos.

## 1. Descargar y verificar la ISO

Abre el repositorio y entra en Actions. Descarga el artefacto `NOVA-AIO-ISO` únicamente de la ejecución cuyo resultado sea Success. Dentro debe estar la ISO y su archivo `.sha256`.

En Windows, extrae el ZIP y abre PowerShell en esa carpeta:

    Get-FileHash .\NOVA-AIO-Edition.iso -Algorithm SHA256
    Get-Content .\NOVA-AIO-Edition.iso.sha256

Los hashes deben ser idénticos. Comprueba también que la ISO mida menos de **3.500.000.000 bytes**. No uses compilaciones fallidas, canceladas o antiguas.

## 2. Crear la USB con Rufus

1. Descarga Rufus desde https://rufus.ie/.
2. Conecta el Kingston. Se borrará por completo.
3. En Rufus, selecciona el Kingston correcto por nombre y capacidad.
4. Selecciona `NOVA-AIO-Edition.iso`.
5. Pulsa Empezar. Si pregunta entre modo ISO y modo DD, selecciona **DD** para escribir la imagen híbrida sin alterarla.
6. Espera a que finalice y expulsa la memoria de forma segura.

**No selecciones el disco duro/SSD interno del HP ni otra memoria.** Verifica dos veces la capacidad de la unidad de destino.

## 3. Arrancar la HP desde la USB

1. Apaga el equipo por completo y deja la USB conectada.
2. Enciende y pulsa repetidamente **Esc** apenas arranque.
3. En el Startup Menu de HP, pulsa **F9** (Boot Device Options).
4. Selecciona el Kingston, preferentemente la entrada que empieza por `UEFI:`.
5. Selecciona **NOVAOS Live**. No instales todavía.

En muchos HP All-in-One Esc abre Startup Menu y F9 permite elegir el dispositivo de arranque; la tecla exacta puede variar según el modelo. <https://h30434.www3.hp.com/t5/Desktop-Boot-and-Lockup/How-to-access-Boot-Menu-on-HP-Envy-all-in-one/td-p/9643847>

Si no aparece la USB, prueba otro puerto y vuelve a grabarla con Rufus en modo DD. No cambies SATA/RAID ni desactives Secure Boot sin anotar la configuración original.

## 4. Probar el modo Live

Espera al splash NOVA y luego al escritorio. En esta fase no debes modificar el disco interno.

Comprueba pantalla y resolución, teclado, mouse, Wi-Fi/Ethernet, altavoces, micrófono, cámara, dock, barra superior y administrador de componentes. Si algo esencial no funciona, no instales todavía.

## 5. Instalar en el disco interno

En el escritorio Live abre el icono **Instalar NOVA AIO**. También puedes buscar Calamares/Instalar desde el menú NOVA.

1. Escoge idioma y distribución del teclado.
2. Zona horaria: **America/Bogota**.
3. En particionado, identifica el disco interno por capacidad y modelo.
4. La opción de borrar disco elimina el sistema y los datos existentes. Úsala solo con copia de seguridad hecha y si deseas reemplazar todo.
5. Para conservar Windows o archivos, no selecciones borrado automático. El particionado manual exige identificar la partición EFI, sistema y datos; si no estás seguro, cancela antes de escribir cambios.
6. Crea el usuario y contraseña y guárdalos.
7. Revisa el resumen: disco, particiones y acciones. Confirma solo si todo corresponde a lo que deseas.
8. Espera a que Calamares termine sin apagar el equipo.
9. Reinicia y retira la USB cuando se indique.

## 6. Primer inicio y actualizaciones

Inicia sesión con el usuario y contraseña que creaste. NOVA aplica el perfil del escritorio y el temporizador hace comprobaciones diarias.

Abre **NOVA Update** desde el dock o menú. Busca paquetes Debian, kernel, firmware/controladores y actualizaciones UEFI compatibles mediante fwupd. Las búsquedas son automáticas; instalar actualizaciones requiere confirmación. Las actualizaciones de firmware solo deben ejecutarse con corriente estable y sin apagar el equipo.

La consulta de la rama privada de NOVAOS necesita un token Fine-grained de GitHub con permiso mínimo **Contents: Read**. Se guarda solo en el HP, no en el repositorio:

    sudo install -o root -g root -m 0600 /dev/null /etc/novaos-updater-token
    sudo nano /etc/novaos-updater-token

Pega el token, guarda y cierra. Sin token, NOVA Update sigue comprobando Debian, kernel, drivers y firmware; no podrá consultar ni actualizar la rama privada de NOVAOS.

## 7. Si algo falla

Puedes arrancar otra vez desde la USB y usar el modo Live para recuperar archivos. No formatees ni reinstales repetidamente antes de recuperar datos. La ISO Live permite diagnosticar hardware y respaldar información.

Proyecto: https://github.com/familiapimini-rgb/NOVA-AIO-Edition  
Acciones y artefactos: https://github.com/familiapimini-rgb/NOVA-AIO-Edition/actions  
Rufus: https://rufus.ie/
