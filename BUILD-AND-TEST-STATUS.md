# Estado de verificación

- [x] Estructura inicial del proyecto creada.
- [x] `build.sh` con comprobación de espacio y límite estricto de ISO.
- [x] Referencia a paquetes actuales de Debian 13; no se usa el paquete obsoleto `policykit-1`.
- [x] Scripts Bash revisados con `bash -n`.
- [x] Validador de estructura incluido.
- [ ] Instalación y resolución de todos los paquetes mediante `apt`.
- [ ] Compilación real de ISO en Debian 13.
- [ ] Comprobación de tamaño del archivo ISO construido.
- [ ] Verificación de integridad SHA-256 del artefacto compilado.
- [ ] Prueba de arranque BIOS en hardware/VM.
- [ ] Prueba de arranque UEFI en hardware/VM.
- [ ] Prueba de Wi-Fi, GPU, audio y Calamares en el HP All-in-One.

La compilación real no se puede marcar como hecha hasta que un entorno con acceso funcional a repositorios complete el workflow.
