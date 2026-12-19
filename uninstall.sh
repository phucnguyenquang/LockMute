#!/bin/zsh
set -eu
app="$HOME/Applications/LockMute.app"
bin="$app/Contents/MacOS/LockMute"
dir="$HOME/Library/Application Support/LockMute"
[[ -x "$bin" && ! -L "$app" && ! -L "$dir" ]] || exit 1
"$bin" unregister
for i in {1..30}; do
    if ! launchctl print "gui/$UID/local.lockmute.agent.v2" >/dev/null 2>&1; then break; fi
    sleep 0.2
done
if launchctl print "gui/$UID/local.lockmute.agent.v2" >/dev/null 2>&1; then
    echo "Agent still registered. Stopping uninstall."
    exit 1
fi
"$bin" restore || { echo "Reconnect missing outputs and retry. App and journal retained."; exit 1; }
trash=$(mktemp -d "$HOME/.Trash/LockMute.XXXXXX")
mv "$app" "$trash/"
rm -f "$dir/state.json" "$dir/instance"
rmdir "$dir" || echo "Additional files preserved."
