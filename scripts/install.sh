#!/bin/sh
# Install the LED daemon as a LaunchDaemon. Run through `make install` (needs sudo).
set -e
BIN="${1:?usage: install.sh <path-to-ledctl>}"
LABEL=com.claude.magsafe-led
PLIST=/Library/LaunchDaemons/$LABEL.plist

mkdir -p /usr/local/libexec
install -m 755 -o root -g wheel "$BIN" /usr/local/libexec/claude-ledctl
cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$LABEL</string>
<key>ProgramArguments</key><array>
<string>/usr/local/libexec/claude-ledctl</string><string>daemon</string><string>/private/tmp/claude-led</string>
</array>
<key>RunAtLoad</key><true/><key>KeepAlive</key><true/>
</dict></plist>
PL
chown root:wheel "$PLIST"
launchctl bootout system/$LABEL 2>/dev/null || true
launchctl bootstrap system "$PLIST"
echo "Daemon installed. Next: make hooks"
