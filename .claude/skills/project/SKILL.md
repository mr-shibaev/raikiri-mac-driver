---
name: project
description: Map of raikiri-mac-driver - what the project is, where each thing lives, which file to change for which task, and the checks every change must pass. Read at the start of any task in this repository, before reading or editing code.
---

# raikiri-mac-driver

A macOS driver and settings app for the ASUS ROG Raikiri II gamepad. Two parts in one app
bundle:

- **The driver** (`Driver/`, C++20, DriverKit) attaches to the controller's XInput interface
  over USB, over the 2.4 GHz receiver or the cable, and publishes it to macOS as an Xbox
  Wireless Controller, so games see a standard gamepad. It translates input reports one way and
  rumble the other way. Nothing else.
- **The app** (`App/`, Swift 6, SwiftUI) installs the driver embedded in it and reads and
  changes the controller's own settings. The settings go over a separate vendor HID interface, of
  the receiver or of the controller on a cable, that the driver does not touch.

`README.md` is the documentation: status of every feature, measurements, build steps, known
firmware bugs. Read the part that covers what you are about to change. `CHANGELOG.md` lists
releases.

## Where things are

| Path | What it is |
|---|---|
| `Driver/RaikiriReport.h` | The report translations, `constexpr`, no OS dependencies. Every report layout is documented here |
| `Driver/RaikiriGamepad.iig`, `.cpp` | The driver class: USB pipes, HID report descriptor, rumble queue and its timer, lifecycle |
| `Driver/Info.plist` | `IOKitPersonalities`: the table of USB devices the driver attaches to |
| `Driver/*.entitlements` | Development entitlements, and the untested distribution ones |
| `App/RaikiriDriverApp.swift` | App entry, `Installer` (activates and removes the driver), sidebar, Driver pane, command-line `activate` / `deactivate` |
| `App/ControllerSettings.swift` | The settings protocol: parsing answers and building commands. Foundation only |
| `App/ControllerLink.swift` | Talks to the receiver or to the controller on its cable: request queue, deadlines, noticing a sleeping controller |
| `App/LiveInput.swift` | Live input through GameController, for the controller's picture |
| `App/ControllerView.swift`, `LightingView.swift`, `PowerView.swift`, `CalibrationView.swift`, `CalibrationSticks.swift`, `DiagnosticsView.swift` | The panes |
| `App/Theme.swift` | The look: colours and the shared pieces `Page`, `Card`, `Waiting`, `Lifted`, `PanelButton`, `Tabs`, `Dropdown`, `LevelSlider` |
| `App/DriverGate.swift` | The page every pane gives way to while the driver is not installed or not allowed |
| `App/ControllerTies.swift` | The Controller pane's outline of the card under the pointer and the line from it to the part it sets |
| `App/Charts.swift` | Dials and curves on the Controller pane's cards |
| `App/ControllerOutline.swift`, `ControllerPicture.swift` | The drawing of the controller, traced from photos |
| `App/FirmwareNote.swift` | Firmware version and whether ASUS has a newer one. Check only, the app never flashes |
| `App/TipJar.swift` | Tips: a Buy Me a Coffee link in the regular build, StoreKit in the App Store build |
| `App/USBReenumerate.c`, `.h` | Reconnects the controller after a driver update. The header is also the Swift bridging header |
| `Tests/report_test.cpp` | `static_assert` tests of the translations |
| `Tests/settings_test.swift` | Settings parsing checked against answers captured from a real controller |
| `Tools/probe/` | `raikiri-probe`: prints input as raw HID and as GameController, measures delays |
| `Tools/icon/` | Draws the app icon from the app's own picture of the controller (`make icon`) |
| `project.yml` | XcodeGen spec. `Raikiri.xcodeproj` is generated and not committed |
| `Makefile` | Every command. Machine settings come from the git-ignored `local.mk` |
| `.github/` | CI workflow, issue forms, funding link |

## Where to change what

| Task | Change |
|---|---|
| Support another XInput controller | An entry in `IOKitPersonalities`, `Driver/Info.plist`. No code |
| Button, axis or rumble mapping | `Driver/RaikiriReport.h` and a `static_assert` in `Tests/report_test.cpp` |
| What macOS sees as the device | `kReportDescriptor` and `newDeviceDescription` in `Driver/RaikiriGamepad.cpp` |
| USB reads and writes, rumble timing, start and stop | `Driver/RaikiriGamepad.cpp`; a new callback also needs its declaration in the `.iig` |
| A setting's format | `App/ControllerSettings.swift` and a captured answer in `Tests/settings_test.swift` |
| When and how the app asks the controller | `App/ControllerLink.swift` |
| How a setting is shown or edited | The pane's file; a control used on more than one pane goes to `App/Theme.swift` |
| Colours, spacing, hover behaviour | `App/Theme.swift` |
| Anything that differs in the Mac App Store build | `#if APPSTORE`, `App/AppStore.entitlements`, the `AppStore` config in `project.yml` |
| A new source file | Just add it under `App/` or `Driver/`; the next `make` regenerates the project. `make icon` lists its sources by name |
| Version | `MARKETING_VERSION` in `project.yml`, a section in `CHANGELOG.md`, the version line in `README.md`. The build number is made from the clock on every build |

## Checks every change must pass

Run all three, in this order, and judge each by its exit code, never by filtered output:

```sh
make format
make lint
make test
```

- `make format` rewrites C, C++ and Swift sources in place (clang-format, swift-format).
- `make lint` is clang-format and swift-format in check mode, clang-tidy and SwiftLint, all
  with warnings as errors. It is **not** run by CI, so a change that skips it lands unlinted.
  It needs `compile_commands.json`, which `make compdb` writes and which needs
  `BUNDLE_ID_PREFIX`.
- `make test` builds and runs both test programs. It needs no device and no signing.
- `make build` is the unsigned compile of the whole app and driver; CI runs it for both
  variants. Run it when the change touches anything `make test` does not compile, which is
  everything except `RaikiriReport.h` and `ControllerSettings.swift`.

Do not silence a linter to get through. A check is switched off only in `.clang-tidy` or
`.swiftlint.yml`, with the reason written next to it, as the existing ones are.

Passing checks do not mean it works. Behaviour of the driver or the app counts as working only
after it was tried on the controller: `make sign`, `make install`, open the app. Say what was
checked on hardware and what was not; the README does the same with "Checked" and "Not
checked".

## Rules

- Logic that can be wrong without a device goes into a pure function with a test: report
  translation in `RaikiriReport.h`, settings parsing in `ControllerSettings.swift`.
- Protocol facts come from captures of a real controller. Never guess a byte's meaning; a guess
  is labelled as one.
- No code, artwork or branding from ASUS, from Gear Link or from other drivers. Only facts about
  formats.
- The repository is public: no Team ID, certificates, keys or provisioning profiles in any
  file. Team ID and bundle ID prefix live in `local.mk`.
- System Integrity Protection stays on. Nothing may ask to switch SIP or AMFI off.
- README, comments and commit messages are in English. A change in behaviour updates the
  README in the same commit.
- A deliberate shortcut with a known ceiling is marked with a `ponytail:` comment that names the
  ceiling and the way up.

## Other skills here

- `cpp` - how the driver's C++ is written. Read before editing `Driver/` or `Tests/*.cpp`.
- `swift` - how the app's Swift is written. Read before editing `App/`, `Tools/` or
  `Tests/*.swift`.
- `push` - the steps around a push: CI runs on a runner on the author's Mac.
