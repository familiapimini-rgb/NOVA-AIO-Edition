# NOVAOS — Cutefish, gráficos y presupuesto de recursos

## Arquitectura visual

NOVAOS utiliza Cutefish Desktop como shell Wayland nativo. El compositor, las ventanas, el dock, la barra de menú, el launcher y el lock screen pertenecen a Cutefish. No se inicia Picom, Plank ni un panel XFCE, para evitar dos compositores, barras duplicadas o una banda borrosa permanente.

La estética de cristal debe proceder de los componentes nativos de Cutefish. Los fondos y la marca NOVA se mantienen originales; no se sustituyen componentes del sistema con recursos propietarios de Apple.

## Compatibilidad

Cutefish necesita una GPU/controlador que ofrezca KMS y aceleración EGL/OpenGL ES. Se incluye Mesa y firmware de varias familias de GPU, además de XWayland para programas X11. La existencia de un driver no prueba que el compositor arranque correctamente en todos los equipos.

El HP All-in-One Ryzen 5 3500U / Radeon Vega es el primer destino de prueba. Si Wayland no funciona bien, la imagen no se declara lista para instalar; el modo de recuperación debe permitir diagnosticarlo.

## Memoria y temperatura

Meta de ingeniería: un escritorio contenido en RAM y un sistema fresco en equipos modestos. La aspiración histórica de 550 MiB en reposo no es un resultado demostrado ni una promesa de esta edición Cutefish. Hay que registrar MemAvailable, RSS, uso de GPU y temperaturas en el mismo equipo, resolución, brillo y minutos después del login.

Se conserva ZRAM zstd al 50 % como punto de partida. El rendimiento real depende de GPU, driver, kernel, memoria, pantalla y aplicaciones abiertas.

## Aceptación

La CI prueba que la ISO contiene el compositor Cutefish, los paquetes del shell, el gestor de inicio y el instalador, y que no arrastra XFCE/Plank/Picom. La prueba física debe comprobar composición, dock, barra, suspensión, consumo, temperaturas, red, sonido y cámara.
