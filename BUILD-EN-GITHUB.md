# Construir la ISO en GitHub Actions (sin WSL local)

Esta ruta evita instalar Debian/WSL en tu VivoBook. Necesitas una cuenta de GitHub.

1. Crea un repositorio nuevo en GitHub, por ejemplo `NOVA-AIO-Edition`.
2. Sube el contenido de esta carpeta al repositorio conservando la estructura y la carpeta `.github`.
3. Abre la pestaña **Actions** del repositorio y habilita los workflows si GitHub lo solicita.
4. En la lista de workflows selecciona **Build NOVA AIO ISO**, pulsa **Run workflow** y confirma.
5. Espera a que la ejecución termine con marca verde. Si falla, abre el registro del paso `Build in Debian 13` y descarga el log.
6. En la ejecución completada, descarga el artefacto `NOVA-AIO-ISO`.
7. Dentro del artefacto deben aparecer la ISO y su archivo `.sha256`. Comprueba el tamaño y el hash antes de grabar.

El workflow corre un contenedor Debian 13 con permisos de compilación y sube solo una ISO que haya pasado el límite configurado. Si supera 3,5 GB, el workflow falla intencionadamente y no publica una ISO supuestamente apta para el Kingston.

No compartas contraseñas, claves privadas ni tokens de GitHub dentro del proyecto.
