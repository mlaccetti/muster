#!/usr/bin/env bash
# Runs a Go check on the packages that contain the given repository-relative
# files. lefthook passes {staged_files} or {push_files}, already filtered by the
# job's glob.
#
#   go-packages.sh lint FILE...   golangci-lint on the changed packages
#   go-packages.sh test FILE...   go test -race on the changed packages and every
#                                 package that imports them (directly or not)
#
# A change to go.mod, go.sum or .golangci.yml selects the whole module (./...),
# as does any file that sits in no package directory below the repo root.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

# git runs hooks with GIT_DIR, GIT_INDEX_FILE, GIT_WORK_TREE and similar set. A
# test that builds a fixture repo (git init, git config, git commit) would act
# on this repository instead of its temp dir, so nothing below sees any GIT_*.
for var in $(compgen -e); do
  case "$var" in GIT_*) unset "$var" ;; esac
done

mode="${1:?usage: go-packages.sh lint|test FILE...}"
shift

# Prints the import-path-relative package dir (./x/y) that owns FILE, or "all".
owner_dir() {
  local f="$1" d
  case "$f" in
    go.mod | go.sum | .golangci.yml) echo all; return ;;
  esac
  d="$(dirname "$f")"
  while [ "$d" != "." ]; do
    # A testdata or embedded-asset dir belongs to the nearest package above it.
    if compgen -G "$d/*.go" >/dev/null; then
      echo "./$d"
      return
    fi
    d="$(dirname "$d")"
  done
  if compgen -G "./*.go" >/dev/null; then echo "."; else echo none; fi
}

dirs=()
all=false
for f in "$@"; do
  o="$(owner_dir "$f")"
  case "$o" in
    all) all=true ;;
    none) ;;
    *) dirs+=("$o") ;;
  esac
done

if [ "$all" = false ] && [ "${#dirs[@]}" -eq 0 ]; then
  echo "go-packages: no Go package affected, nothing to $mode"
  exit 0
fi

if [ "$all" = true ]; then
  pkgs=(./...)
else
  # Deleted packages have no dir left; drop them.
  existing=()
  for d in $(printf '%s\n' "${dirs[@]}" | sort -u); do
    [ -d "$d" ] && existing+=("$d")
  done
  [ "${#existing[@]}" -eq 0 ] && { echo "go-packages: only deleted packages, nothing to $mode"; exit 0; }
  pkgs=("${existing[@]}")
fi

case "$mode" in
  lint)
    echo "golangci-lint run ${pkgs[*]}"
    golangci-lint run "${pkgs[@]}"
    ;;
  test)
    if [ "$all" = false ]; then
      changed="$(go list "${pkgs[@]}")"
      # Add every package whose (test) dependencies include a changed package.
      # Test variants (in-package and external _test packages) are mapped back to
      # the package under test via ForTest; the generated .test main loses its suffix.
      rdeps="$(go list -test -f '{{if .ForTest}}{{.ForTest}}{{else}}{{.ImportPath}}{{end}} {{join .Deps " "}}' ./... |
        awk -v changed="$changed" '
          BEGIN { n = split(changed, c, "\n"); for (i = 1; i <= n; i++) want[c[i]] = 1 }
          { p = $1; sub(/\.test$/, "", p)
            for (i = 2; i <= NF; i++) if ($i in want) { print p; break } }')"
      # shellcheck disable=SC2207 # import paths contain no spaces
      pkgs=($(printf '%s\n' "$changed" "$rdeps" | sed '/^$/d' | sort -u))
    fi
    echo "go test -race -count=1 ${pkgs[*]}"
    go test -race -count=1 "${pkgs[@]}"
    ;;
  *)
    echo "go-packages: unknown mode $mode" >&2
    exit 2
    ;;
esac
