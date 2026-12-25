#!/bin/zsh -f
# Installs ChargeLimit as a part of the system instead of an app in /Applications. Run with sudo after build.sh.
# The app is owned by root, launchd starts it at login, and it is not in the Apps list. The copy in /Applications goes
# to the Trash. If the new copy does not start, everything is put back. The limit itself is not touched.
# -f above: sudo keeps HOME, so root would otherwise run the .zshenv of the user.
set -euo pipefail
PATH=/usr/bin:/bin:/usr/sbin:/sbin; umask 022
[[ $EUID -eq 0 && ${SUDO_UID:-0} -ne 0 ]] || { print -u2 "sudo ilə işlət"; exit 1 }
label=local.chargelimit
uid=$SUDO_UID; name=$(id -un $uid)
home=$(dscl . -read "/Users/$name" NFSHomeDirectory | sed 's/^NFSHomeDirectory: //')
[[ $(stat -f %u /dev/console) == $uid ]] || { print -u2 "$name ekranda deyil"; exit 1 }
source_app="${0:A:h}/../dist/ChargeLimit.app"
folder="/Library/Application Support/ChargeLimit"; app="$folder/ChargeLimit.app"
plist=/Library/LaunchAgents/$label.plist; old=/Applications/ChargeLimit.app
binary="$app/Contents/MacOS/ChargeLimit"

# Checked in a folder only root can open, so that nothing can change between the check and the install.
stage=$(mktemp -d /private/var/root/chargelimit.XXXXXX)
trap 'rm -rf "$stage"' EXIT
ditto --noextattr --noacl "$source_app" "$stage/ChargeLimit.app"
[[ -z $(find "$stage" ! -type f ! -type d) ]] || { print -u2 "Build-də link var, heç nə dəyişmədi"; exit 1 }
chown -R root:wheel "$stage"; chmod -R u=rwX,go=rX "$stage/ChargeLimit.app"
codesign --verify --strict "$stage/ChargeLimit.app"
[[ $(plutil -extract CFBundleIdentifier raw "$stage/ChargeLimit.app/Contents/Info.plist") == $label ]]
cat > "$stage/agent.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>$binary</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
<key>LimitLoadToSessionType</key><string>Aqua</string>
</dict></plist>
P
plutil -lint -s "$stage/agent.plist"

trashed=
undo() {
  trap 'rm -rf "$stage"' EXIT
  print -u2 "FAIL: alınmadı, əvvəlki vəziyyət qaytarılır."
  launchctl bootout gui/$uid/$label 2>/dev/null || true
  rm -f "$plist"; rm -rf "$app"
  if [[ -n $trashed ]]; then sudo -u "$name" mv -n "$trashed" "$old" || print -u2 "Köhnə nüsxə buradadır: $trashed"; fi
  if [[ -d $old ]]; then launchctl asuser $uid sudo -u "$name" open "$old" || true; fi
  exit 1
}
trap undo EXIT

launchctl bootout gui/$uid/$label 2>/dev/null || true
pkill -U $uid -f "^$old/Contents/MacOS/ChargeLimit" || true
install -d -o root -g wheel -m 755 "$folder"
rm -rf "$app"; ditto "$stage/ChargeLimit.app" "$app"
install -o root -g wheel -m 644 "$stage/agent.plist" "$plist"
if [[ -d $old ]]; then
  target="$home/.Trash/ChargeLimit $(date +%H.%M.%S).app"
  sudo -u "$name" mv -n "$old" "$target"      # as the user: root must not write into a folder the user controls
  [[ ! -e $old ]]; trashed=$target
fi
for i in {1..10}; do launchctl bootstrap gui/$uid "$plist" 2>/dev/null && break; sleep 0.5; done
sleep 4
pid=$(pgrep -U $uid -f "^$binary" | head -1)
sleep 2
[[ -n $pid && $(pgrep -U $uid -f "^$binary" | head -1) == $pid ]]     # still the same process: it did not crash
launchctl asuser $uid sudo -u "$name" "$binary" --status
trap 'rm -rf "$stage"' EXIT
print "PASS: ChargeLimit sistem hissəsi kimi işləyir, Apps qovluğunda yoxdur."
