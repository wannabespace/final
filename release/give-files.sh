#!/bin/sh
# What the workflow of a Blood app does at the end of a run that MarrowKit Cloud started: it gives
# the build's files, by GitHub's own word for the run and with no secret. docs/SERVICE.md, 1.3.
#
#   permissions: { contents: read, id-token: write }
#   if: ${{ inputs.upload != '' }}
#   env: { UPLOAD: '${{ inputs.upload }}', BUILD: '${{ inputs.build }}' }
#   run: sh give-files.sh dist
#
# It needs curl, jq and shasum, which GitHub's macOS and Linux machines have. No token is ever among
# a program's words, where the list of processes would show it.
set -eu
cd "$1"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
umask 077

quietly() { curl -fsS --retry 5 --retry-all-errors --max-time 600 "$@"; }

printf 'authorization: Bearer %s' "$ACTIONS_ID_TOKEN_REQUEST_TOKEN" > "$work/github"
quietly -H "@$work/github" "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=${UPLOAD%/api}" |
  jq --arg build "$BUILD" '{build: $build, token: .value}' > "$work/run"
printf 'authorization: Bearer %s' "$(quietly --json "@$work/run" "$UPLOAD/v1/oidc" | jq -r .token)" > "$work/build"

: > "$work/files"
for file in *.zip *.dmg *.json *.json.sig SHA256SUMS.txt; do
  [ -f "$file" ] || continue
  hash=$(shasum -a 256 < "$file" | cut -d ' ' -f 1)
  size=$(wc -c < "$file" | tr -d ' ')
  jq -n --arg name "$file" --arg sha256 "$hash" --argjson size "$size" '
    {name: $name, sha256: $sha256, size: $size}
    + if $name == "SHA256SUMS.txt" then {} else {target: {arch: "arm64", platform: "mac"}} end' > "$work/ask"
  # The address is the store's: it is given the headers that came with it, and never our token.
  quietly -H "@$work/build" --json "@$work/ask" "$UPLOAD/v1/builds/$BUILD/uploads" > "$work/place"
  jq -r '.headers | to_entries[] | "\(.key): \(.value)"' "$work/place" > "$work/headers"
  quietly -o /dev/null -H "@$work/headers" -T "$file" "$(jq -r .url "$work/place")"
  jq -c '{name, sha256}' "$work/ask" >> "$work/files"
  echo "gave $file"
done
jq -s '{files: .}' "$work/files" > "$work/all"
quietly -H "@$work/build" --json "@$work/all" "$UPLOAD/v1/builds/$BUILD/complete"
