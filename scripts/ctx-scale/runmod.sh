#!/bin/bash
# Build the generated modules one at a time to measure each Lean process.
set -euo pipefail
dir=$(realpath "$1")
count=$2
cd "$(dirname "$0")/../../lean"
lake build Tests.Rel.CtxScale.Toy
prefix=$(lake env lean --print-prefix)
lib=$(lake env printenv LEAN_PATH)
cd "$dir"
mkdir -p out/Big
export LEAN_PATH="$lib:$dir/out"
: > log.txt
build_module() {
    /usr/bin/time -f "$1 maxrss_kb=%M elapsed=%e" "$prefix/bin/lean" --root=. \
        -o "out/Big/$1.olean" "Big/$1.lean" >> log.txt 2>&1 || {
        echo "FAIL $1" >> log.txt
        exit 1
    }
}
for ((j = 0; j < count; j++)); do build_module "Seg$j"; done
build_module Table
for ((j = 0; j < count; j++)); do build_module "Chk$j"; done
build_module Final
echo DONE >> log.txt
