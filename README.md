# ChargeLimit

Adds a charge limit slider to the macOS Battery menu, below Energy Mode. It has no icon of its own. Not connected with Apple.

> [!WARNING]
> ChargeLimit uses interfaces that Apple does not document: the private `PowerUI` framework, a private system symbol and, for limits below 80%, the `CHIE` key of the power controller (SMC). A macOS update can break them. The 60% and 70% limits need a helper that runs as root and disconnects the power adapter in software. Use it at your own risk.

Tested on one Mac only: Apple silicon, macOS 27.2. Some messages are in Azerbaijani.

## How it works
macOS does not let other programs add rows to its Battery menu. When the menu opens, ChargeLimit shows a panel over it with the same rows and the slider. A click on one of Apple's rows is passed on to the real menu through Accessibility.

- **80, 85 and 100%:** macOS keeps the limit, also when ChargeLimit is not running.
- **60 and 70%:** macOS refuses these. The root helper disconnects the adapter at the limit and connects it again 5% lower. The Mac runs on its battery in between, so the battery keeps charging and discharging. While the Mac sleeps or its lid is closed the adapter stays connected, and the battery can charge to 80%.

## Requirements
- Apple silicon and macOS 26.4 or later.
- Xcode, to build it.
- Accessibility permission, to find the menu and press its rows.

## Install

    scripts/build.sh                      # dist/ChargeLimit.app
    sudo scripts/install-app.sh           # installs it as a part of the system, not in the Apps list
    sudo scripts/install-helper.sh        # only for 60% and 70%

macOS asks for the Accessibility permission at the first start, and again after each new build.

To remove it:

    sudo scripts/uninstall-helper.sh      # connects the adapter and removes the helper
    sudo scripts/uninstall-app.sh         # removes the app; a limit of 80% or more stays set in macOS

You can also open `dist/ChargeLimit.app` directly. Right-click the panel to start it at login or to quit.

## Commands

    ChargeLimit.app/Contents/MacOS/ChargeLimit --status | --set 80 | --pause

Tests: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`

## Security
- The helper reads one thing from the user: `/Library/Application Support/ChargeLimit/target`, in a folder that belongs to root. Anything except `060` and `070` means "off", and links are refused. It changes only the `CHIE` key, to `00` or `08`.
- It connects the adapter again when it is stopped and before sleep.
- `install-app.sh` and `install-helper.sh` install what was built in this folder. They cannot tell whether another program running as you changed the build, so run them right after building.

## License
MIT, see [LICENSE](LICENSE).
