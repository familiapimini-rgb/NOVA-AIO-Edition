# Estado de NOVAOS — migración nativa a Cutefish

## Cambio de arquitectura en esta revisión

- [x] Se identificó el defecto de diseño anterior: XFCE + Plank + Picom con WhiteSur no era el escritorio pedido.
- [x] Paquete principal cambiado a cutefish-desktop, desde el repositorio Debian 13 trixie-nightly firmado.
- [x] Cutefish DM y su servicio nativo sustituyen LightDM.
- [x] Cutefish Installer sustituye Calamares.
- [x] Se conserva firmware amplio, microcódigo Intel/AMD, Mesa/Vulkan, red, Bluetooth, audio, fwupd, diagnóstico y ZRAM.
- [x] Fondos de naturaleza y Plymouth propios de NOVA permanecen.
- [x] VALIDATE-PROJECT.sh rechaza paquetes del escritorio anterior.
- [x] scripts/test-live-image.sh inspecciona la raíz real de la ISO y exige Cutefish sin XFCE/Plank/Picom/LightDM/Calamares/Nemo.
- [x] El pipeline publica únicamente después de construir e inspeccionar la imagen.

## Pendiente de CI para este commit

- [ ] Validación de archivos y huella del repositorio Cutefish.
- [ ] Resolución real de los paquetes nocturnos para Debian 13.
- [ ] Compilación ISO híbrida y comprobación de que cabe en USB de 4 GB.
- [ ] Inspección de SquashFS, Cutefish DM, Cutefish Installer y ausencia del escritorio anterior.
- [ ] Confirmar que la publicación corresponde exactamente al commit probado.

## Pruebas físicas obligatorias

- [ ] Arranque Live real en el HP All-in-One Ryzen 5 3500U / Vega.
- [ ] Comprobar pantalla, resolución, aceleración, Wayland y XWayland.
- [ ] Comprobar Wi-Fi, Ethernet, Bluetooth, audio, micrófono, cámara, USB y suspensión.
- [ ] Comprobar dock, barra global, launcher, lock screen, Cutefish DM y Cutefish Installer.
- [ ] Medir RAM en reposo, uso de GPU, temperatura y fluidez con las mismas condiciones antes/después.
- [ ] Instalar solo después de completar las pruebas Live y respaldar los datos del disco.

**Estado:** la migración de arquitectura está en revisión. No se declara una ISO Cutefish lista hasta que CI y la prueba física confirmen el resultado.
