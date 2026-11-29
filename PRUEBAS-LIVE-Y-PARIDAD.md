# Protocolo de pruebas Live y sistema instalado

## Regla principal

La sesión Live y el sistema instalado deben usar **la misma raíz Debian y el mismo escritorio NOVA**. La ISO contiene `/live/filesystem.squashfs`. Calamares usa el módulo `unpackfs` para desplegar esa raíz en el disco destino; no debe reconstruir ni instalar un segundo escritorio diferente.

Por diseño, las dos sesiones solo pueden diferir en elementos propios de la sesión:
- Live crea/usa el usuario temporal `nova` y permite autologin para facilitar la prueba.
- Calamares crea el usuario definitivo que elige la persona.
- En el primer arranque instalado, `nova-disable-live-autologin.service` elimina `/etc/lightdm/lightdm.conf.d/50-nova-live.conf` antes de iniciar LightDM.
- La fase `packages` de Calamares retira componentes exclusivos de Live (como `live-boot`, `live-config` y `calamares-settings-debian`) después de desplegar la raíz. No reinstala ni sustituye el escritorio.
- El resto de paquetes, temas, iconos, aplicaciones, dock, barra, compositor y perfil de escritorio procede del mismo sistema de archivos de la ISO.

## Validación automática

GitHub Actions ejecuta:
1. Validación de estructura, sintaxis, Python, SVG, lanzadores, paquetes y recursos.
2. Construcción de la ISO en Debian 13 Trixie.
3. Comprobación del checksum, ISO 9660 y entradas El Torito BIOS/UEFI.
4. Extracción de `filesystem.squashfs` y lectura de la base dpkg.
5. Verificación de que todos los paquetes declarados en `nova-aio.list.chroot` están instalados.
6. Comparación SHA-256 entre los archivos de escritorio fuente y los que están realmente dentro del SquashFS.
7. Comprobación de Calamares/unpackfs, helper GRUB y retirada del autologin Live.
8. Confirmación de que `/etc/novaos-build-commit` coincide con el commit de la ejecución.

El informe se publica como artefacto `NOVAOS-Live-Parity-Report-…`. Una compilación no supera la fase de publicación si falla cualquiera de esas comprobaciones.

## Prueba física del modo Live

Arranca desde la USB sin instalar. Comprueba:

- [ ] Resolución, brillo, teclado, touchpad/ratón y teclas especiales.
- [ ] GPU y aceleración real: `glxinfo -B`; identificar si el renderer es hardware o llvmpipe.
- [ ] Wi-Fi, Ethernet, Bluetooth y reconexión después de suspender.
- [ ] Altavoces, auriculares, micrófono y control de volumen.
- [ ] Cámara y dispositivos USB.
- [ ] Finder, Firefox ESR, Terminal, Configuración, Launchpad, NOVA Effects y NOVA Update.
- [ ] Dock: centrado, auto-ocultación, ampliación, sin una franja borrosa fija debajo.
- [ ] Barra superior: reloj centrado, red/audio y batería cuando exista.
- [ ] Perfiles Cristal, Equilibrado y Compatibilidad; sin doble compositor.
- [ ] Suspensión, reanudación, reinicio y apagado.
- [ ] Temperaturas, ventiladores y estabilidad en uso normal.

Guarda el informe de hardware desde **NOVA Hardware Report** y el resultado de `bash scripts/nova-idle-snapshot.sh` si el repositorio está disponible en el equipo de prueba.

## Prueba del sistema instalado

Hazla primero en una VM o disco de prueba; no arriesgues el disco con datos del usuario.

1. Arranca la ISO candidata aprobada y abre Calamares desde el escritorio Live.
2. Instala en el disco virtual/de prueba y crea un usuario.
3. Reinicia desde el disco instalado y retira la ISO.
4. Confirma que aparece el greeter normal de LightDM y no hay autologin.
5. Comprueba que el usuario instalado recibe la misma barra, dock, wallpaper, temas, iconos, Finder, Launchpad y NOVA Effects.
6. Comprueba que están presentes los mismos componentes principales y el mismo commit:

```bash
cat /etc/novaos-build-commit
cat /etc/novaos-release
test ! -e /etc/lightdm/lightdm.conf.d/50-nova-live.conf
systemctl status nova-disable-live-autologin.service --no-pager
systemctl --failed --no-pager
```

7. Repite conectividad, audio, vídeo, suspensión/reanudación y medición de reposo.

## Qué significa un resultado correcto

- **CI verde:** la ISO y la raíz Live pasaron la inspección automatizada y los archivos del escritorio coinciden con el código fuente.
- **Live físico aprobado:** los controladores y periféricos funcionaron en el modelo de PC probado.
- **Instalado aprobado:** Calamares instaló la raíz Live y el primer arranque conservó la misma experiencia, salvo las diferencias deliberadas de usuario/autologin.
- **Certificado para un modelo concreto:** únicamente después de que pasen las pruebas físicas de ese equipo.

No presentar CI verde como certificación universal de hardware. Una máquina virtual no sustituye pruebas físicas de GPU, Wi-Fi, audio, cámara, suspensión ni ventilación.
