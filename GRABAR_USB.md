# Probar e instalar NOVAOS Cutefish en la HP All-in-One

## Antes de comenzar

Usa solo una ISO generada por una ejecución exitosa del pipeline Cutefish. La imagen debe ocupar menos de 3.500.000.000 bytes para caber en el Kingston USB de 4 GB. Haz copia de seguridad del disco interno.

## 1. Descargar y comprobar

Abre el release enlazado desde la ejecución exitosa de GitHub Actions y descarga:
- NOVA-AIO-Edition.iso
- NOVA-AIO-Edition.iso.sha256

En PowerShell, ejecuta:

    Get-FileHash .\NOVA-AIO-Edition.iso -Algorithm SHA256
    Get-Content .\NOVA-AIO-Edition.iso.sha256
    (Get-Item .\NOVA-AIO-Edition.iso).Length

El hash debe coincidir exactamente y el tamaño ser inferior al límite indicado.

## 2. Grabar Kingston con Rufus

1. Descarga Rufus desde https://rufus.ie/.
2. Selecciona cuidadosamente el Kingston de 4 GB; Rufus borrará su contenido.
3. Selecciona la ISO NOVAOS.
4. Pulsa Empezar. Cuando pregunte entre modo ISO y modo DD, usa DD para conservar la imagen híbrida.
5. Expulsa la memoria de forma segura al terminar.

## 3. Arrancar el HP

1. Apaga el HP por completo y conecta la USB.
2. Enciende y pulsa repetidamente Esc.
3. En el Startup Menu, pulsa F9 (Boot Device Options).
4. Selecciona la entrada UEFI del Kingston.
5. Arranca NOVAOS Live. No modifiques el disco interno todavía.

## 4. Probar el escritorio Cutefish

Comprueba que aparece el escritorio nativo Cutefish: barra superior, dock, launcher, ventanas y Cutefish DM al bloquear/cerrar sesión. Revisa resolución y aceleración gráfica, Wi-Fi, Ethernet, Bluetooth, sonido, micrófono, cámara, USB, suspensión y temperaturas.

Si la sesión vuelve a consola, muestra pantalla negra, no hay aceleración gráfica o falta una función esencial, no instales todavía. Conserva el sistema actual y recoge el informe de hardware NOVA.

## 5. Instalar

Cuando las pruebas Live estén correctas, abre el icono Instalar NOVAOS. El instalador de esta edición es Cutefish Installer, no Calamares. Verifica con cuidado el disco de destino y el particionado; una instalación que borra el disco elimina sus datos.

Tras instalar, reinicia sin la USB y comprueba el login Cutefish DM, la sincronización horaria, red, audio y actualizaciones.

## Seguridad

No uses releases viejos de XFCE/Plank/Picom para instalar la edición Cutefish. La compilación automatizada no sustituye la prueba real en el HP.
