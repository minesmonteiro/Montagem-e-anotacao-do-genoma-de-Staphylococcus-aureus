#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
echo "Ola do go.sh, estou em: $(pwd)"
exec make "$@"
