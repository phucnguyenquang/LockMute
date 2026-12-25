#!/bin/zsh
set -eu
app=/Applications/LockMute.app
bin="$app/Contents/MacOS/LockMute"
dir="$HOME/Library/Application Support/LockMute"
[[ -x "$bin" && ! -L "$app" && ! -L "$dir" ]] || exit 1
[[ "$("$bin" status)" == *'locked Optional(false)'* ]] || { echo "Unlock before removing LockMute."; exit 1; }
if lsof -t "$dir/instance" >/dev/null 2>&1; then
    echo "Quit LockMute from its panel, then run this script again."
    exit 1
fi
"$bin" unregister
for i in {1..30}; do
    if ! launchctl print "gui/$UID/local.lockmute.agent.v4" >/dev/null 2>&1; then break; fi
    sleep 0.2
done
if launchctl print "gui/$UID/local.lockmute.agent.v4" >/dev/null 2>&1; then
    echo "Agent still registered. Stopping uninstall."
    exit 1
fi
"$bin" restore || { echo "Reconnect missing outputs and retry. App and journal retained."; exit 1; }
trash "$app"
