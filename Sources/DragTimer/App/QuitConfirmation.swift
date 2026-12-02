import AppKit

/// Quitting with a timer counting down leaves only what macOS does by
/// itself: a notification with one standard sound, and only for a timer
/// that asked for one. Quit says so first.
enum QuitConfirmation {
    struct Message: Equatable {
        var title: String
        var body: String
    }

    /// Nil when nothing would go unannounced: no timer is counting down.
    /// A paused timer cannot end while the app is closed.
    static func message(for timers: [TimerRecord], notificationsAllowed: Bool) -> Message? {
        let running = timers.filter { !$0.isPaused }
        guard let first = running.first else { return nil }
        let single = running.count == 1
        let title = single
            ? "Quit with \u{201C}\(first.label)\u{201D} running?"
            : "Quit with \(running.count) timers running?"
        let notifiedCount = notificationsAllowed ? running.filter(\.notify).count : 0
        let comesBack = single
            ? "It keeps counting and comes back when you open Drag Timer again."
            : "They keep counting and come back when you open Drag Timer again."
        let alert: String
        if notifiedCount == running.count {
            alert = single
                ? "Drag Timer can\u{2019}t play its alarm while it\u{2019}s closed. macOS will still show a notification when it ends, with one standard sound."
                : "Drag Timer can\u{2019}t play its alarm while it\u{2019}s closed. macOS will still show a notification when each one ends, with one standard sound."
        } else if notifiedCount == 0 {
            alert = single
                ? "While Drag Timer is closed, nothing will alert you when it ends."
                : "While Drag Timer is closed, nothing will alert you when they end."
        } else {
            alert = "Drag Timer can\u{2019}t play its alarm while it\u{2019}s closed. Only timers with notifications on will show one when they end."
        }
        return Message(title: title, body: "\(alert) \(comesBack)")
    }

    /// True when macOS is quitting every app to log out, restart or shut
    /// down. Asking then would hold that up.
    static func isSessionEnding(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event,
              event.eventClass == AEEventClass(kCoreEventClass),
              event.eventID == AEEventID(kAEQuitApplication),
              let reason = event.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason))?.enumCodeValue
        else { return false }
        let sessionReasons = [kAELogOut, kAEReallyLogOut, kAEShowRestartDialog, kAERestart, kAEShowShutdownDialog, kAEShutDown]
        return sessionReasons.contains(reason)
    }

    /// Asks, and answers whether to quit.
    static func confirm(_ message: Message) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message.title
        alert.informativeText = message.body
        alert.addButton(withTitle: "Quit").hasDestructiveAction = true
        // A second button titled Cancel answers Escape.
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }
}
