import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let notificationService = NotificationService()
    private let meetingDetector: MeetingDetecting = SystemMeetingDetector()
    private lazy var timerEngine = TimerEngine(
        persistence: .defaultStore,
        notificationService: notificationService,
        audioPlayer: AudioAlertPlayer(),
        shouldFirePastDueOnWake: { [weak settings] in
            settings?.firePastDueOnWake ?? true
        },
        alertContext: { [weak settings, meetingDetector] in
            AlertContext.resolve(
                inMeeting: meetingDetector.isInMeeting(),
                alertsDuringMeetings: settings?.alertsDuringMeetings ?? false
            )
        }
    )
    private var idleSleepGuard: IdleSleepGuard?
    private var floatingAlertController: FloatingAlertController?
    private lazy var updateChecker = UpdateChecker(settings: settings)

    private var statusItemController: StatusItemController?
    private var popoverController: TimerPopoverController?
    private var settingsWindowController: SettingsWindowController?
    private var historyWindowController: HistoryWindowController?
    private lazy var welcome = WelcomePresenter(settings: settings) { [weak self] in
        self?.statusItemController?.openPopover()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = EditShortcutsMenu.make()
        notificationService.mayShowBanner = { [meetingDetector] in
            !meetingDetector.isInMeeting()
        }
        idleSleepGuard = IdleSleepGuard(timerEngine: timerEngine, settings: settings)
        floatingAlertController = FloatingAlertController(timerEngine: timerEngine, settings: settings)
        let popoverController = TimerPopoverController(
            timerEngine: timerEngine,
            settings: settings,
            updateChecker: updateChecker,
            onOpenSettings: { [weak self] in
                self?.showSettings()
            },
            onOpenHistory: { [weak self] in
                self?.showHistory()
            },
            onOpenWelcome: { [weak self] in
                self?.welcome.show()
            },
            onPopoverVisibilityChanged: { [weak self] isVisible in
                self?.statusItemController?.setPopoverVisible(isVisible)
            }
        )
        self.popoverController = popoverController

        statusItemController = StatusItemController(
            timerEngine: timerEngine,
            settings: settings,
            onPopoverRequested: { [weak popoverController] view, positioningRect in
                popoverController?.toggle(relativeTo: view, positioningRect: positioningRect)
            },
            onPopoverAnchorChanged: { [weak popoverController] view, _ in
                popoverController?.anchorDidChange(in: view)
            },
            onOpenSettings: { [weak self] in self?.showSettings() },
            onOpenHistory: { [weak self] in self?.showHistory() },
            onOpenWelcome: { [weak self] in self?.welcome.show() }
        )

        welcome.offerAtLaunch()
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await self?.updateChecker.checkIfNeeded()
        }

    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !QuitConfirmation.isSessionEnding(NSAppleEventManager.shared().currentAppleEvent),
              let message = QuitConfirmation.message(
                  for: timerEngine.timers,
                  notificationsAllowed: [.authorized, .provisional].contains(notificationService.permissionState)
              ) else { return .terminateNow }
        return QuitConfirmation.confirm(message) ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        timerEngine.flushPersistence()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        notificationService.refreshAuthorizationStatus()
    }

    private func showSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                settings: settings,
                updateChecker: updateChecker,
                notificationService: notificationService
            )
        }
        settingsWindowController?.showWindow(nil)
    }

    private func showHistory() {
        if historyWindowController == nil {
            historyWindowController = HistoryWindowController(timerEngine: timerEngine)
        }
        historyWindowController?.showWindow(nil)
    }

}
