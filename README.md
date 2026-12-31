# WhatsMySpeed for Mac

An unofficial native Mac port of [WhatsMySpeed](https://github.com/theshubh77/WhatsMySpeed). It shows live download and
upload speeds in the menu bar, keeps usage history, and has a built-in speed test. Requires macOS 14 or later.

![WhatsMySpeed settings window](assets/screenshot.png)

## Install

1. Download **WhatsMySpeed.dmg** from the [latest release](https://github.com/GeekNerdCarp/WhatsMySpeed-Mac/releases/latest).
2. Open it and drag WhatsMySpeed to Applications.
3. Open WhatsMySpeed. The speeds appear in the menu bar; click them for options.

The app is signed and notarized by Apple. It checks for updates once a day and can install them for you.
Version 1.0.0 did not have this, so replace it by hand once.

## Privacy

Usage history stays on your Mac. The app contacts speed.cloudflare.com when you run a speed test, and GitHub to
check for updates, which you can turn off in Settings.
Choose how long a test runs in Settings. On a fast connection a Quick test can use 2 GB or more, Standard 3.5 GB
and Extended 7 GB.

## Differences from the Windows app

- The meter lives in the menu bar. Hold Command and drag to move it.
- Automatic mode counts physical connections only, so VPN traffic is not counted twice. A VPN can still be picked.
- Ping leaves out the time Cloudflare spends producing each reply, so it reads lower than on Windows.
- Not included: value animations, custom fonts, spacing, opacity and pill styles, custom hex colors, and usage
  tooltips beyond the current speed.

Settings and history are in `~/Library/Application Support/WhatsMySpeed/`.

## Build from source

Needs Xcode.

```bash
./build.sh   # creates build/WhatsMySpeed.app
swift test
```

`LIVE_SPEED_TEST=1 swift test --filter testLiveSpeedTest` runs a real speed test. `release.sh` makes the notarized release files.

## Credits

- Original app by [Shubham Bhamare](https://github.com/theshubh77/WhatsMySpeed), MIT License. This port is not affiliated with it.
- Updates use [Sparkle](https://sparkle-project.org), MIT License.
- Icon based on `andrsrxn:wifi-in-out` by [Andrés Raxón](https://github.com/andrsrxn/icons), MIT License.
- Fonts in the speed test themes: SIL Open Font License, see [FONT-LICENSES.txt](Themes/FONT-LICENSES.txt).

Released under the [MIT License](LICENSE).
