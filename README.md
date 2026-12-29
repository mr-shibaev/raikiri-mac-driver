# raikiri-mac-driver

A DriverKit driver that makes the ASUS ROG Raikiri II gamepad work on macOS as a regular game
controller.

The controller speaks the Xbox 360 wire protocol (XInput), which macOS does not support. The
driver reads it and publishes a HID gamepad that macOS and the GameController framework accept.

> **This driver presents the controller to macOS as an Xbox Wireless Controller** (USB IDs
> 045E:0B13), because that is an identity the GameController framework accepts from a third-party
> driver. The product name stays "ROG Raikiri II". This project is not affiliated with, endorsed
> by or supported by ASUS, Microsoft or Apple.

The app that installs the driver also changes the controller's own settings:

![The app's Controller pane: the settings in cards around a drawing of the controller](Screenshots/controller.png)

| Lighting | Power | Calibration |
| --- | --- | --- |
| ![The Lighting pane](Screenshots/lighting.png) | ![The Power pane](Screenshots/power.png) | ![The Calibration pane](Screenshots/calibration.png) |

## Status

Version 1.1.0; changes are listed in [CHANGELOG.md](CHANGELOG.md). There is no ready-made
download: you build and sign it yourself.

| What | State |
|---|---|
| 2.4 GHz receiver (USB 0B05:1C92) | works |
| USB cable (USB 0B05:1C91) | works |
| Bluetooth | does not work, and this driver cannot help (see below) |
| Rumble | works, left and right motors |
| Headset jack, over the receiver | sound out works; the microphone is listed but not checked |

Checked on a real controller, over the receiver and over the cable, in raw HID reports and in
`GCController`:

- A, B, X, Y, LB, RB, View, Menu, both stick clicks, the d-pad
- both triggers over the full range, both sticks over the full range and in the right directions
- both trigger modes of the controller: short travel reports a full pull in one step, long
  travel is analog (from about 50 to a few hundred steps per pull)
- rumble through `GCController` haptics: it is felt, and it stops by itself

Checked over the receiver only:

- updating the driver, unplugging the receiver, switching the controller off, Mac sleep and wake:
  held buttons are released and input comes back afterwards
- the controller falling asleep by itself and being woken with a button
- one real game: Lies of P, the native macOS build from Steam, in a short play session
- the headset jack: the receiver is also a standard USB audio device, which macOS drives by
  itself and this driver leaves alone. It shows up as a stereo output at 48 kHz and a mono input
  at 16 kHz, both named ROG RAIKIRI II XBOX WIRELESS. Speech was heard in headphones plugged
  into the controller. The microphone was not checked (the headphones at hand had none); it
  should work, since macOS lists the input and ASUS names microphone input for the jack

Checked over the cable only:

- rumble in a game (Lies of P): it is felt and its strength varies with the game
- unplugging the cable with a button held and plugging it back in: the driver stops, starts
  again and input comes back
- a short Mac sleep with a button held: the driver stays attached, no button stays held and
  input goes on afterwards

Checked under CrossOver 26.3 (Windows Steam in a bottle), over the cable:

- the Windows game controllers panel lists the controller as an Xbox Series X controller
- XInput inside the bottle gets button changes (see Measurements)
- one Windows game, Blasphemous, in a short play session: the controls work and rumble is felt

Also checked: uninstalling the driver and installing it again.

The app shows the battery's charge and whether the charging cable is in, and asks for them
again every five seconds while it is in front. Checked: the mark followed the cable as it was
pulled out and plugged in. Asking does not keep the controller awake: it fell asleep while it
was being asked every five seconds.

With neither the receiver nor the cable plugged in, and while the controller does not answer, the Controller and Lighting
panes show no settings, only a line in the middle that says what is missing. A controller
that leaves an ask unanswered for a second counts as gone, and the app keeps asking until it
is back. Checked: the app started with the controller off showed the line, and the settings
came up once the controller was switched on; with a controller switched off while the app was
open the line came up too, and the settings were back after it was switched on again.

A controller that fell asleep is another case: the receiver goes on answering for it with the
charge and the firmware it last saw, and answers `ff aa` to everything else. The app asks for
the triggers' ranges along with the charge, every five seconds and each time it comes to the
front, and takes `ff aa` as a controller that is gone. A change made in between is dropped,
and the settings are read again once the controller is back. Seen: the receiver's answers for
a sleeping controller. Checked: woken with a button, the controller had its settings on the screen
again; with the app in front it answered every ask for more than three minutes, then fell
asleep, the first `ff aa` came and the line came up. Not checked: coming back to the app after the
controller fell asleep behind another one, and a change made in the last second before the
line.

The settings go over the cable as well: the controller on a cable (USB 0B05:1C91) has the same
settings channel as the receiver. With both plugged in the app talks to the cable first, and
moves on to the other one when the one it talks to stays silent for a second or says `ff aa`.
The sidebar says which of the two the settings go through. Checked over the cable alone: the
settings came up when the app was opened, and a vibration strength changed with the raw
command was read back changed, then put back and saved. Not checked: a change made in the
app's own panes over the cable, the receiver and the cable plugged in at once, and pulling the
cable out while the app is open.

The app's Controller pane reads the controller's own settings over the receiver or the cable (battery,
trigger ranges, vibration strength, what the rear buttons act as, stick curves) and shows them
in cards around a drawing of the controller. Checked: the values match what ASUS Gear Link
shows for the same controller, and the drawing lights up what is pressed. The drawing has three
views, front, back and top; the back is drawn as if seen through the controller, so the left
hand's buttons stay on the left, and the top is drawn the way the player sees it when tipping
the far edge up: triggers at the top, the face below. Pointing at a rear button in the pane's
cards turns the drawing to the side that button is on and marks it. Pointing at a trigger's
card, a stick's card or a motor's slider marks that part the same way, a trigger from the top;
seen on screen for a stick only.

A rear button lights up on the drawing as the button it is set to act as, since that is all the
controller tells of it. A rear button that is disabled, or set to change a stick's curve, sends
nothing when pressed, so the drawing does not show its press. Looked for over the cable: a
build of the driver that logged any message of another kind and any change in the six unused
bytes at the end of the input report logged nothing while the disabled rear buttons were
pressed.

The same cards change those settings and save them in the controller: trigger ranges, the
stick's response curve with its dead zone, outer threshold and inverted axes, what the rear
buttons M1...M6 act as, and the strength of the four motors. Checked for one change of each
kind, when these controls were on a pane of their own: after the change a second program
asked the controller for its settings and got the new value, and the old value after the
change was undone. Checked again in the cards for a rear button only.

The points of a stick's curve are dragged on its chart, on any of the five curves, as in Gear
Link: the four in the middle both ways, the two ends, which are the dead zone and the outer
threshold, along the movement only. A point stays between its neighbors both ways. Checked
over the cable on the left stick's Linear curve: after drags of the ends and of the middle
points a second program read the curve back with their new places. Not checked: whether the
controller takes any place for a point, and what a curve that bends back would do, which the
chart does not let one draw.

The chart draws the curve smooth through its points, as Gear Link does. What the controller
gives between two points is not known to follow that bend: the one value measured there, 24%
at 63% of the travel on the Gentle curve, fits a straight line between the points as well.

A rear button can also be set to change a stick's response curve while it is held, instead of
acting as a button, Gear Link's "joystick sensitivity": its list has "Hold: left stick
sensitivity" and "Hold: right stick sensitivity" under a line of their own, and a second list
then picks the curve.
ASUS describes this as toggling the stick's sensitivity on the fly, for example a Gentle curve
for careful aiming. Checked over the cable: a paddle set to the left stick's Gentle curve in the
app was read back so by a second program, and with the stick held still, each press of that
paddle moved the position the gamepad reports at once from 63% of the stick's travel to 24%,
which is what the Gentle curve gives there, and back. The curve chosen for the stick itself
stayed Linear all the while, so its card does not change on a press. The other curve lasts
only while the button is held, and the stick's own curve is back when it is let go: tried by
hand with the Gentle and the Rapid curves, not measured by a program. Not checked: the right
stick.

The controller keeps five profiles, each a full set of these settings, and uses one of them.
The sidebar's Profile list switches between them. Checked: after choosing Profile 2, and after
choosing Profile 1 again, a second program asked the controller which profile it uses and got
the one chosen. Not checked: whether the controller comes back on the chosen profile after it
is switched off.

Every card has its own Reset, and "Reset all settings" above them covers all of it, but not
the lights and the power settings, after a yes. The controller has no reset command: a reset writes the values ASUS Gear
Link's Reset buttons were seen to write (triggers 10 to 90%, the curves with a 5% dead zone,
the four back paddles off and the two front buttons as stick clicks, every motor at 80%).
Checked: a motor moved to 60% read 80% again after its card's Reset, and a back paddle set to
Y read disabled again after its card's. Not checked: the other resets, the reset of everything, and the right stick's curves, which are taken to be the left
stick's.

The app's Lighting pane sets the controller's three lights, a strip along each grip and the
logo on the face, all at once or one by one: effect, color, brightness, and for the effects
that have them speed, direction and random colors. The choices are those of ASUS Gear Link;
one light alone gets four of the seven effects, as there. The pane's drawing shows the lights
as they are set, without playing the effects; on the other panes the drawing's lights keep the
app's own color. Checked on a profile nobody uses: after a change of brightness, of the
rainbow's speed and direction, of the comet's random colors, and of one strip's effect and
color, a second program asked the controller for its lights and got what was chosen, and that
profile's lights were then put back and read the same as before. Not checked: what the lights
themselves show (nobody looked at the controller), the color picked in the system's color
panel, and the battery mode.

The pane's Reset puts all three lights back to the look the chosen profile ships with: each of
the five has its own, and the reset writes what ASUS Gear Link's Reset was seen to write on
that profile (rainbow, red, breathing magenta, color cycle, reactive green, all at half
brightness). Checked on Profile 2: lights changed to breathing read static red again after the
Reset. Not checked: the other four profiles.

A switch beside the pane's title turns all three lights off and on. The controller keeps nothing of a
light that is off, so the app remembers what the lights were and writes that back; after the
app was quit in between, they come back white. Checked: with the switch off a second program
read all three lights as off, and with it on again it read them exactly as before.

The app's Power pane shows the battery and sets two things the controller keeps for all of its
profiles at once: at what charge the lights start to blink (never, or 10 to 50%) and after how
long an idle controller goes to sleep (1, 2, 3, 5 or 10 minutes, or never). The choices are
those of ASUS Gear Link, and each has its own Reset: 20% and 3 minutes, as Gear Link's. Checked:
after choosing 3 minutes and 30%, and after the alert's Reset, a second program asked the
controller and got what was chosen; the old values were then put back and read the same as
before. Not checked: that the lights do blink and the controller does fall asleep at what is
set, and the sleep time's Reset. The controller reports no power draw, only the charge.

The app's Calibration pane teaches the controller where a trigger or a stick rests and how far
it goes, with the commands ASUS Gear Link's calibration was seen to send. A trigger: let it go,
then press it all the way down and hold it. A stick, in Gear Link's two steps: let it go, push it right,
down, left and up and hold it each way, then roll it around its edge three times. The app writes
the trigger's two raw readings, or the stick's middle and its reach (the shorter side of each
axis, on both sides); that takes the place of the calibration the controller had, and the only
way back is to calibrate again. Cancel, or B on the controller, goes back to the menu with
nothing written. Checked: the pane shows a stick's raw readings and finds its rest, Cancel
leaves calibration with nothing written, and a right stick calibration (then still without the
first step) ran to its end on the controller, after which the triggers and both sticks were
seen to answer in the app; a left stick calibration in both steps ran to its end and wrote a
middle of 2031, 2110 and a reach of 1649 and 1531, where Gear Link had written 2066, 2106 and
1589 and 1533 for the same stick; a right stick calibration in both steps wrote a middle of
2069, 2050 and a reach of 1673 and 1530; a right trigger calibration ran to its end and wrote 2770 at
rest and 1 all the way down, where Gear Link had written 2772 and 0; B on the controller goes
back to the menu. Not checked: any numbers of how a part behaves before and after.

The Controller pane shows the controller's firmware next to its title. To say whether ASUS has a
newer one, the app asks gearlink.asus.com once each time the pane opens, for the list that Gear
Link's own Firmware Update page reads on Windows; nothing about the Mac or the controller is
sent. A newer version shows as an "Update on Windows" button, and the button only warns: the app
never updates the firmware, no update from macOS has been checked, and ASUS publishes its update
tool for Windows only. Gear Link on a Mac asks for a list for macOS, gets none, and so shows only
the current version on its Firmware Update page. Checked through the receiver: the pane showed
3.26.03.22, the version Gear Link showed for the same controller, and offered 3.32.03.27, the
version in ASUS's list that day. Over the cable, where the controller gives its version in
another place of the answer, the pane showed the same two.

The Diagnostics pane makes a report for an issue: the app's and macOS's versions, the driver's
state, the controller's settings as last read, the last two hundred commands and answers on the
settings channel, and the driver's lines in the system log of the last five minutes (what
`log show` prints, see below). It names no person and no account, and it goes nowhere by itself:
Copy puts it on the clipboard, and Create an issue on GitHub copies it and opens the form for a
new issue, where it is pasted. Checked: the report was made on a Mac with the controller on and
held all of these. In the driver's lines, `read failed` followed at once by `Stop` and `Start`
is the driver being replaced or the receiver going away, not a fault: over fourteen hours of work
on the app every one of 54 read failures was of that kind. Not checked: the button that opens the form, and an account that is not an
administrator, for which `log` may refuse to show the log.

Rear buttons set to a face button, a bumper or a stick click were pressed on the controller
and arrived as that button.

Not checked yet:

- that the other changed settings change how the controller behaves in a game: only what the
  controller reports as its settings was compared
- the d-pad directions among the rear buttons' choices: their codes were read off Gear Link's
  icons
- other Windows compatibility layers
- a long Mac sleep over the cable

Known limits:

- A rear button set to LT or RT does nothing. This is the controller's firmware, not the
  driver: the reports the controller sends do not change while such a button is pressed, and
  the same paddle set to X or Y works. Switching the trigger travel to short changes nothing,
  and the same happens when the button is set in ASUS Gear Link. The app still offers LT and
  RT because Gear Link does.
- Rumble drives the two main motors only. The Xbox 360 protocol has no command for motors in
  the triggers, so that part of a rumble effect is dropped.
- If the driver is removed in the middle of a rumble, the motors run until the controller is
  switched off or reconnected.
- macOS counts a button press as user activity, like a key press. A press lit the screen of a
  Mac that had woken in the background; whether it wakes a Mac from full sleep was not checked.
- macOS takes the ROG (Guide) button for itself: pressing it opens the system game overlay. An
  app can ask macOS to hand the button over, and macOS then asks you; Steam does this, and the
  button then opens Big Picture.
- The back paddles have no bits of their own in XInput. They arrive as the buttons they are
  mapped to in the controller's own settings.

Bluetooth: the controller shows up in Bluetooth settings as "RAIKIRI II XBOX" (a Bluetooth LE
gamepad, IDs 0B05:1C93) and connects, but the connection never finishes: the spinner in
settings keeps turning and no game controller appears. The Bluetooth log shows why. Encryption
fails right after the connection, pairing never starts, and macOS then refuses to create an
input device for a link that is not encrypted. That was the same on three attempts, also after
resetting the pairing on the controller. With no input device there is nothing for a driver to
attach to, so this is out of the driver's reach; the cause was not investigated further.

Tested on macOS 27.3 on Apple silicon with Xcode 27.3.

## Measurements

Taken with `raikiri-probe` on the machine above, over the 2.4 GHz receiver. They are
measurements on one setup, not guarantees. A short run over the cable gave figures of the same
order (raw HID median 0.09 ms, `GCController` median 1.0 ms over 56 button changes).

- **Report rate.** The receiver is a full-speed USB device polled every millisecond. While a
  stick moves, 98.6 to 98.8% of reports arrive 1 ms apart, so about 1000 per second.
- **Delay inside the Mac**, from the end of the USB transfer to the moment an app gets the input:

  | Path | Median | Tail |
  |---|---|---|
  | Raw HID report (tens of thousands of reports) | 0.09 ms | 99% within 1.2 ms; rare outliers of 3 to 8 ms, one of 37 ms |
  | `GCController` handler (82 button changes) | 0.76 ms | 95% within 1.84 ms, worst 2.64 ms |

- **Delay inside CrossOver.** A Windows program polling XInput in a CrossOver 26.3 bottle saw a
  button change 1.6 ms (median) after the end of the USB transfer, 2.4 ms at worst, over 20
  button changes on the cable. Windows Steam in that bottle still reacted to the controller
  with a visible lag, so that lag builds up after the input has arrived, not on the way in.
- **Not measured:** the controller itself and the radio link, from the button to the receiver.
  That needs external equipment. Neither is the time a game takes to show a frame.

## Requirements

- Xcode
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- A paid Apple Developer Program membership. macOS does not load an unsigned driver.

System Integrity Protection stays on. Nothing here needs SIP or AMFI switched off.

## Build and install

1. Create `local.mk` next to the Makefile (it is git-ignored), or set the same two variables in
   the environment:

   ```make
   DEVELOPMENT_TEAM = ABCDE12345
   BUNDLE_ID_PREFIX = com.example.raikiri
   ```

   `DEVELOPMENT_TEAM` is your 10-character Apple Developer team ID. `BUNDLE_ID_PREFIX` is a
   reverse-DNS prefix you own: the app gets it as its bundle ID, the driver gets
   `<prefix>.driver`.

2. Build and sign:

   ```sh
   make sign
   ```

   **This changes your Apple Developer account.** Xcode registers both bundle IDs and this Mac,
   adds the DriverKit capabilities and creates development provisioning profiles.

3. Copy the app to `/Applications`. macOS activates system extensions only from there.

   ```sh
   make install
   ```

4. Open `/Applications/RaikiriDriver.app`. On its start the app installs the driver when macOS
   has none or has another version than the one inside the app. From a terminal, without the
   window:

   ```sh
   /Applications/RaikiriDriver.app/Contents/MacOS/RaikiriDriver activate
   ```

5. The first time, allow the driver in System Settings > General > Login Items & Extensions >
   Driver Extensions. While the driver's switch there is off, the app shows a page with these
   steps and a button that opens that list, in place of its panes; the page closes by itself
   once the switch is on. The app looks at the switch on its start and each time it comes to
   the front. Checked: with the switch turned off the page came up, also after a restart of
   the app, its button opened the list, and the page closed after the switch was turned on.
   Not checked: a first install on a Mac that never had the driver.

6. Plug in the receiver and switch the controller to 2.4 GHz mode, or connect the controller
   with a cable and switch it to wired mode.

To update, repeat steps 2 to 4. The app replaces the running driver and reconnects the
controller or its receiver by itself. Checked: opening a newer build replaced the driver
without a click. Not checked: the very first start on a Mac that has never had the driver.

A development build runs only on Macs registered in your developer account. Giving a build to
other people needs a distribution entitlement for ASUS's USB vendor ID, which Apple grants on
request. This project asked for it on 2026-12-28 and does not have it yet.
`Driver/Driver.distribution.entitlements` is the entitlements file for that case; it is not
used by the build and has not been tested.

### The Mac App Store variant

`make sign CONFIGURATION=AppStore` builds the same app for the Mac App Store, then
`make install CONFIGURATION=AppStore` installs it. It differs in three things:

- It is sandboxed, as the Mac App Store requires (`App/AppStore.entitlements`).
- It has no link to Buy Me a Coffee, and its pictures (`App/Direct.xcassets`) are left out of
  the bundle. The sidebar instead offers tips as in-app purchases, with
  the names and prices the App Store gives for the products `<bundle ID>.tip.small`,
  `<bundle ID>.tip.medium` and `<bundle ID>.tip.large`. Until these exist in App Store Connect
  the sidebar shows nothing there.
- The Diagnostics report has no driver log, because `log` refuses a sandboxed app; the report
  gives the command to run in Terminal instead.

Checked on a development build of this variant: the driver was installed and replaced the
running one, the controller was reconnected, the settings were read, the firmware list was
fetched, and the only thing the sandbox refused was `log`. Not checked: the tips, since no
product exists yet, and anything about sending the app to the App Store, which also needs the
distribution entitlement above.

## Uninstall

Press **Uninstall driver** on the app's Driver pane, or run the command below. The app then
does not install the driver again by itself: every pane gives way to a page with an **Install
driver** button, which puts it back. Checked: after the removal that page took the panes'
place, its button brought up the page that asks to allow the driver, and once the driver's
switch was on in System Settings, macOS listed the driver as activated and enabled again.

```sh
/Applications/RaikiriDriver.app/Contents/MacOS/RaikiriDriver deactivate
```

macOS may ask for your password and may say that the removal takes effect after a restart. The
driver stops working at once either way. Then delete `/Applications/RaikiriDriver.app`.

## Adding another controller

The driver's device table is `IOKitPersonalities` in `Driver/Info.plist`: one entry per USB
device, with its USB IDs and the manufacturer and product names macOS will show. A controller
can be added there without touching the code if it speaks the Xbox 360 protocol (XInput) on an
interface of class FF/5D/01 with interrupt endpoints 0x81 in and 0x02 out. The Raikiri II over
the receiver and over the cable are the only entries, and the only devices tested.

Two limits:

- The table is part of the signed driver, so adding a device means building and signing again.
- Signing must allow the device's USB vendor. A development signature allows any vendor; a
  distribution signature allows only the vendors Apple approved for you.

Controllers that speak the newer Xbox One protocol (GIP) need a different translation, which
this driver does not have.

## Checking that it works

```sh
systemextensionsctl list
```

should show `<prefix>.driver` as `[activated enabled]`.

Driver log:

```sh
log show --last 5m --predicate 'eventMessage CONTAINS "Raikiri: "'
```

`raikiri-probe` prints every button and stick change twice, as it arrives in the raw HID report
and as GameController reports it:

```sh
make probe
build/raikiri-probe
```

Stop it with Ctrl-C; it then prints the range each axis covered, the delay from USB to the app
and the time between reports. With `--rumble` every press of A plays one second of rumble.
With `--times` every button line carries its wall-clock time, to compare with another program.

## How it works

- `Driver/` - the driver extension, C++20 on USBDriverKit and HIDDriverKit. It matches the
  XInput interface of a device in its table, reads 20-byte reports from the interrupt-in
  endpoint and hands the translated 17-byte reports to the HID stack. Rumble goes the other way:
  the 9-byte Xbox rumble report an app sends becomes an 8-byte XInput command on the
  interrupt-out endpoint, and a timer switches the motors off when the report's time is up.
- `Driver/RaikiriReport.h` - the translations themselves, `constexpr` functions with no OS
  dependencies. All report layouts are documented there.
- `Tests/` - tests for the translations. They are `static_assert`s, so a wrong mapping does not
  compile. `settings_test.swift` checks the settings parsing against answers captured from a
  real controller.
- `App/` - the app, Swift 6 and SwiftUI. It activates and deactivates the driver extension
  embedded in it, shows the controller's settings and changes them. They go over
  a vendor HID interface, of the receiver or of the controller on a cable, that the driver does
  not touch; ASUS does not document
  it, the format is in `App/ControllerSettings.swift`.
- `Tools/probe/` - `raikiri-probe`.
- `Tools/icon/` - draws the app's icon from the app's own picture of the controller;
  `make icon` writes it into `App/Assets.xcassets`.
- `.github/workflows/ci.yml` - on every push `make test` and the unsigned `make build` run on
  a GitHub Actions runner on the author's Mac.
- `project.yml` - the XcodeGen spec. The Xcode project is generated from it and is not committed.

## Development

| Command | What it does |
|---|---|
| `make test` | translation tests; needs no device and no signing |
| `make build` | unsigned build, a compile check only |
| `make lint` | clang-format, swift-format, clang-tidy, SwiftLint |
| `make format` | reformat C, C++ and Swift sources |
| `make compdb` | write `compile_commands.json` for clangd, CLion and clang-tidy |
| `make clean` | remove `build/` and the generated Xcode project |
| `make github-runner-start` | start CI's runner on this Mac |
| `make github-runner-stop` | stop it, also across logins; jobs wait meanwhile |

`make lint` also needs `brew install llvm swiftlint`; clang-format and swift-format ship with
Xcode. Every build treats warnings as errors and runs the Clang static analyzer.

## Support

The driver is free. If it is useful to you, you can
[buy me a coffee](https://buymeacoffee.com/shibaev):

<a href="https://buymeacoffee.com/shibaev"><img src="App/Direct.xcassets/BuyMeACoffee.imageset/buymeacoffee.png" alt="QR code of buymeacoffee.com/shibaev" width="160"></a>

<a href="https://buymeacoffee.com/shibaev"><img src="App/Direct.xcassets/BuyMeACoffeeButton.imageset/button.png" alt="Buy me a coffee" width="160"></a>

The app's sidebar has the same link and QR code, and the code can be closed there; under them
is a button that opens this page for a star. The Mac App Store variant has tips as in-app
purchases instead of all three.

## License

Copyright (C) 2026 Evgenii Shibaev

This program is free software: you can redistribute it and/or modify it under the terms of the
GNU General Public License as published by the Free Software Foundation, version 3.

This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without
even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See
[LICENSE](LICENSE) for the full text.
