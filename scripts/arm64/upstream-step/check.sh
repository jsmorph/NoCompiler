#!/usr/bin/env bash
# Check fetchMem and HwStepUp against Arm64.Step without hooks, using the
# pinned upstream decoder and evaluator on both sides.
# Usage: scripts/arm64/upstream-step/check.sh [UPSTREAM_CHECKOUT]
# The pinned source selects its own Lean toolchain.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../../.." && pwd)
REPO=https://github.com/google-deepmind/code-verification.git
COMMIT=$(sed -n 's/^COMMIT=//p' "$ROOT/scripts/arm64/check-vendor.sh")
up=${1:-}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [[ -z "$up" ]]; then
  up="$tmp/upstream"
  git init -q "$up"
  git -C "$up" fetch -q --depth 1 "$REPO" "$COMMIT"
fi
git -C "$up" archive "$COMMIT" arm64-semantics/{Arm64,Arm64.lean,lean-toolchain} | tar -x -C "$tmp"
pkg="$tmp/arm64-semantics/Arm64"
defs=$(sed -n '/^-- BEGIN upstream-step/,/^-- END upstream-step/p' "$ROOT/lean/NoCompiler/ISA/AArch64/Model/Adequacy.lean" |
  sed '1d;$d' | sed 's/\bWord\b/BitVec 64/g')
[ -n "$defs" ] || { echo "no definitions between the markers" >&2; exit 2; }
out="$pkg/NocompilerStepCheck.lean"
printf '%s\n' "$defs" > "$out.defs"
awk -v defs="$out.defs" '$0 == "-- DEFINITIONS" { while ((getline l < defs) > 0) print l; next } { print }' \
  "$HERE/StepCheck.lean" > "$out"
cd "$pkg"
lake build Arm64.Trusted.ISA.Semantics
lake env lean NocompilerStepCheck.lean
echo "upstream-step: HwStepUp iff Arm64.Step (no hooks, upstream decoder and evaluator) at $COMMIT"
