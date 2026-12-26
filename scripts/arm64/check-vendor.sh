#!/usr/bin/env bash
# Usage: scripts/arm64/check-vendor.sh [DEEPMIND_REPO [NOCOMPILER_REPO]]
# Read the pinned Git objects even if a checkout has local changes.
set -euo pipefail
export GIT_NO_REPLACE_OBJECTS=1

COMMIT=8c8d371f1962ac73435c8eb148678991f5c3470d
NC_COMMIT=4078eed16e2512f731f5d5048e35a677c9aaf28e
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
up=${1:-}
nc=${2:-}

if [[ -z "$up" ]]; then
  up="$tmp/deepmind"
  git init -q "$up"
  git -C "$up" fetch -q --depth 1 https://github.com/google-deepmind/code-verification.git "$COMMIT"
fi
if [[ -z "$nc" ]]; then
  nc="$root"
  if ! git -C "$nc" cat-file -e "$NC_COMMIT^{commit}" 2>/dev/null; then
    nc="$tmp/nocompiler"
    git init -q "$nc"
    git -C "$nc" fetch -q --depth 1 https://github.com/nocompiler-dev/NoCompiler.git "$NC_COMMIT"
  fi
fi

model=lean/isa/aarch64/Arm64
git -C "$nc" archive "$NC_COMMIT" "$model" | tar -x -C "$tmp"
diff -qr "$tmp/$model" "$root/$model"

# The two blob IDs fix the exact before and after contents of each edited file.
check() {
  local file="Trusted/ISA/$1.lean" before after
  before=$(git -C "$up" rev-parse --verify "$COMMIT:arm64-semantics/Arm64/$file")
  after=$(git -C "$nc" rev-parse --verify "$NC_COMMIT:$model/$file")
  if [[ $# == 1 ]]; then
    if [[ "$before" != "$after" ]]; then
      echo "Unexpected difference in $file" >&2
      exit 1
    fi
    echo "$file matches both revisions"
  elif [[ "$before" == "$2" && "$after" == "$3" ]]; then
    echo "$file: $before -> $after"
  else
    echo "Unexpected change in $file: $before -> $after" >&2
    exit 1
  fi
}

check Syntax 12b942c91e91731a32612203ee37f6f59cc81a9e f41186c55bb642fdad53b5071d5077084a1ea6e2
check Decode c490457ab1007e1e7a159992004851eaf8e683bb 50377d96de7616a33795575b98452c0d3cee0609
check Eval d1d52e17b00606ee4a3a73855b410b23187b8914 1e7c9d80bd21821fbaf488a77ed446fbfadb2fc6
check Memory
check State
check Float
git -C "$up" cat-file blob "$COMMIT:arm64-semantics/LICENSE" > "$tmp/LICENSE"
cmp "$tmp/LICENSE" "$root/$model/LICENSE"
echo "$model matches NoCompiler $NC_COMMIT with the three changes from DeepMind $COMMIT"
