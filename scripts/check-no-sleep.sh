#!/usr/bin/env bash
# Fails if non-test Go code calls Sleep. With no arguments it scans the whole
# tree (CI, `just check`); with FILE arguments it scans only those (pre-commit).
set -euo pipefail
if [ "$#" -gt 0 ]; then
  files=()
  for f in "$@"; do
    case "$f" in
      *_test.go) ;;
      *.go) [ -f "$f" ] && files+=("$f") ;;
    esac
  done
  [ "${#files[@]}" -eq 0 ] && exit 0
  set -- "${files[@]}"
else
  set -- --glob '*.go' --glob '!*_test.go' .
fi
if rg -n 'time\.Sleep|Sleep\(' "$@"; then
  echo "check-no-sleep: forbidden sleep in non-test Go code" >&2
  exit 1
fi
