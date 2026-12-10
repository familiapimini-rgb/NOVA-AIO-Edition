# MediaTek MT7902 en NOVAOS CachyOS

## Hardware objetivo

- PCI vendor/device: 14c3:7902.
- Subsistema esperado en ASUS X1502VA: 1a3b:5520.
- Driver del kernel: mt7921e.
- Paquete: linux-firmware-mediatek.
- Blobs de firmware comprobados:
  - WIFI_MT7902_patch_mcu_1_1_hdr.bin
  - WIFI_RAM_CODE_MT7902_1.bin

## Qué valida el build 32

El constructor comprueba que los árboles de módulos del kernel incluyen mt7921e, que el módulo anuncia el alias PCI 14c3:7902, y que los dos blobs de firmware están presentes con hash SHA-256 y tamaño esperados. También comprueba NetworkManager, iw, rfkill y las utilidades NOVA de diagnóstico.

Esto valida presencia y coherencia estática; **no prueba la conexión real**. Todavía debe comprobarse en el X1502VA la carga del firmware, escaneo de redes, asociación WPA, DHCP, reconexión y suspensión.

## Diagnóstico en el sistema Live

Abre NOVA Wi‑Fi Diagnostic. El informe permite distinguir entre:
- Adaptador PCI ausente.
- Driver no enlazado o módulo no cargado.
- Firmware ausente o error de carga.
- Interfaz inalámbrica bloqueada.
- Fallo de escaneo, autenticación WPA o DHCP.

También puedes ejecutar:

    lspci -nnk -d 14c3:7902
    modinfo mt7921e
    iw dev
    rfkill list
    nmcli device status
    journalctl -b -k | grep -Ei 'mt7921|firmware|wlan|wifi'

## Decisión de diseño

NOVA usa el driver del kernel y firmware MediaTek del paquete upstream. No integra instaladores DKMS de terceros que sustituyan firmware con symlinks o creen módulos incompletos; eso puede romper actualizaciones y Secure Boot.
