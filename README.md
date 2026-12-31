<p align="center">
  <img src="assets/logo.svg" alt="WhatsMySpeed logo" width="88">
</p>

<h1 align="center">WhatsMySpeed for Mac</h1>

<p align="center">
  Live internet speeds in your menu bar, usage history, and a speed test with eight illustrated themes.
</p>

<p align="center">
  <a href="https://github.com/GeekNerdCarp/WhatsMySpeed-Mac/releases/latest"><img src="https://img.shields.io/github/v/release/GeekNerdCarp/WhatsMySpeed-Mac" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%20or%20later-black?logo=apple" alt="macOS 14 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="MIT License"></a>
</p>

> [!IMPORTANT]
> **This app is based on [WhatsMySpeed for Windows](https://github.com/theshubh77/WhatsMySpeed), created and maintained by
> [Shubham Bhamare](https://github.com/theshubh77).** The idea, the name and the core features come
> from that project. This is an unofficial Mac version, not affiliated with or endorsed by the original.
> **On Windows? Use [the original](https://github.com/theshubh77/WhatsMySpeed).** If you like this app, please give it a star too.

<p align="center">
  <img src="assets/themes/aluminum.webp" alt="A finished speed test in the Aluminum theme" width="560">
</p>

## Contents

- [Install](#install)
- [Features](#features)
- [Themes](#themes)
- [Menu bar styles](#menu-bar-styles)
- [Speed test services](#speed-test-services)
- [Privacy](#privacy)
- [Differences from the Windows app](#differences-from-the-windows-app)
- [Build from source](#build-from-source)
- [Credits](#credits)

## Install

1. Download **WhatsMySpeed.dmg** from the [latest release](https://github.com/GeekNerdCarp/WhatsMySpeed-Mac/releases/latest).
2. Open it and drag WhatsMySpeed to Applications.
3. Open WhatsMySpeed. Your speeds appear in the menu bar; click them for options.

It needs macOS 14 or later and is built for both Apple silicon and Intel Macs. The app is signed and notarized by Apple.
It checks for updates once a day and can install them for you. Version 1.0.0 couldn't, so replace that one by hand.

WhatsMySpeed has no Dock icon. If you can't find it, look in the menu bar. Hold Command and drag to move it.

## Features

**In the menu bar**

- Live download and upload speeds, refreshed every 1, 2, 3 or 5 seconds
- Bytes (MB/s) or bits (Mbps), with a fixed or automatic scale and your choice of decimals
- Five styles, from plain text to dashboard gauges
- Watch all connections, or only one, such as Wi-Fi, Ethernet or a VPN

**Speed test**

- Ping, jitter, download and upload, with the lowest and peak speeds saved for each test
- Four test services, with automatic backups when one is busy
- Pick a city to test against, or let the app choose
- Three lengths: Quick, Standard and Extended

**History**

- Data used by hour and by day, and your last 50 speed tests
- Pause recording or clear everything at any time

**The rest**

- Eight themes that cover the whole window, plus a standard Mac window with light and dark modes
- Optionally opens at login
- Free and open source, with no ads and no tracking

## Themes

Choose one under **Theme** in Settings or the menu. The speed test, History, Settings and About all match. The pictures
show sample numbers.

| | |
|:---:|:---:|
| <img src="assets/themes/rose-window.webp" alt="Rose Window theme: a cathedral with a stained glass window" width="400"><br>**Rose Window** | <img src="assets/themes/supercell.webp" alt="Supercell theme: a tornado over farmland with highway signs" width="400"><br>**Supercell** |
| <img src="assets/themes/one-bit.webp" alt="One Bit theme: a black and white screen on an early desktop computer" width="400"><br>**One Bit** | <img src="assets/themes/aluminum.webp" alt="Aluminum theme: two floating metal discs on black" width="400"><br>**Aluminum** |
| <img src="assets/themes/test-bench.webp" alt="Test Bench theme: an oscilloscope with digital readouts" width="400"><br>**Test Bench** | <img src="assets/themes/clear-shell.webp" alt="Clear Shell theme: a see-through orange gadget with an LCD" width="400"><br>**Clear Shell** |
| <img src="assets/themes/silicon.webp" alt="Silicon theme: a close view of a computer chip" width="400"><br>**Silicon** | <img src="assets/themes/fiber.webp" alt="Fiber theme: strands of light fanning out" width="400"><br>**Fiber** |

History and Settings follow the theme too:

| | |
|:---:|:---:|
| <img src="assets/themes/supercell-history.webp" alt="History in the Supercell theme" width="400"><br>History in Supercell | <img src="assets/themes/silicon-settings.webp" alt="Settings in the Silicon theme" width="400"><br>Settings in Silicon |

Want to make your own? [Themes/README.md](Themes/README.md) explains how a theme talks to the app.

## Menu bar styles

Plain Text is the default. The others are under **Menu Bar Style** in the menu, or **Style** in Settings. Each is shown
here on a light and a dark menu bar.

| Style | |
|:---|:---|
| **Dash Gauges** | <img src="assets/menu-bar/dash-gauges.png" alt="Two small dials beside the speeds" width="398"> |
| **Trace** | <img src="assets/menu-bar/trace.png" alt="A moving line graph beside the speeds" width="398"> |
| **Pocket LCD** | <img src="assets/menu-bar/pocket-lcd.png" alt="Speeds on a calculator-style display" width="398"> |
| **Salt Flats Racer** | <img src="assets/menu-bar/salt-flats-racer.png" alt="A race car moving along a scale beside the speeds" width="398"> |

## Speed test services

**Automatic** starts with Cloudflare. If that fails, it tries Apple, then LibreSpeed. You can also choose one yourself.

| Service | Where it tests | Good to know |
|:---|:---|:---|
| **Cloudflare** | Cloudflare chooses the location | Can limit requests after many tests |
| **Apple** | Apple chooses the location | Uses the network test built into macOS |
| **[LibreSpeed](https://librespeed.org)** | The fastest to answer, or a city you pick | Public servers run by volunteers, so tests stop at 15 seconds each way |
| **[M-Lab](https://www.measurementlab.net)** | The nearest, or a city you pick | **Publishes your IP address with each result.** Uses one connection, so it reads low on fast lines |

### Choosing a city

Pick one under **Speed Test server** in Settings, or **Speed Test Server** in the menu. This also selects its service.

- **M-Lab:** Columbus, Indianapolis, Chicago
- **LibreSpeed, United States:** Atlanta, Chicago, Denver, Detroit, Grand Rapids, Las Vegas, Los Angeles, New York
- **LibreSpeed, Europe:** Amsterdam, Argalasti, Belgrade, Frankfurt, Helsinki, London, Novi Sad, Poznan, Prague, Rome
- **LibreSpeed, Asia:** Tokyo

If a city's server is down, the test says so instead of quietly using another. The nearest city on the map isn't always
the nearest on your provider's network, so try a few and compare the ping.

### Test length and data use

A faster connection uses more data. These are rough amounts for a fast one:

| Length | Each way | Data |
|:---|:---|:---|
| Quick | 8 seconds | 2 GB or more |
| Standard | 15 seconds | 3.5 GB or more |
| Extended | 30 seconds | 7 GB or more |

M-Lab tests always last 10 seconds each way. **Be careful on a metered connection or phone hotspot.**

## Privacy

- **Your history stays on your Mac.** There are no accounts, ads or analytics.
- **Speed tests** contact the service that runs them, only when you start one. Like any website, it can see your IP
  address.
- **M-Lab publishes every result with your IP address.** The app asks before the first M-Lab test. Once you agree,
  Automatic can also use it as a last resort.
- **Updates** are checked on GitHub once a day. You can turn this off in Settings.

Settings and history are saved in `~/Library/Application Support/WhatsMySpeed/`.

## Differences from the Windows app

This is a rewrite in Swift, not the Windows app running on a Mac, so the two aren't identical.

**Added in this version:** the illustrated themes, the menu bar styles, the backup test services, city choice, test
lengths, and the lowest and peak speeds.

**Works differently**

- The speeds are in the menu bar instead of the taskbar.
- Automatic mode counts physical connections only, so VPN traffic isn't counted twice. You can still pick a VPN.
- Ping leaves out the time Cloudflare spends preparing each reply, so it reads lower than on Windows.

**Not included:** value animations, custom fonts, spacing, opacity and pill styles, custom hex colors, and usage tooltips
beyond the current speed. If you want those, the [Windows app](https://github.com/theshubh77/WhatsMySpeed) has them.

## Build from source

You need Xcode.

```bash
git clone https://github.com/GeekNerdCarp/WhatsMySpeed-Mac.git
cd WhatsMySpeed-Mac
./build.sh   # creates build/WhatsMySpeed.app
swift test
```

To run a real speed test from the command line, which uses real data:

```bash
LIVE_SPEED_TEST=1 swift test --filter testLiveSpeedTest
```

<details>
<summary>Project structure</summary>

```text
Sources/WhatsMySpeed/       The app: menu bar, windows, settings and updates
Sources/WhatsMySpeedCore/   Speed monitoring, speed tests, history and saved settings
Sources/CNetCounters/       Reads the Mac's network counters
Themes/                     One page per theme, plus the shared History, Settings and About
Tests/                      Unit tests
build.sh                    Builds the app
release.sh                  Builds the signed, notarized release files
```

</details>

Found a problem in the Mac version? [Open an issue here](https://github.com/GeekNerdCarp/WhatsMySpeed-Mac/issues), not on
the original project.

## Credits

### The original WhatsMySpeed

**[WhatsMySpeed](https://github.com/theshubh77/WhatsMySpeed) was created by [Shubham Bhamare](https://github.com/theshubh77)**
who also maintains it. This Mac version exists because the original was released as open source. Its live
speed meter, usage history, speed test and settings are ported from that project, which is used under the
[MIT License](https://github.com/theshubh77/WhatsMySpeed/blob/main/LICENSE). The original copyright notice is kept in
[LICENSE](LICENSE).

- Get the original for Windows: [GitHub](https://github.com/theshubh77/WhatsMySpeed) or the
  [Microsoft Store](https://apps.microsoft.com/store/detail/9NJJNDC6VC3Q)

### Also used

- App icon based on `andrsrxn:wifi-in-out` by [Andrés Raxón](https://github.com/andrsrxn/icons), MIT License
- Updates by [Sparkle](https://sparkle-project.org), MIT License
- Theme fonts under the SIL Open Font License; see [FONT-LICENSES.txt](Themes/FONT-LICENSES.txt)
- Speed tests by [Cloudflare](https://speed.cloudflare.com), Apple, [LibreSpeed](https://librespeed.org) and
  [M-Lab](https://www.measurementlab.net), none of which are affiliated with this app

## License

[MIT](LICENSE), the same as the original.
