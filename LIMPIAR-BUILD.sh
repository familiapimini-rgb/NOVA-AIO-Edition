#!/usr/bin/env bash
set -Eeuo pipefail
WORK_DIR="${NOVA_BUILD_DIR:-/var/tmp/nova-aio-livebuild}"
if [[ ! -f "$WORK_DIR/.nova-aio-workdir" ]]; then
    echo "No encuentro la marca de trabajo NOVA en $WORK_DIR; no borro nada." >&2
    exit 1
fi
read -r -p "Esto borra el árbol temporal de compilación $WORK_DIR. Escribe BORRAR NOVA: " confirm
if [[ "$confirm" != 'BORRAR NOVA' ]]; then echo 'Cancelado.'; exit 1; fi
rm -rf -- "$WORK_DIR"
echo 'Árbol temporal NOVA eliminado.'
