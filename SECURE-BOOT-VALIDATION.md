# NOVAOS Secure Boot Edition — validation notes

This profile builds a Debian 13 Trixie live image with the standard Microsoft-trusted UEFI chain:

1. Microsoft-signed shim from Debian's `shim-signed`.
2. Debian-signed GRUB from `grub-efi-amd64-signed`.
3. A Debian backports kernel whose PE signature is verified during the build.

The Live ISO keeps legacy BIOS and UEFI boot paths. Secure Boot applies only to native UEFI boot; the legacy BIOS path is not a Secure Boot path.

## Hardware validation still required

The CI build verifies the signed EFI executables and kernel in the image. It cannot test the ASUS VivoBook's firmware database or perform a real Secure Boot boot. A physical test on the X1502VA with Secure Boot enabled is required before calling the ISO hardware-verified.

This edition does not claim Epic/Fortnite Easy Anti-Cheat certification. The CachyOS EAC signing chain is separate and may require enrolling an additional certificate in firmware.

Do not disable Secure Boot or change the internal Windows SSD partition table to test this image.
