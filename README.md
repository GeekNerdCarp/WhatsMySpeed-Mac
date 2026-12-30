# WhatsMySpeed for Mac

An unofficial native Mac port of [WhatsMySpeed](https://github.com/theshubh77/WhatsMySpeed). It shows live download and
upload speeds in the menu bar, keeps usage history, and has a built-in speed test. Requires macOS 14 or later.

![WhatsMySpeed settings window](assets/screenshot.png)

## Install

1. Download **WhatsMySpeed.dmg** from the [latest release](https://github.com/GeekNerdCarp/WhatsMySpeed-Mac/releases/latest).
2. Open it and drag WhatsMySpeed to Applications.
3. Open WhatsMySpeed. The speeds appear in the menu bar; click them for options.

The app is signed and notarized by Apple. To update, download the newer version and replace the old one.

## Privacy

Usage history stays on your Mac. The app contacts a server, speed.cloudflare.com, only when you run a speed test.
A test can use 2 GB or more on a fast connection.

## Differences from the Windows app

- The meter lives in the menu bar. Hold Command and drag to move it.
- Automatic mode counts physical connections only, so VPN traffic is not counted twice. A VPN can still be picked.
- Ping leaves out the time Cloudflare spends producing each reply, so it reads lower than on Windows.
- Not included: value animations, custom fonts, spacing, opacity and pill styles, custom hex colors, usage tooltips
  beyond the current speed, and update checks.

Settings and history are in `~/Library/Application Support/WhatsMySpeed/`.

## Build from source

Needs Xcode.

```bash
./build.sh   # creates build/WhatsMySpeed.app
swift test
```

`LIVE_SPEED_TEST=1 swift test --filter testLiveSpeedTest` runs a real speed test. `release.sh` makes the notarized DMG.

## Credits

- Original app by [Shubham Bhamare](https://github.com/theshubh77/WhatsMySpeed), MIT License. This port is not affiliated with it.
- Icon based on `andrsrxn:wifi-in-out` by [Andrés Raxón](https://github.com/andrsrxn/icons), MIT License.

Released under the [MIT License](LICENSE).
