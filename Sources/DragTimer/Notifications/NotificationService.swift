import AppKit
import Combine
import Foundation
import UserNotifications

enum NotificationTimerAction: String {
    case snooze
    case markDone
    case restart
}

enum NotificationPermissionState: Equatable {
    case unavailable
    case checking
    case notDetermined
    case denied
    case authorized
    case provisional
}

final class NotificationService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var permissionState: NotificationPermissionState = .checking
    /// Whether a banner may show now. False during a meeting, where the
    /// notification still goes to Notification Center. May be asked off the
    /// main thread.
    var mayShowBanner: () -> Bool = { true }

    private let center: UNUserNotificationCenter?
    /// One per scheduled timer, a moment before it is due. See `armBannerCheck`.
    private var bannerChecks: [UUID: DispatchSourceTimer] = [:]
    private var actionHandler: ((UUID, NotificationTimerAction) -> Void)?
    private var queuedResponses: [(UUID, NotificationTimerAction)] = []

    private static let categoryIdentifier = "DRAG_TIMER_EXPIRED"
    private static let timerIDKey = "timerID"
    static let systemSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
    )!

    init(center: UNUserNotificationCenter? = nil) {
        if let center {
            self.center = center
        } else if Bundle.main.bundleURL.pathExtension == "app" {
            // UNUserNotificationCenter requires an application bundle. Keep
            // the engine usable under `swift run`; the packaged app enables
            // this OS-delivered second alert channel automatically.
            self.center = .current()
        } else {
            self.center = nil
        }
        super.init()
        self.center?.delegate = self
        registerActions()
        refreshAuthorizationStatus()
    }

    func setActionHandler(_ handler: @escaping (UUID, NotificationTimerAction) -> Void) {
        actionHandler = handler
        let responses = queuedResponses
        queuedResponses.removeAll()
        for (timerID, action) in responses {
            handler(timerID, action)
        }
    }

    func requestAuthorization() {
        guard let center else {
            permissionState = .unavailable
            return
        }
        center.requestAuthorization(options: [.alert, .badge, .sound]) { [weak self] _, _ in
            self?.refreshAuthorizationStatus()
        }
    }

    func refreshAuthorizationStatus() {
        guard let center else {
            permissionState = .unavailable
            return
        }
        center.getNotificationSettings { [weak self] settings in
            let state = Self.permissionState(for: settings.authorizationStatus)
            DispatchQueue.main.async {
                self?.permissionState = state
            }
        }
    }

    func openSystemSettings() {
        NSWorkspace.shared.open(Self.systemSettingsURL)
    }

    static func permissionState(for status: UNAuthorizationStatus) -> NotificationPermissionState {
        switch status {
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .authorized:
            return .authorized
        case .provisional:
            return .provisional
        @unknown default:
            return .unavailable
        }
    }

    /// How long before a timer is due its banner is decided.
    static let bannerCheckLead: TimeInterval = 2

    func schedule(_ timer: TimerRecord) {
        guard center != nil else { return }
        remove(timerID: timer.id)
        guard timer.notify else { return }
        add(timer, withBanner: true)
        armBannerCheck(for: timer)
    }

    func remove(timerID: UUID) {
        bannerChecks.removeValue(forKey: timerID)?.cancel()
        guard let center else { return }
        center.removePendingNotificationRequests(withIdentifiers: [identifier(for: timerID)])
    }

    /// Nil when the timer is too close to due for the check to help.
    static func bannerCheckDelay(until fireDate: Date, now: Date) -> TimeInterval? {
        let remaining = fireDate.timeIntervalSince(now)
        guard remaining > 0.25 else { return nil }
        return max(0, remaining - bannerCheckLead)
    }

    private func add(_ timer: TimerRecord, withBanner: Bool) {
        guard let center else { return }
        let interval = max(1, timer.fireDate.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(
            identifier: identifier(for: timer.id),
            content: Self.content(for: timer, withBanner: withBanner),
            trigger: trigger
        )
        center.add(request) { _ in }
    }

    /// macOS shows a scheduled notification by itself, asking
    /// `willPresent` only while the app is frontmost, which a menu-bar app
    /// almost never is. So just before a timer is due, during a meeting, its
    /// notification is swapped for a passive one: into Notification Center,
    /// with no banner and no sound. With the app closed nothing checks, and
    /// the notification shows as scheduled.
    private func armBannerCheck(for timer: TimerRecord) {
        guard let delay = Self.bannerCheckDelay(until: timer.fireDate, now: Date()) else { return }
        let check = DispatchSource.makeTimerSource(queue: .main)
        // Wall time, so a Mac that sleeps through it checks on waking.
        check.schedule(wallDeadline: .now() + delay)
        check.setEventHandler { [weak self, weak check] in
            guard let self, let check,
                  let armed = bannerChecks[timer.id], armed === check else { return }
            bannerChecks[timer.id] = nil
            check.cancel()
            guard timer.fireDate.timeIntervalSinceNow > 0.25, !mayShowBanner() else { return }
            add(timer, withBanner: false)
        }
        bannerChecks[timer.id] = check
        check.resume()
    }

    private func identifier(for timerID: UUID) -> String {
        "com.dragtimer.timer.\(timerID.uuidString)"
    }

    static func content(for timer: TimerRecord, withBanner: Bool) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Timer finished"
        content.body = timer.label
        content.sound = withBanner ? .default : nil
        content.interruptionLevel = withBanner ? .active : .passive
        content.categoryIdentifier = Self.categoryIdentifier
        content.userInfo[Self.timerIDKey] = timer.id.uuidString
        return content
    }

    private func registerActions() {
        guard let center else { return }
        let actions = [
            UNNotificationAction(identifier: NotificationTimerAction.snooze.rawValue, title: "Snooze"),
            UNNotificationAction(identifier: NotificationTimerAction.markDone.rawValue, title: "Mark done"),
            UNNotificationAction(identifier: NotificationTimerAction.restart.rawValue, title: "Restart")
        ]
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: Self.categoryIdentifier,
                actions: actions,
                intentIdentifiers: []
            )
        ])
    }

    /// During a meeting the banner is left out either way: with Alert during
    /// meetings off nothing should show, and with it on the floating alert
    /// shows instead, even while macOS hides banners for screen sharing.
    static func presentationOptions(mayShowBanner: Bool) -> UNNotificationPresentationOptions {
        mayShowBanner ? [.banner, .list] : [.list]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // The app is running whenever this delegate is called, so the in-app
        // AudioAlertPlayer already provides the sound. Presenting the
        // notification's own sound on top of it would double the alert.
        completionHandler(Self.presentationOptions(mayShowBanner: mayShowBanner()))
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        defer { completionHandler() }
        guard let rawTimerID = response.notification.request.content.userInfo[Self.timerIDKey] as? String,
              let timerID = UUID(uuidString: rawTimerID),
              let action = NotificationTimerAction(rawValue: response.actionIdentifier) else {
            return
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let actionHandler {
                actionHandler(timerID, action)
            } else {
                queuedResponses.append((timerID, action))
            }
        }
    }
}
