#!/bin/sh
# Checks the packages under pkg/ standing alone, as another project or a publish would see them:
# pkg/ copied by itself into a folder of its own, beside a workspace of its members on the root's
# pinned compiler, then locked, checked, tested and linted. The gate runs it after the root's.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
tree=$(mktemp -d)
trap 'rm -rf "$tree"' EXIT
mkdir "$tree/pkg"
for p in "$root"/pkg/*/; do
    mkdir "$tree/pkg/$(basename "$p")"
    cp "$p"*.blood "$tree/pkg/$(basename "$p")"
done
toolchain=$(sed -n 's/.*toolchain: *"\([^"]*\)".*/\1/p' "$root/workspace.blood")
printf 'Workspace { members: ["pkg/*"], toolchain: "%s" }\n' "$toolchain" > "$tree/workspace.blood"
cd "$tree"
blood pkg lock >/dev/null
blood check
blood test
blood lint
