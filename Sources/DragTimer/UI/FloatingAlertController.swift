import AppKit
import Combine
import SwiftUI

/// The alert a timer gets when it finishes during a meeting with Alert
/// during meetings on. macOS hides its own banners while the screen is
/// shared; this is the app's own window, so it shows regardless, at the
/// top of the screen and over full-screen apps, until the finished timers
/// are answered or it is hidden. It never takes focus from the call.
final class FloatingAlertController {
    static let width: CGFloat = 340

    private let timerEngine: TimerEngine
    private let settings: AppSettings
    private var panel: NSPanel?
    private var observation: AnyCancellable?

    init(timerEngine: TimerEngine, settings: AppSettings) {
        self.timerEngine = timerEngine
        self.settings = settings
        observation = timerEngine.$showsFloatingAlert
            .combineLatest(timerEngine.$pendingExpiries)
            .map { shows, pending in shows && !pending.isEmpty }
            // Published values arrive before the engine holds them; the
            // panel is measured with what the engine holds.
            .receive(on: DispatchQueue.main)
            .sink { [weak self] visible in
                self?.update(visible: visible)
            }
    }

    private func update(visible: Bool) {
        guard visible else {
            panel?.orderOut(nil)
            return
        }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        place(panel)
        panel.orderFrontRegardless()
    }

    private func makePanel() -> NSPanel {
        let panel = FloatingAlertPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 110),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.animationBehavior = .alertPanel
        panel.contentView = FirstClickHostingView(
            rootView: FloatingAlertView(timerEngine: timerEngine, settings: settings)
        )
        return panel
    }

    /// Top centre of the screen in use, below the menu bar where there is
    /// one: clear of the top right, where macOS stacks other apps' banners.
    private func place(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let fitting = panel.contentView?.fittingSize ?? NSSize(width: Self.width, height: 110)
        let size = NSSize(width: Self.width, height: max(fitting.height, 60))
        let visible = screen.visibleFrame
        let origin = NSPoint(x: (visible.midX - size.width / 2).rounded(), y: visible.maxY - size.height - 10)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }
}

/// Borderless panels refuse key status by default, which would leave the
/// buttons needing a click to wake them. Being a non-activating panel, it
/// takes key without bringing the app forward.
private final class FloatingAlertPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct FloatingAlertView: View {
    @ObservedObject var timerEngine: TimerEngine
    @ObservedObject var settings: AppSettings

    var body: some View {
        Group {
            if let expiry = timerEngine.currentExpiry {
                card(for: expiry)
            }
        }
        .frame(width: FloatingAlertController.width)
    }

    private func card(for expiry: PendingExpiry) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 10) {
                TimerIdentityBead(identity: expiry.timer.resolvedIdentity, size: 28, urgent: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(expiry.timer.label) finished")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    TimelineView(.periodic(from: expiry.dueAt, by: 60)) { context in
                        Text(caption(for: expiry, at: context.date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                if timerEngine.activeAlert != nil {
                    iconButton("speaker.slash.fill", label: "Stop sound") {
                        timerEngine.silenceExpiryAudio()
                    }
                }
                iconButton("xmark", label: "Hide") {
                    timerEngine.dismissFloatingAlert()
                }
            }
            HStack(spacing: 7) {
                Button("Snooze \(expiry.timer.snoozeMinutes) min") {
                    timerEngine.snoozeExpiry(id: expiry.id)
                }
                Button("Restart") {
                    timerEngine.restartExpiry(id: expiry.id)
                }
                Spacer(minLength: 0)
                Button("Mark done") {
                    timerEngine.markExpiryDone(id: expiry.id)
                }
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.regular)
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.red.opacity(TimerAppearancePolicy.highContrast(settings: settings) ? 0.7 : 0.35))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(timerEngine.pendingExpiries.count > 1
            ? "\(expiry.timer.label) finished, 1 of \(timerEngine.pendingExpiries.count)"
            : "\(expiry.timer.label) finished")
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityLabel(label)
        .help(label)
    }

    private func caption(for expiry: PendingExpiry, at date: Date) -> String {
        let ago = MenuBarCountdown.finishedAgoText(since: expiry.dueAt, at: date)
        let caption = ago.prefix(1).uppercased() + ago.dropFirst()
        let count = timerEngine.pendingExpiries.count
        return count > 1 ? "\(caption) · 1 of \(count)" : caption
    }
}
