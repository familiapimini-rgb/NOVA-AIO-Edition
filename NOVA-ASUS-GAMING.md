# NOVAOS CachyOS · perfil ASUS VivoBook X1502VA

## Equipo objetivo

- ASUS VivoBook 15 X1502VA.
- Intel Core i5-13420H, gráficos Intel integrados.
- 16 GB DDR4 y SSD NVMe.
- MediaTek MT7902 PCI 14c3:7902.
- Windows 11 instalado en GPT; el objetivo es dual boot con Secure Boot activo.

## Potencia y temperatura

NOVA ASUS Control ofrece una interfaz para perfiles de energía y límites Intel RAPL. Los valores PL1/PL2 predeterminados son 18 W / 30 W, pero solo se aplican cuando el kernel y el firmware publican controles compatibles y escribibles. Tras aplicar un cambio, la herramienta debe volver a leer los valores y mostrar el estado real.

El soporte de TCC/DPTF depende de los dispositivos de enfriamiento que exponga ACPI. La presencia del módulo no garantiza que el offset sea programable en todas las BIOS.

NOVA no desactiva ni altera PROCHOT, no aplica undervolt/MSR arbitrarios y no fuerza curvas de ventilador. Si el firmware no expone control de ventilador soportado, permanece activa la curva automática de ASUS.

## Memoria

ZRAM zstd y PSI permiten observar presión de memoria y mantener swap comprimida. NOVA no vacía page cache periódicamente ni ejecuta limpiadores residentes agresivos.

## Gráficos y juegos

La ISO integra Mesa, Vulkan Intel y bibliotecas de 32 bits, GameMode y MangoHud. Steam/Proton y el asistente Fortnite/EAC se configuran desde los paquetes y herramientas CachyOS presentes en el perfil. La presencia de un asistente o de los paquetes EAC no certifica el lanzamiento del juego.

## Secure Boot y Windows

La edición Live usa shim Microsoft + MOK NOVA. La instalación con Secure Boot activo crea una MOK independiente, firma el kernel CachyOS regular y añade una entrada UEFI NOVA. El kernel especializado EAC de CachyOS conserva la firma oficial upstream; el hook NOVA no lo re-firma.

No desactives Secure Boot para instalar. No conviertas el SSD de Windows a MBR, no borres Windows Boot Manager y no formatees la partición EFI existente. Usa particionado manual y revisa todas las operaciones antes de confirmar.

## BIOS y drivers

fwupd solo puede ofrecer firmware cuando el modelo publica una cápsula compatible en el catálogo configurado. NOVA no instala BIOS de Windows ni flashea BIOS automáticamente. Usa los controladores del kernel y firmware Linux adecuados al identificador de hardware; no ejecutes instaladores Windows dentro de Linux.
