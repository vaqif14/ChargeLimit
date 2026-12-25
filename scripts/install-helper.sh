#!/bin/zsh -f
# Installs the root helper for the 60% and 70% limits. Run with sudo.
set -euo pipefail
PATH=/usr/bin:/bin:/usr/sbin:/sbin; umask 022
label=local.chargelimit.helper
source_bin="${0:A:h}/../dist/ChargeLimit.app/Contents/Helpers/ChargeLimitHelper"
bin=/Library/PrivilegedHelperTools/$label
plist=/Library/LaunchDaemons/$label.plist
data="/Library/Application Support/ChargeLimit"

[[ $EUID -eq 0 && ${SUDO_UID:-0} -ne 0 ]] || { print -u2 "sudo ilə işlət"; exit 1 }
# Checked in a folder only root can open, so that nothing can change between the check and the install.
stage=$(mktemp -d /private/var/root/chargelimit.XXXXXX)
trap 'rm -rf "$stage"' EXIT
cp -P "$source_bin" "$stage/helper"
[[ -f $stage/helper && ! -L $stage/helper ]] || { print -u2 "Helper adi fayl deyil, heç nə dəyişmədi"; exit 1 }
chown root:wheel "$stage/helper"; chmod 755 "$stage/helper"
codesign --verify --strict -R="identifier \"$label\"" "$stage/helper"

launchctl bootout system/$label 2>/dev/null || true
install -d -o root -g wheel -m 755 /Library/PrivilegedHelperTools "$data"
install -o root -g wheel -m 755 "$stage/helper" "$bin"
# Only this file belongs to the user; its folder stays root-owned.
[[ -e "$data/target" ]] || print -n 000 > "$data/target"
chown "$SUDO_UID":wheel "$data/target"
chmod 644 "$data/target"
cat > "$plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>$bin</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
</dict></plist>
P
chown root:wheel "$plist"
chmod 644 "$plist"
launchctl bootstrap system "$plist"
sleep 1
launchctl print system/$label | grep -m1 'state ='
"$bin" --check
