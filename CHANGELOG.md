# Changelog

Versions follow [Semantic Versioning](https://semver.org). The version is `MARKETING_VERSION`
in `project.yml`, and a release is the commit tagged `v<version>`.

## 1.1.0 - 2026-12-29

### Added

- The settings are read and changed over the cable too, not only through the 2.4 GHz
  receiver. The sidebar says which of the two they go through.
- On the Controller pane the card under the pointer gets an outline, and a line with a dot at
  each end goes from it to what it sets on the picture. A card of rear buttons outlines all of
  its buttons there and fills the one whose row the pointer is over.
- A rear button can be set to change a stick's response curve while it is held, Gear Link's
  "joystick sensitivity": pick "Hold: left stick sensitivity" or "Hold: right stick
  sensitivity" in its list, then the curve in the list that appears under it. That list shows
  each curve as a chart.
- The points of a stick's curve can be dragged on its chart, the dead zone and the outer
  threshold at its ends too. The point under the pointer gets a ring round it.
- The pointer turns into an open hand over a point of a stick's curve, and into a closed one
  while the point is dragged.
- A double click on the top of the window makes it as large as the screen allows, and one more
  brings back the size it had.

### Changed

- A stick's card shows its travel as a circle seen from above where it had half a dial: the
  ring from the dead zone to the outer threshold is lit, and a dot follows the stick.

- The chart of a stick's curve splits each cell of its grid into four across and three up,
  where it was four by four. Its curve is drawn smooth through the points and starts where
  the dead zone ends, where it was a broken line from the corner.
- With the driver removed, or refused by macOS, every pane gives way to a page with an
  "Install driver" button, as it already does to "Allow the driver" while the driver waits
  for its switch in System Settings.
- The battery's bar follows the charge within a part too: at 85% the ninth of its ten parts
  is lit by half, where it was lit whole.
- The button for a newer firmware is named "Update on Windows", and its note says why Gear
  Link on a Mac shows no update: ASUS has an update tool for Windows only.
- With nothing plugged in the app asks to connect the controller, by its receiver or by a
  cable, where it asked for the receiver.

### Fixed

- On the first start after an update the controller's panes could be used for the second or
  two before macOS replaced the driver, and what was started then, a calibration for one, was
  lost when the controller dropped off. The panes now say that the driver is being updated
  until it is.
- A slider at 0 or at 100% was hard to take hold of: half of its knob lay past the end of the
  track and took no clicks. The knob now stays over the track.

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
