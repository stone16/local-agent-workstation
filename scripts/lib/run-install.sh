#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: run-install.sh COMMAND" >&2
  exit 2
fi

# Intentionally execute the trusted catalog-derived command string.
exec bash -c "$1"
