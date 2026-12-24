#!/bin/sh
# Makes Final.app, its zip and its DMG in dist/ from this checkout, and prints what it made.
#
#   release/build.sh                                   signed ad hoc: runs on this Mac and, after
#                                                      Gatekeeper's warning, on a tester's
#   release/build.sh "Developer ID Application: …" PROFILE
#                                                      signed with that identity, notarized with the
#                                                      notarytool keychain profile PROFILE, stapled
#
# The version is package.blood's, the build number the count of commits. The Linux servers in
# servers/ are built again (headless/build.sh) when any of their sources is newer; REUSE_SERVERS=1
# takes the ones there as they are. Apple silicon only.
set -eu
BUNDLE_ID=com.wannabespace.final

die() { echo "release/build.sh: $*" >&2; exit 1; }
identity=${1:-}
profile=${2:-}
[ -n "$identity" ] && [ -z "$profile" ] && die "an identity needs a notarytool keychain profile too"
[ -z "$identity" ] && [ -n "$profile" ] && die "a notarytool profile needs an identity too"
[ "$(uname -m)" = arm64 ] || die "Final is built on and for Apple silicon"
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
export PATH="$HOME/.blood/bin:$PATH"
command -v blood >/dev/null || die "no blood (see install.sh)"

version=$(sed -n 's/^ *version: "\(.*\)"$/\1/p' package.blood | head -1)
build=$(git rev-list --count HEAD)
[ -n "$version" ] || die "no version in package.blood"
dist=$root/dist
app=$dist/Final.app
mkdir -p "$dist"

echo "== Final $version ($build)"
blood build --release --lto full --symbols -o "$dist/final"

# The Linux servers the app puts on other machines.
inputs="chat.blood claude.blood rpc.blood memory.blood procs.blood server.blood agent.blood attach.blood remote.blood vision.blood lib/editor.blood headless/main.blood headless/package.blood headless/vision.c headless/build.sh"
stale=
for arch in arm64 x86_64; do
    f=servers/final-linux-$arch
    if [ ! -f "$f" ]; then stale=1; continue; fi
    for i in $inputs; do [ "$i" -nt "$f" ] && stale=1; done
done
if [ -n "$stale" ]; then
    if [ "${REUSE_SERVERS:-}" = 1 ]; then
        [ -f servers/final-linux-arm64 ] && [ -f servers/final-linux-x86_64 ] || die "REUSE_SERVERS=1, but servers/ lacks a Linux server"
        echo "== reusing servers/ (older than their sources)"
    else
        echo "== building the Linux servers"
        headless/build.sh || die "the Linux servers did not build (above: usually the OrbStack machines final-build-arm64 and final-build-amd64 that headless/build.sh describes). REUSE_SERVERS=1 takes those in servers/ as they are."
    fi
fi

echo "== assembling $app"
rm -rf "$app" "$dist/Final.app.dSYM"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/assets" "$app/Contents/Resources/servers"
cp "$dist/final" "$app/Contents/MacOS/final"
strip -x "$app/Contents/MacOS/final" 2>/dev/null # its signature is made again below
mv "$dist/final.dSYM" "$dist/Final.app.dSYM"
cp -R assets/fonts "$app/Contents/Resources/assets/fonts"
cp assets/brand/Final.icns "$app/Contents/Resources/Final.icns"
cp servers/final-linux-arm64 servers/final-linux-x86_64 "$app/Contents/Resources/servers/"
cp THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"
minos=$(vtool -show-build "$app/Contents/MacOS/final" | awk '/minos/ { print $2; exit }')
cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
	<key>CFBundleName</key><string>Final</string>
	<key>CFBundleDisplayName</key><string>Final</string>
	<key>CFBundleExecutable</key><string>final</string>
	<key>CFBundleIconFile</key><string>Final</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleShortVersionString</key><string>$version</string>
	<key>CFBundleVersion</key><string>$build</string>
	<key>LSMinimumSystemVersion</key><string>$minos</string>
	<key>LSArchitecturePriority</key><array><string>arm64</string></array>
	<key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
	<key>NSHighResolutionCapable</key><true/>
	<key>NSMicrophoneUsageDescription</key><string>Final uses the microphone only while you dictate a message.</string>
	<key>NSSpeechRecognitionUsageDescription</key><string>Final turns what you dictate into the text of your message.</string>
</dict>
</plist>
EOF
plutil -lint -s "$app/Contents/Info.plist"

echo "== signing (${identity:-ad hoc})"
if [ -n "$identity" ]; then
    codesign --force --options runtime --timestamp --entitlements release/Final.entitlements --sign "$identity" "$app"
else
    codesign --force --options runtime --entitlements release/Final.entitlements --sign - "$app"
fi
codesign --verify --deep --strict "$app"

if [ -n "$identity" ]; then
    echo "== notarizing the app"
    ditto -c -k --keepParent "$app" "$dist/notarize.zip"
    xcrun notarytool submit "$dist/notarize.zip" --keychain-profile "$profile" --wait
    rm "$dist/notarize.zip"
    xcrun stapler staple "$app"
fi

zip=$dist/Final-$version.zip
dmg=$dist/Final-$version.dmg
rm -f "$zip" "$dmg"
ditto -c -k --keepParent "$app" "$zip"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R "$app" "$stage/"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname Final -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$dmg"
if [ -n "$identity" ]; then
    echo "== notarizing the DMG"
    codesign --force --timestamp --sign "$identity" "$dmg"
    xcrun notarytool submit "$dmg" --keychain-profile "$profile" --wait
    xcrun stapler staple "$dmg"
fi

cd "$dist"
shasum -a 256 "Final-$version.dmg" "Final-$version.zip" > SHA256SUMS.txt
echo "== made, in $dist"
du -sh Final.app Final.app.dSYM "Final-$version.dmg" "Final-$version.zip" | sed 's/^/   /'
sed 's/^/   /' SHA256SUMS.txt
