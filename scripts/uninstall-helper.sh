#!/bin/zsh
# Reconnects the adapter and removes the root helper. Run with sudo.
set -euo pipefail
label=local.chargelimit.helper
[[ $EUID -eq 0 ]] || { print -u2 "sudo ilə işlət"; exit 1 }
launchctl bootout system/$label 2>/dev/null || true
/Library/PrivilegedHelperTools/$label --connect
rm -f /Library/PrivilegedHelperTools/$label /Library/LaunchDaemons/$label.plist "/Library/Application Support/ChargeLimit/target"
print "Helper silindi, adapter qoşuludur"
