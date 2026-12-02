import Combine
import Foundation

protocol IdleSleepBlocking: AnyObject {
    func setBlocksIdleSleep(_ blocks: Bool)
}

/// Asks macOS not to idle-sleep, as `caffeinate -i` does. The display can
/// still sleep, and closing the lid still puts the Mac to sleep.
final class ProcessActivityIdleSleepBlocker: IdleSleepBlocking {
    private var activity: NSObjectProtocol?

    func setBlocksIdleSleep(_ blocks: Bool) {
        if blocks, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .idleSystemSleepDisabled,
                reason: "A Drag Timer timer is running"
            )
        } else if !blocks, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }
}

/// A sleeping Mac cannot ring: a timer that ends while it sleeps waits for
/// the next wake. On battery a Mac can idle-sleep a minute after the last
/// key press, well inside most timers, so idle sleep is held off while one
/// is counting down or an alert is sounding.
final class IdleSleepGuard {
    private var observation: AnyCancellable?

    init(
        timerEngine: TimerEngine,
        settings: AppSettings,
        blocker: IdleSleepBlocking = ProcessActivityIdleSleepBlocker()
    ) {
        observation = Publishers.CombineLatest3(
            timerEngine.$timers,
            timerEngine.$activeAlert,
            settings.$keepsMacAwakeDuringTimers
        )
        .map { timers, activeAlert, enabled in
            Self.blocksIdleSleep(enabled: enabled, timers: timers, alertIsSounding: activeAlert != nil)
        }
        .removeDuplicates()
        .sink { blocker.setBlocksIdleSleep($0) }
    }

    /// A paused timer cannot end, so it does not keep the Mac awake.
    static func blocksIdleSleep(enabled: Bool, timers: [TimerRecord], alertIsSounding: Bool) -> Bool {
        enabled && (alertIsSounding || timers.contains { !$0.isPaused })
    }
}
