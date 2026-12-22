#!/bin/bash
# Builds Espresso, copies it to /Applications and links the `espresso` command
# into ~/.local/bin. Pass --native for a quicker build for this Mac alone.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="/Applications/Espresso.app"
LINK="$HOME/.local/bin/espresso"

if [[ -e "$DEST" && "$(defaults read "$DEST/Contents/Info" CFBundleIdentifier 2>/dev/null)" != com.marlonocsan.Espresso ]]; then
    echo "$DEST is a different app, so nothing was installed." >&2; exit 1
fi
if [[ -e "$LINK" && ! -L "$LINK" ]]; then
    echo "$LINK already exists and isn't a link, so nothing was installed." >&2; exit 1
fi

scripts/make-app.sh "$@"
if pkill -TERM -f "/Espresso.app/Contents/MacOS/Espresso$"; then sleep 1; fi # quits cleanly
rm -rf "$DEST"
mv build/Espresso.app "$DEST" # moved, so Spotlight doesn't offer a second copy
mkdir -p "$(dirname "$LINK")"
ln -sfn "$DEST/Contents/Helpers/espresso" "$LINK"
open "$DEST"
echo "Installed $DEST and $LINK"
