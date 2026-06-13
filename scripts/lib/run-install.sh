#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: run-install.sh COMMAND" >&2
  exit 2
fi

exec bash -lc "$*"
