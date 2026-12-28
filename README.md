# DialBar · ANTICATER VK-01 for macOS

An open-source alternative to the **ANTICATER VK-01 Mac driver**. Remap the volume knob's five gestures, switch profiles, and adjust RGB lighting from the macOS menu bar.

**Runs natively on Apple silicon (arm64).** No Rosetta 2 or Intel-only ANTICATER app required. Your knob keeps its existing firmware.

**[Download DialBar 1.1.1 for Mac (.dmg)](https://github.com/lincyin/anticater-vk01-macos/releases/download/v1.1.1/DialBar-1.1.1-arm64.dmg)** · [Install with Homebrew](#homebrew) · [User guide](docs/User-Guide.md) · [Release notes](https://github.com/lincyin/anticater-vk01-macos/releases/latest)

Requires **macOS 14 Sonoma or later**, an **Apple silicon Mac**, and a **Jieli VK-01** connected by USB for configuration. The download is locally signed and has **no Apple notarization**. See [first launch](#first-launch) before opening it.

<img src="docs/images/menu.png" width="373" height="435" alt="DialBar menu on macOS with seven ANTICATER VK-01 profiles, five gesture mappings and the indicator switch">

## Install

### Disk image

1. Download the DMG above, open it, and drag **DialBar** to **Applications**. Eject the disk image.
2. Open DialBar from Applications. Look for the **dial icon in the menu bar**. There is no Dock icon or main window.
3. Connect one VK-01 with a USB data cable. Click the dial icon and wait for **Connected**.

### First launch

The downloadable app has an ad hoc signature. It has no Developer ID signature or Apple notarization. Gatekeeper may block the first launch.

If you downloaded the release from this repository, trust its contents, and the only warning is that Apple cannot verify the developer, follow [Apple's instructions](https://support.apple.com/en-us/102445). After attempting to open the app, go to **System Settings → Privacy & Security → Open Anyway** if available. If macOS reports damage or malware, stop. Never disable Gatekeeper. You can also [build locally](#build-from-source).

### Homebrew

With [Homebrew](https://brew.sh/) and Apple's Command Line Tools installed, build the app locally from the tagged source. Review the [formula](https://github.com/lincyin/anticater-vk01-macos/blob/main/Formula/dialbar.rb) before installing.

```sh
brew tap lincyin/dialbar https://github.com/lincyin/anticater-vk01-macos.git
brew install --build-from-source lincyin/dialbar/dialbar
dialbar
```

The `dialbar` command opens Homebrew's copy. Quit any other copy first. To remove it, run `brew uninstall lincyin/dialbar/dialbar` and then `brew untap lincyin/dialbar`.

## Try it without changing your knob

Select **Music** while using **Everyday**. The preview shows three changes. Press switches between play and pause. Hold and turn left or right to skip tracks. Normal turns still control volume.

Select **Discard** to leave the knob unchanged, **Later** to keep editing, or **Write to Knob** to save. Wait for verification before unplugging. Once saved, the knob keeps its settings when you quit DialBar.

- **Seven profiles** cover everyday volume and display brightness, music, reading, web browsing, video editing, drawing, and presentations.
- **Custom controls** include media keys, a mouse click, keyboard shortcuts, and timed key sequences. Save your own profiles on the Mac.
- **Indicator settings** control power, color, and brightness independently of display brightness.
- **English and Simplified Chinese** follow the Mac's preferred languages automatically.

See the [gesture table](docs/User-Guide.md#gesture-reference), [backup instructions](docs/User-Guide.md#save-a-profile-or-restore-a-backup), and [troubleshooting guide](docs/User-Guide.md#troubleshooting).

## Compatibility

| Question | Answer |
| --- | --- |
| Which Macs? | Apple silicon, macOS 14 or later. The included app is arm64 only. |
| Which knob? | The Jieli Technology ANTICATER VK-01 with a matching USB configuration interface. Other revisions may differ. |
| Do I need a cable? | DialBar 1.1.1 reads and writes settings over USB. Bluetooth pairing alone does not make the app show **Connected**. |
| What about Bluetooth? | A separate, read-only Bluetooth LE test retrieved the same six configuration reports as USB on one unit. DialBar does not configure the knob over Bluetooth. Wireless writes and 2.4 GHz receivers remain untested. |
| Does it install a driver? | It uses the macOS HID interface directly. No kernel extension, background service, firmware update, or vendor installer is required. |

DialBar checks the manufacturer, USB IDs (`05AC:022C`), usage (`FF00:01`), descriptor, and 64-byte report sizes. It opens only the configuration interface and stops if multiple devices match.

## How settings are protected

Before a write, DialBar checks that the device and its settings still match the preview. It backs up the configuration, writes only changed slots, and verifies the five gesture reports plus the indicator report when available. It refuses to overwrite actions it cannot reproduce. A write failure triggers a recovery attempt on the same connection. A power loss can interrupt recovery.

Profiles and backups stay in `~/Library/Application Support/DialBar/`. They can contain shortcut sequences. Keep these files private. The app does not monitor global input, request Accessibility access, or contact a network service.

## Build from source

Use an Apple silicon Mac with a recent macOS SDK and Swift compiler. Apple's Command Line Tools or Xcode provide these. No paid Apple developer membership is required to build locally.

```sh
git clone https://github.com/lincyin/anticater-vk01-macos.git
cd anticater-vk01-macos
./build.sh
open dist/DialBar.app
```

The build creates an ad hoc signed app and a verified ZIP in `dist/`. In a synced folder, extract the ZIP to a local folder before running the app. Some sync services add Finder metadata after verification.

For the test suite, select Xcode with its macOS SDK. The first two commands use simulated data. The third reads a connected knob without changing its settings.

```sh
swift test
swift run DialBar --render-checks
dist/DialBar.app/Contents/MacOS/DialBar --check
```

For the optional [disk image packaging step](scripts/build-dmg.sh), install the two packaging dependencies into a virtual environment after running `./build.sh`.

```sh
python3 -m venv .build/dmg-env
.build/dmg-env/bin/python -m pip install ds-store==1.3.1 mac-alias==2.2.2
PATH="$PWD/.build/dmg-env/bin:$PATH" ./scripts/build-dmg.sh
```

## Contributing

[Report a compatibility issue](https://github.com/lincyin/anticater-vk01-macos/issues/new) with your macOS version, knob revision if known, connection type, and the exact symptom. Omit serial numbers, Bluetooth addresses, personal shortcuts, and backup files.

The [app](Sources/DialBar) uses AppKit and SwiftUI. [DialCore](Sources/DialCore) handles USB HID reports, profiles, and writes. Include a [simulated test](Tests/DialCoreTests) with protocol changes.

## License and credits

[MIT License](LICENSE) · Copyright © 2026 lincyin.

DialBar is an independent project, unaffiliated with ANTICATER. It includes no vendor software or artwork. Protocol behavior was cross-checked against physical device reports, static inspection of the vendor's Mac software, and [community notes on the Jieli protocol](https://github.com/imbbbbb/anticater-for-mac/pull/3).
