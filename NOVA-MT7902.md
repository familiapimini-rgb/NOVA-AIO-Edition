# Soporte MediaTek MT7902 en NOVAOS

## Hardware objetivo

- PCI ID: `14c3:7902`
- Subsistema del ASUS X1502VA: `1a3b:5520`
- Driver del kernel: `mt7921e`
- Firmware Wi-Fi directo:
  - `WIFI_MT7902_patch_mcu_1_1_hdr.bin`
  - `WIFI_RAM_CODE_MT7902_1.bin`

## Implementación en NOVA Gaming

NOVA utiliza el driver **nativo del kernel**, no un módulo DKMS externo:

- Debian 13 Trixie Backports, kernel `7.3.4-1~bpo13+1`.
- El hook de construcción comprueba que `mt7921e` anuncia el alias PCI `14c3:7902`.
- Los blobs oficiales se instalan desde `firmware-mediatek` de Trixie Backports (build verificado con `20260916-1~bpo13+1`).
- `disable_aspm=1`, dominio regulatorio `CO`, NetworkManager sin MAC aleatoria en escaneos y ahorro Wi-Fi desactivado.
- La reparación intenta cargar el módulo nativo antes de reactivar radio y NetworkManager.

El soporte de MT7902 se incorporó al driver principal de Linux en el ciclo 7.0/7.1; en kernel 7.1+ no se necesita el parche DKMS para añadir solamente el ID PCI. NOVA exige un kernel moderno y comprueba el alias durante el build.

## Auditoría de alphingj/mt7902-linux-wifi

Repositorio revisado: https://github.com/alphingj/mt7902-linux-wifi

**No se integra su instalador `install.sh` en NOVA**, por estos motivos:

1. `setup-firmware.sh` crea enlaces simbólicos de los nombres MT7902 hacia archivos MT7922. Eso es un fallback, no los blobs MT7902 oficiales que ya distribuye linux-firmware.
2. `build-driver.sh` termina reemplazando su Makefile/DKMS para construir `mt7902_stub`. El `probe()` de ese módulo devuelve `-ENODEV`; no implementa la radio ni añade el ID PCI a `mt7921e`.
3. El subdirectorio alternativo `mt7902-driver/build.sh` es otro camino: parchea el ID y recompila módulos fuera del árbol. No es necesario con el kernel de NOVA y podría interferir con el requisito de módulos firmados.

El README y las notas de versión del repositorio afirman disponer de firmware oficial, pero el script de firmware que acompaña al instalador todavía enlaza los nombres MT7902 a MT7922. Por eso NOVA ahora rechaza enlaces simbólicos en los dos nombres de firmware y el diagnóstico muestra explícitamente ese caso.

## Fuentes técnicas

- Firmware oficial MT7902 registrado en linux-firmware: https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware/+/24247053afda2bab6b4ace42402dbf9f3b1305d6/WHENCE
- Incorporación de los blobs MT7902 por MediaTek y aceptación en linux-firmware: https://lists.infradead.org/pipermail/linux-mediatek/2026-February/103887.html
- Soporte integrado en kernel 7.1+: https://github.com/openwrt/mt76/issues/1116

## Límite de validación

La compilación comprueba la presencia del alias PCI y los blobs de firmware; eso no demuestra que el adaptador se asocie a un punto de acceso. La conexión real debe probarse en el ASUS X1502VA. Si aparece el dispositivo pero no conecta, guardar el informe de **Wi-Fi NOVA: Diagnosticar / Reparar** para identificar si falla la carga del firmware, el escaneo, la autenticación o DHCP.
