# Arquitectura de NOVAOS CachyOS

## Estructura de código

- nova-cachyos/profiledef.sh: metadatos del perfil ArchISO.
- nova-cachyos/packages.x86_64: paquetes del sistema Live.
- nova-cachyos/airootfs/: ajustes de Calamares, Live y arranque.
- nova-cachyos/rootfs/: carga útil NOVA instalada como paquete novaos-core.
- nova-cachyos/pkg/novaos-core/PKGBUILD: definición del paquete de sistema NOVA.
- nova-cachyos/scripts/build-iso.sh: constructor; fija el commit upstream CachyOS y crea la imagen.
- nova-cachyos/scripts/secureboot-sign-iso.sh: añade shim/MokManager, genera GRUB, firma y valida la cadena EFI.
- nova-cachyos/scripts/validate-project.sh: validaciones del perfil, del instalador y de Secure Boot.

## Flujo de build

1. GitHub Actions valida Bash, archivos y requisitos del perfil.
2. El contenedor Arch Linux instala ArchISO y herramientas de firma.
3. El perfil de CachyOS se descarga en el commit fijado.
4. NOVA se empaqueta como novaos-core, evitando duplicar archivos al superponer el rootfs.
5. mkarchiso construye el medio Live híbrido.
6. El script Secure Boot obtiene shim/MokManager firmados, detecta el nivel SBAT de GRUB, reconstruye el GRUB Live y el GRUB de instalación, firma GRUB y kernel con una MOK efímera y vuelve a empaquetar la ISO.
7. Las firmas, el contenido SBAT, shim_lock, el certificado en la ISO/EFI FAT, tamaño y SHA-256 se validan antes de publicar.

La clave privada de la firma de la ISO se elimina antes de completar el job. Solo se distribuye el certificado público necesario para enrolar la MOK del Live.

## Dos enrolamientos distintos

- **MOK de la ISO Live:** se firma GRUB y kernel Live. El primer arranque de shim en un equipo nuevo abre MokManager para que el propietario agregue el certificado público del USB.
- **MOK del sistema instalado:** Calamares crea una clave diferente dentro del SSD, firma GRUB y el kernel regular y solicita su enrolamiento en el próximo reinicio. La clave privada se conserva localmente para firmar futuras actualizaciones del kernel regular.

La separación evita publicar una clave privada que firme las instalaciones de todos los usuarios.

## Política de integración

La ISO no se commitea en Git: es un artefacto grande publicado como Release, con partes y checksum. El código fuente, el pipeline y la documentación se mantienen en la rama principal. Las releases permanecen preliminares hasta probar arranque, instalación y hardware físico.

No se deben eliminar comprobaciones SBAT, shim_lock, firmas Microsoft/MOK, comprobaciones de checksum ni validaciones de preservación de Windows para acelerar el build.
