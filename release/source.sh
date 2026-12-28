#!/bin/sh
# Final's public copy (github.com/wannabespace/final-source): the code of one commit to read, with no history.
#   sh release/source.sh <commit> <an empty or earlier clone of it>
# It leaves out what is not Final's to show or does nothing there, and stops when a word that is
# the owner's own is in what is left. It commits; the push is by hand.
set -eu
ref=$1; to=$2; root=$(git rev-parse --show-toplevel)
version=$(git -C "$root" show "$ref:package.blood" | sed -n 's/.*version: "\([^"]*\)".*/\1/p' | head -1)
find "$to" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
git -C "$root" archive "$ref" | tar -x -C "$to"
cd "$to"
rm -rf docs/toolkit .github/workflows .github/give-files.sh marrow release/source.sh
find .claude/skills -mindepth 1 -maxdepth 1 ! -name final-ui -exec rm -rf {} +
{
  printf '> This is the source of Final %s, to read. It is a copy without history, renewed with each version: issues and\n' "$version"
  printf '> pull requests are not taken here, and it does not build alone, since the packages it stands on are private.\n\n'
  cat README.md
} > README.new && mv README.new README.md
if grep -rnIE '[A-Za-z0-9._%+-]+@(gmail|icloud|outlook|novapay)\.|/Users/letstri|bx_qwnxxzqh|bx_hhrthc9a|gh[pousr]_[A-Za-z0-9]{30}|github_pat_|sk_(live|test)_[A-Za-z0-9]{8}|sk-ant-api|BEGIN [A-Z ]*PRIVATE KEY|phc_[A-Za-z0-9]{20}' . --exclude-dir=.git; then
  echo "source: words that must not be public, above" >&2; exit 1
fi
git add -A
git -c user.name="Wannabe Space" -c user.email="noreply@github.com" commit -q -m "Final $version" && git log -1 --format='%h %an <%ae> %s'
