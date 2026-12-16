#!/usr/bin/env bash
# Checks that the docs match the code. Run from the repository root: bash scripts/check-docs.sh [base-ref]
#   1. every screen (App/**/*Screen.swift) is listed in docs/code-map.md
#   2. every service (Sources/**/*Service.swift) is listed in docs/code-map.md
#   3. every relative link in README.md and docs/*.md points at a file that exists
#   4. with a base ref (pull requests, e.g. origin/main): a changed screen or service needs a changed docs/code-map.md
set -uo pipefail
cd "$(dirname "$0")/.."

map=docs/code-map.md
fail=0
problem() { printf 'docs check: %s\n' "$1" >&2; fail=1; }

# 1. screens
while read -r file; do
  grep -qF "$(basename "$file" .swift)" "$map" || problem "screen $file is not in $map"
done < <(find App -name '*Screen.swift' 2>/dev/null | sort)

# 2. services
while read -r file; do
  grep -qF "$(basename "$file" .swift)" "$map" || problem "service $file is not in $map"
done < <(find Sources -name '*Service.swift' 2>/dev/null | sort)

# 3. links
for doc in README.md docs/*.md; do
  while read -r link; do
    target=${link%%#*}
    [[ -z "$target" ]] && continue
    [[ -e "$(dirname "$doc")/$target" ]] || problem "$doc links to $link, which does not exist"
  done < <(grep -oE '\]\([^)#:]+(#[^)]*)?\)' "$doc" | sed -E 's/^\]\(//; s/\)$//')
done

# 4. changed code needs a changed map
if [[ -n "${1:-}" ]]; then
  changed=$(git diff --name-only "$1"...HEAD 2>/dev/null) || { problem "cannot compare with $1"; changed=''; }
  if grep -qE '(Screen|Service)\.swift$' <<<"$changed" && ! grep -qxF "$map" <<<"$changed"; then
    problem "a screen or service changed, but $map did not; update it (see docs/INDEX.md)"
  fi
fi

[[ $fail -eq 0 ]] && echo 'docs check: ok'
exit $fail
