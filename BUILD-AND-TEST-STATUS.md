# NOVAOS CachyOS · estado del build y pruebas

## Build publicado

- **Build:** 32
- **Commit fuente:** 532b35cea2faba87684df6ee6176a4c014bf959f
- **GitHub Actions:** https://github.com/familiapimini-rgb/NOVA-AIO-Edition/actions/runs/48643627366
- **Release preliminar:** https://github.com/familiapimini-rgb/NOVA-AIO-Edition/releases/tag/novaos-cachyos-sb-mok-48643627366-1
- **Estado CI:** Success; los pasos de validación, construcción, empaquetado, publicación y carga terminaron correctamente.
- **Tamaño ISO:** 1.932.525.568 bytes
- **SHA-256 ISO:** 059e092b322e73e734f77835e1bdf6a286b7223e00e1becc5cf129f08c3af717
- **Partes:** NOVAOS-CachyOS.iso.part-00 (1.073.741.824 bytes) y NOVAOS-CachyOS.iso.part-01 (858.783.744 bytes).
- **Artifact ZIP:** 1.899.812.475 bytes; SHA-256 del ZIP e65f182ea2be852e31cb50fa525f618b3e3a8a07192a67aa0690ceff1236dad0.
- **Clave privada MOK de build:** eliminada antes de publicar; solo se publica el certificado público.

La compilación comprobó el checksum de la ISO, reconstruyó las partes y comparó el SHA-256 combinado con el de la ISO original. El archivo reconstruido pasó sha256sum --check.

## Comprobaciones automatizadas que pasaron

- Sintaxis Bash/Python y validaciones estáticas del perfil CachyOS.
- Creación de la imagen ArchISO y del paquete novaos-core.
- Shim firmado por Microsoft CA 2011 y CA 2023 y MokManager firmado.
- GRUB Live y kernel CachyOS firmados con la MOK de la release.
- Contenido SBAT del GRUB Live y del GRUB instalado verificado frente al nivel de generación del ejecutable GRUB.
- GRUB con comprobación de shim_lock para impedir arranque UEFI si falta el verificador.
- Certificado MOK presente y coincidente en la ISO 9660 y en la imagen EFI FAT.
- Driver mt7921e, alias PCI 14c3:7902 y los dos blobs MT7902 con hash y tamaño esperados.
- NetworkManager, iw y herramientas NOVA de diagnóstico Wi‑Fi.
- Utilidades NOVA de memoria, RAPL/temperatura, asistencia de hardware y diagnóstico Fortnite/EAC presentes.

Durante la fase base de ArchISO se imprimió un warning de SBAT por su GRUB intermedio. El script de Secure Boot reconstruye el GRUB de NOVA con el nivel detectado y valida el .sbat incrustado en los binarios finales antes de firmarlos.

## Pruebas físicas pendientes

- Arranque Live en el ASUS VivoBook X1502VA con Secure Boot activado y enrolamiento de la MOK del USB.
- Inicio de Calamares y particionado manual en dual boot sin formatear la ESP ni afectar Windows.
- Enrolamiento de la MOK local de la instalación y arranque del sistema instalado desde el SSD.
- Asociación del MT7902 a una red WPA, DHCP y reconexión después de reiniciar/suspender.
- Audio, brillo, touchpad, suspensión, batería, gráficos y aceleración Vulkan.
- Lectura/escritura real de RAPL y cualquier control térmico expuesto por el firmware.
- Lanzamiento de Fortnite/EAC y Warframe.

**Conclusión:** build de software y empaquetado verificados en CI; hardware y experiencia de instalación aún no probados. Esta release se conserva como preliminar hasta completar esas pruebas. No es una certificación de Secure Boot en el ASUS ni de Epic.
