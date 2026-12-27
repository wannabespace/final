#!/bin/sh
# Checks the packages under pkg/ standing alone, as another project or a publish would see them:
# pkg/ copied by itself into a folder of its own, beside a workspace of its members on the root's
# pinned compiler, then locked, checked, tested and linted. Then the kit standing on them as a new
# app copies it (kit/README.md): kit/ in an app of its own namespace, whose main is the README's
# example, checked with the kit's tests run. The gate runs it after the root's.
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
mkdir -p "$tree/demo/kit"
for f in "$root"/kit/*.blood; do sed 's/^namespace final$/namespace myapp/' "$f" > "$tree/demo/kit/$(basename "$f")"; done
sed -n '/^```blood$/,/^```$/p' "$root/kit/README.md" | sed '1d;$d' > "$tree/demo/main.blood"
cat > "$tree/demo/package.blood" <<'EOF'
Package {
    name: "myapp"
    entry: "myapp.main"
    deps: [Dep { name: "flow" }, Dep { name: "edit" }, Dep { name: "prim" }, Dep { name: "rx" }, Dep { name: "route" }, Dep { name: "probe" }, Dep { name: "snap" }, Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }, Dep { name: "ui.app", source: .Blood, allow_ffi: true }, Dep { name: "motion", source: .Blood }]
}
EOF
printf 'Workspace { members: ["demo", "pkg/*"], toolchain: "%s" }\n' "$toolchain" > workspace.blood
blood pkg lock >/dev/null
blood check
blood test demo
