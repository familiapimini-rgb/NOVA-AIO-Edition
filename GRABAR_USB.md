# Grabar NOVA en el Kingston de 4 GB

1. Confirma que `output\NOVA-AIO-Edition.iso` existe y que Windows muestra un tamaño inferior a **3.500.000.000 bytes**.
2. Verifica el archivo:

   ```powershell
   Get-FileHash .\output\NOVA-AIO-Edition.iso -Algorithm SHA256
   Get-Content .\output\NOVA-AIO-Edition.iso.sha256
   ```

   Los valores deben coincidir.
3. Descarga Rufus desde su web oficial: https://rufus.ie/
4. Conecta el Kingston. **La escritura borra todo lo que haya en el USB.** Copia antes los archivos importantes.
5. En Rufus, selecciona el Kingston correcto por nombre y capacidad, elige `NOVA-AIO-Edition.iso` y pulsa Empezar.
6. Si Rufus pregunta entre modo ISO y modo DD, selecciona **DD** para escribir la imagen híbrida tal cual.
7. Espera a que Rufus termine. Expulsa el USB de forma segura.
8. En el HP, abre el menú de arranque al encender (en muchos HP es `F9`; puede variar), selecciona el Kingston y prueba primero la opción Live sin instalar.
9. Solo abre Calamares cuando hayas comprobado que el escritorio, la pantalla, el teclado, el Wi-Fi y el sonido funcionan.

**Aviso:** nunca elijas el disco interno del HP en Rufus. La unidad de destino debe ser el Kingston USB.
