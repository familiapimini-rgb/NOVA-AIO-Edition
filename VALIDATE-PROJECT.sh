#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")" && pwd)"
exec bash "$ROOT/nova-cachyos/scripts/validate-project.sh" "$@"
