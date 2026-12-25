#!/usr/bin/env bash
# Fails (without rewriting anything) if gofumpt would change a file. With no
# arguments it checks the whole tree (CI, `just check`); with FILE arguments only
# those (pre-commit). `just fmt` is the fixer.
set -euo pipefail
if [ "$#" -eq 0 ]; then
  set -- .
fi
out="$(gofumpt -l "$@")"
if [ -n "$out" ]; then
  echo "gofumpt: these files are not formatted (run 'just fmt'):" >&2
  echo "$out" >&2
  exit 1
fi
