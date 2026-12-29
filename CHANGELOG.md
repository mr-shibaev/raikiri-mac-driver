# Changelog

Versions follow [Semantic Versioning](https://semver.org). The version is `MARKETING_VERSION`
in `project.yml`, and a release is the commit tagged `v<version>`.

## 1.0.2 - 2026-12-29

### Added

- A "Star on GitHub" button in the sidebar, under the one for Buy Me a Coffee. It opens the
  driver's page on GitHub.

## 1.0.1 - 2026-12-29

### Fixed

- The app went on showing the settings of a controller that had fallen asleep, and changes
  made then were lost: the receiver answers the charge by itself, which the app took for the
  controller. It now asks for something only the controller answers, also each time it comes
  to the front, and counts a second without an answer as gone instead of five to ten.

## 1.0.0 - 2026-12-28

First release. What was checked on a real controller, and how, is in the README.

### Works

- ASUS ROG Raikiri II over its 2.4 GHz receiver (USB 0B05:1C92) and over a USB cable
  (USB 0B05:1C91): all buttons, the d-pad, both sticks and both triggers, in raw HID and in the
  GameController framework.
- Rumble on the left and right motors, with the strength and duration the game asks for.
- Native macOS games and Windows games under CrossOver.
- Held buttons are released when the controller disconnects, the receiver or cable is unplugged
  or the Mac sleeps.
- An app that installs the driver on its first start, updates it when the app is updated,
  removes it on request, and reconnects the controller after an update.
- A Controller pane in the app with the controller's own settings, read over the
  2.4 GHz receiver: battery, trigger ranges, vibration strength, rear buttons and stick curves,
  around a live drawing of the controller from the front, the back and the top that marks the
  part whose card is pointed at.
- The battery's charge in the app, with a mark while the charging cable is in.
- The same cards change the settings and save them in the controller: trigger ranges, stick
  curve with dead zone, outer threshold and inverted axes, rear buttons, motor strength. Dials
  that fill up as a trigger is pressed or a stick is moved, a reset on every card and a reset
  of everything.
- A list of the controller's five profiles in the app's sidebar, to switch between them.
- A Lighting pane in the app for the controller's three lights, all at once or one by one:
  effect, color, brightness, speed, direction. Its drawing of the controller shows the lights
  as they are set. A switch turns the lights off and on, and a reset puts back the look the
  chosen profile ships with.
- A Power pane in the app: the battery, at what charge the lights warn of a low one, and after
  how long an idle controller goes to sleep.
- A Calibration pane in the app for the two triggers and the two sticks.
- The controller's firmware version on the Controller pane, with a note when ASUS has a newer
  one. The app does not update the firmware.
- A Diagnostics pane in the app: a report to copy into an issue, and forms for issues on GitHub.
- A second build of the app for the Mac App Store (`CONFIGURATION=AppStore`): sandboxed, with
  tips as in-app purchases instead of the Buy Me a Coffee link. The tips are not checked.
- A page in the app that says how to allow the driver and opens the right list in System
  Settings, shown while the driver's switch there is off.
- A line in place of the settings while the receiver is not plugged in or the controller does
  not answer.
- Links to the author's Buy Me a Coffee page, with its QR code, which can be closed, in the
  app's sidebar and to the GitHub repository on the Driver pane.
- Other controllers that speak the same protocol can be added as entries in `Driver/Info.plist`.

### Measured

On one Mac (macOS 27.3, Apple silicon); details are in the README.

- About 1000 input reports per second while a stick moves.
- From the end of the USB transfer to a raw HID report in an app: 0.09 ms median.
- From the end of the USB transfer to a `GCController` handler: 0.76 ms median, 2.64 ms worst.
- From the end of the USB transfer to XInput in a Windows program under CrossOver: 1.6 ms
  median, 2.4 ms worst.
- A long-travel trigger pull arrives as about 50 to a few hundred steps, a short-travel pull as
  one step.

### Does not work

- Bluetooth: macOS never finishes pairing with the controller, so there is nothing for a driver
  to attach to.
- Rumble motors in the triggers: the protocol has no command for them.
- A ready-made download: the build runs only on Macs registered in your own Apple developer
  account.
