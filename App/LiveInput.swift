// What makes the controller's picture follow the controller: a count of its input changes.

import GameController
import Observation

/// Counts the controller's input changes. A view that reads `changes` is drawn again on each one.
@MainActor @Observable
final class LiveInput {
    static let shared = LiveInput()
    private(set) var changes = 0

    private init() {
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { self.watch() }
            }
        }
        watch()
    }

    /// Has every connected controller report its input changes.
    private func watch() {
        for controller in GCController.controllers() {
            controller.extendedGamepad?.valueChangedHandler = { _, _ in
                // GameController calls its handlers on the main queue.
                MainActor.assumeIsolated { self.changes += 1 }
            }
        }
        changes += 1
    }
}
