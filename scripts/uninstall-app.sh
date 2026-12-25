#!/bin/zsh -f
# Removes the copy that install-app.sh installed. The limit and the root helper stay. Run with sudo.
set -euo pipefail
PATH=/usr/bin:/bin:/usr/sbin:/sbin; umask 022
[[ $EUID -eq 0 && ${SUDO_UID:-0} -ne 0 ]] || { print -u2 "sudo ilə işlət"; exit 1 }
launchctl bootout gui/$SUDO_UID/local.chargelimit 2>/dev/null || true
rm -f /Library/LaunchAgents/local.chargelimit.plist
rm -rf "/Library/Application Support/ChargeLimit/ChargeLimit.app"
print "ChargeLimit silindi. Limit olduğu kimi qalır."
