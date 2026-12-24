#!/bin/sh
# Archives Final for iOS and exports it for App Store Connect; with a team it signs, and with
# --validate or --upload it hands the build to App Store Connect (TestFlight).
#
#   ios/release.sh                         an unsigned archive for a generic iPhone: proves it builds for devices
#   ios/release.sh --team TEAMID           a signed archive and Final.ipa in ios/build/export
#   ios/release.sh --team TEAMID --validate [--api-key KEYID --api-issuer ISSUER]
#   ios/release.sh --team TEAMID --upload   [--api-key KEYID --api-issuer ISSUER]
#
# Signing is automatic (-allowProvisioningUpdates): Xcode's signed-in account makes the App ID,
# the certificate and the profile the first time. Validation and upload use an App Store Connect
# API key when given one (its .p8 in ~/.appstoreconnect/private_keys, named AuthKey_KEYID.p8),
# else Xcode's account (xcodebuild -exportArchive with destination upload). The version is
# package.blood's and the build number the count of commits, as the Mac app's (gen.swift).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
team="" validate=0 upload=0 key="" issuer=""
while [ $# -gt 0 ]; do
  case "$1" in
    --team) team=$2; shift 2 ;;
    --validate) validate=1; shift ;;
    --upload) upload=1; shift ;;
    --api-key) key=$2; shift 2 ;;
    --api-issuer) issuer=$2; shift 2 ;;
    *) echo "release.sh: unknown argument $1" >&2; exit 2 ;;
  esac
done
if [ -z "${DEVELOPER_DIR:-}" ]; then
  DEVELOPER_DIR=$(ls -d /Applications/Xcode*.app 2>/dev/null | sort | tail -1)/Contents/Developer
  export DEVELOPER_DIR
fi
if [ $((validate + upload)) -gt 0 ] && [ -z "$team" ]; then echo "release.sh: --validate and --upload need --team" >&2; exit 2; fi

build=$(git -C "$root" rev-list --count HEAD)
(cd "$root" && swift ios/gen.swift "$build")
(cd "$here" && xcodegen generate --spec project.yml --quiet)

archive=$here/build/Final.xcarchive
rm -rf "$here/build"
auth=""
[ -n "$key" ] && auth="-authenticationKeyPath $HOME/.appstoreconnect/private_keys/AuthKey_$key.p8 -authenticationKeyID $key -authenticationKeyIssuerID $issuer"
if [ -z "$team" ]; then
  xcodebuild archive -project "$here/Final.xcodeproj" -scheme Final -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" CODE_SIGNING_ALLOWED=NO -quiet
  echo "== unsigned archive: $archive (give --team to sign and export)"
  exit 0
fi
# shellcheck disable=SC2086
xcodebuild archive -project "$here/Final.xcodeproj" -scheme Final -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$archive" DEVELOPMENT_TEAM="$team" \
  -allowProvisioningUpdates $auth -quiet
options=$here/build/ExportOptions.plist
cp "$here/ExportOptions.plist" "$options"
/usr/libexec/PlistBuddy -c "Add :teamID string $team" "$options"
if [ $upload = 1 ] && [ -z "$key" ]; then
  # Xcode's own account uploads as it exports.
  /usr/libexec/PlistBuddy -c "Set :destination upload" "$options"
fi
# shellcheck disable=SC2086
xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$options" \
  -exportPath "$here/build/export" -allowProvisioningUpdates $auth -quiet
ipa=$here/build/export/Final.ipa
if [ $validate = 1 ]; then
  if [ -n "$key" ]; then xcrun altool --validate-app -f "$ipa" -t ios --apiKey "$key" --apiIssuer "$issuer"
  else echo "release.sh: --validate needs --api-key and --api-issuer (Xcode's account validates only in the Organizer)" >&2; exit 2; fi
fi
if [ $upload = 1 ] && [ -n "$key" ]; then xcrun altool --upload-app -f "$ipa" -t ios --apiKey "$key" --apiIssuer "$issuer"; fi
echo "== Final for iOS ($build): ${ipa}"
