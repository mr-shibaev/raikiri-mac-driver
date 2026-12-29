---
name: swift
description: How the Swift in raikiri-mac-driver is written - Swift 6 with strict concurrency, Observation and SwiftUI in the project's own look. Read before writing or changing anything in App/, Tools/ or Tests/*.swift.
---

# Swift in this project

Swift 6 language mode, so data-race checks are errors, and warnings are errors too. `make lint`
adds swift-format and SwiftLint, both strict. Read the `project` skill for the checks to run.

## State and concurrency

- **State lives in `@MainActor @Observable final class`es**: `ControllerLink` (the settings
  channel), `LiveInput` (live input), `Installer` (the driver extension). No `ObservableObject`,
  no `@Published`, no Combine, no `DispatchQueue`.
- A stored property that no view should redraw for is `@ObservationIgnored`: handles, queues,
  tasks, the traffic log.
- What a view may read but not set is `private(set)`.
- **A view gets the object it needs as a property**: `@Bindable var link: ControllerLink` when
  it edits settings, `let link: ControllerLink` when it only reads. A view's own transient
  state is `@State private var`.
- **C callbacks and notification handlers that the system delivers on the main thread** enter
  the actor with `MainActor.assumeIsolated { ... }`, and a comment next to it says why that
  holds (the main run loop, the main queue). Do not use it anywhere that guarantee is missing.
- An object handed to a C callback as a context pointer goes through `Unmanaged`, with a
  comment saying why its lifetime is long enough.
- **Waiting is a `Task` with `Task.sleep(for:)`**, kept in a property when it has to be
  cancelled, as `ControllerLink.deadline` is. Blocking work, such as running a `Process`, goes
  to `Task.detached` and its result is awaited.
- A protocol whose callbacks arrive on the main queue is adopted as an isolated conformance,
  `@MainActor SomeDelegate`, as `Installer` does.

## Logic away from the views

- `App/ControllerSettings.swift` is the model of the controller's settings: a value type that
  parses answers with `apply(_:)` and builds commands. It imports only Foundation and uses no
  other file of the app, because `make test` compiles it alone with
  `Tests/settings_test.swift`. Keep it that way.
- Every new kind of answer gets a check in `Tests/settings_test.swift` made of bytes captured
  from a real controller, with a comment saying when they were captured. The test is a plain
  program of `precondition`s: no XCTest, no framework.
- The message format is documented in the comments of `ControllerSettings.swift`. A byte whose
  meaning is not known is said to be unknown there, not given a name.
- Views do not build byte arrays. They change `link.settings` and call the link.

## SwiftUI

- **The look is the project's own, dark and not the stock macOS one**, and it comes from
  `App/Theme.swift`. Surfaces, text and accents use `Theme` colours. A literal `Color` is only
  a value that comes from the controller, such as a light's colour, a part of the
  controller's drawing, or someone else's own colour, such as GitHub's on its button. Surfaces are told apart by how light they are (`well`, `background`,
  `panel`, `raised`), not by outlines.
- **Build from the shared pieces**: `Page` (a pane with its title), `Card`, `Waiting` (what a
  pane shows while the controller does not answer), `PanelButton`, `Tabs`, `Dropdown`,
  `LevelSlider`. A control needed on a second pane moves to `Theme.swift`; one used once stays
  in its pane.
- **Everything clickable reacts to the pointer**: a `PanelButton` does by itself, anything else
  takes the `Lifted` modifier (light, a shadow, the hand for a pointer; `plate: true` for a
  control with no surface of its own, such as a checkbox).
- A pane that needs the controller shows `Waiting` while `link.loaded` is false, and never
  stale values.
- The controller's drawing is `ControllerPicture` over the outlines in
  `ControllerOutline.swift`. Left stays on the left and right on the right in every view of
  it, the back view included.
- Text the user reads is short and says what to do. No ASUS names or marks beyond the
  controller's model.

## The two builds

One code base, two configurations. Code only for the Mac App Store build sits under
`#if APPSTORE`, the rest under `#else`: tips through StoreKit against a Buy Me a Coffee link,
no driver log in the Diagnostics report because the sandbox refuses `log`. The App Store
build must not carry any trace of Buy Me a Coffee: its pictures live in `App/Direct.xcassets`,
which that build leaves out. A change near either branch is compiled both ways:

```sh
make build
make build CONFIGURATION=AppStore
```

## The tools

`Tools/probe` and `Tools/icon` are single-file programs compiled by `swiftc` straight from the
Makefile, with `-swift-version 6 -warnings-as-errors`. `make icon` compiles some of the app's
files by name to draw the icon from the app's own picture, so those files
(`ControllerPicture`, `ControllerOutline`, `LiveInput`, `Theme`) must not start depending on
other files of the app without the Makefile's list growing.

## Style

- Formatting is swift-format's (`.swift-format`: 4 spaces, 120 columns). Run `make format`.
- SwiftLint runs with its defaults plus `.swiftlint.yml`. There is no `swiftlint:disable` in
  the code. A rule is relaxed only in `.swiftlint.yml`, with the reason next to it.
- Every file opens with a `//` comment saying what it is for. Declarations get `///` comments
  that say what the thing means to the user or the controller, not what the code does.
- No helper function, type or extension for logic used once. Extend the closure or the view
  that is there. No API "for later".
- `try?` only where a failure and "nothing" mean the same to the user: a cancelled sleep, a
  firmware list that could not be fetched. Where the user needs to know, show it.
- No force unwraps on data from the controller or the network. Check sizes before indexing a
  report: an index out of range on a short answer has crashed this app before.
- A shortcut with a known ceiling gets a `ponytail:` comment naming the ceiling and the way up.
