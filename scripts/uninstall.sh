#!/bin/sh
# Remove the LED daemon (the LED returns to macOS control). Run through `make uninstall`.
launchctl bootout system/com.claude.magsafe-led 2>/dev/null || true
rm -f /Library/LaunchDaemons/com.claude.magsafe-led.plist /usr/local/libexec/claude-ledctl
rm -rf /private/tmp/claude-led
echo "Daemon removed."
