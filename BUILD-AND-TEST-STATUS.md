# Estado de compilación y pruebas de NOVAOS

## Implementado en la rama de trabajo

- [x] Perfil visual XFCE + WhiteSur, iconos, Inter, wallpaper NOVA y controles de ventana a la izquierda.
- [x] Dock Plank NOVA Glass, barra superior, Finder, Launchpad, NOVA Effects, NOVA Update y panel de componentes.
- [x] Perfiles de composición adaptativos GLX, transparencia equilibrada y respaldo XRender/XFWM.
- [x] Magic Lamp como complemento opcional; Compiz no se instala ni queda residente por defecto.
- [x] ZRAM, firmware, microcódigo Intel/AMD, herramientas de diagnóstico y soporte amplio de hardware.
- [x] Constructor Debian 13 Trixie amd64 con ISO híbrida BIOS/UEFI y SquashFS XZ.
- [x] Preflight del helper de GRUB de Calamares y prueba real de ida/vuelta SquashFS en el hook de construcción.
- [x] Script `scripts/test-live-image.sh` para inspeccionar la ISO final y comparar archivos del Live con los archivos fuente.
- [x] Pipeline con etapas separadas Validate → Build → Verify Live → Publish.
- [x] El informe de compilación se conserva incluso cuando el build falla.
- [x] Las ejecuciones fallidas/canceladas se conservan para depuración; no hay limpieza automática de historial.
- [x] La publicación de prerelease queda bloqueada hasta que pase la verificación de paridad.

## Pendiente de ejecutar / confirmar en GitHub Actions

- [ ] Validación CI de esta revisión.
- [ ] Compilación completa de la ISO desde el commit actual.
- [ ] Verificación de entradas BIOS y UEFI de la ISO generada.
- [ ] Extracción del SquashFS y verificación de todos los paquetes declarados.
- [ ] Comparación SHA-256 de los componentes Glass, aplicaciones, perfil de escritorio y configuración Live.
- [ ] Verificación del módulo Calamares `unpackfs`, helper de GRUB y política que elimina el autologin Live.
- [ ] Confirmar que el commit registrado dentro de la ISO coincide con el SHA de la ejecución.
- [ ] Revisar artefactos e informe de paridad de una ejecución exitosa.

## Pruebas físicas obligatorias

- [ ] Arranque Live real en UEFI y BIOS cuando el equipo lo admita.
- [ ] HP All-in-One: pantalla, resolución, GPU, Wi-Fi/Ethernet, Bluetooth, audio, micrófono, cámara, USB y sensores.
- [ ] Dock único, barra superior, Finder, Browser, Terminal, Configuración, Launchpad y NOVA Effects.
- [ ] Probar perfiles Cristal, Equilibrado y Compatibilidad en hardware acelerado y antiguo.
- [ ] Suspensión/reanudación, reinicio, apagado, batería cuando exista y estabilidad térmica.
- [ ] Calamares en una máquina de prueba/VM y después en el AIO solo con copia de seguridad.
- [ ] Comparar primer inicio instalado con el Live: mismo escritorio, temas, dock, panel, aplicaciones y componentes.
- [ ] Confirmar que el servicio elimina `50-nova-live.conf` antes de LightDM en el sistema instalado.

## Criterio de publicación

Una compilación CI correcta demuestra que la ISO se construyó y que su raíz Live contiene los componentes previstos. No certifica por sí sola el funcionamiento de todos los periféricos ni el arranque físico de cada modelo. NOVAOS no se declara certificado en el HP hasta completar la lista de pruebas físicas.

