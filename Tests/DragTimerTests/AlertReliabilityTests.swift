import AppKit
import UserNotifications
import XCTest
@testable import DragTimer

final class AlertReliabilityTests: XCTestCase {
    // MARK: Loop by default, and presets that follow the default alert

    func testNewInstallLoopsAndItsPresetsFollowTheDefaultAlert() {
        let fixture = makeDefaults()
        defer { fixture.cleanup() }

        let settings = AppSettings(defaults: fixture.defaults)

        XCTAssertTrue(settings.defaultLoop)
        XCTAssertFalse(settings.quickStartPresets.isEmpty)
        XCTAssertTrue(settings.quickStartPresets.allSatisfy(\.usesDefaultAlert))
        XCTAssertTrue(settings.quickStartPresets.allSatisfy(\.alert.loop))
    }

    func testAnOldAlertThatWasNeverChangedStartsLoopingWithItsPresets() throws {
        let fixture = makeDefaults()
        defer { fixture.cleanup() }
        let custom = UUID()
        try store([
            "defaultSoundName": "Glass", "defaultVolume": 0.8, "defaultLoop": false,
            "defaultNotificationsEnabled": true, "defaultSnoozeMinutes": 5, "defaultSpeaksName": false,
            "quickStartPresets": [
                legacyPreset(minutes: 5, alert: legacyFactoryAlert),
                legacyPreset(id: custom, minutes: 10, alert: alert(sound: "Submarine"))
            ]
        ], in: fixture.defaults)

        let settings = AppSettings(defaults: fixture.defaults)

        XCTAssertTrue(settings.defaultLoop)
        XCTAssertTrue(settings.quickStartPresets[0].usesDefaultAlert)
        XCTAssertTrue(settings.quickStartPresets[0].alert.loop)
        // An alert given to one preset is its own.
        let kept = try XCTUnwrap(settings.quickStartPresets.first { $0.id == custom })
        XCTAssertFalse(kept.usesDefaultAlert)
        XCTAssertEqual(kept.alert.soundName, "Submarine")
        XCTAssertFalse(kept.alert.loop)
    }

    func testAnAlertChosenByHandKeepsItsLoopSetting() throws {
        let fixture = makeDefaults()
        defer { fixture.cleanup() }
        try store([
            "defaultSoundName": "Ping", "defaultVolume": 0.8, "defaultLoop": false,
            "defaultNotificationsEnabled": true, "defaultSnoozeMinutes": 5,
            "quickStartPresets": [
                legacyPreset(minutes: 5, alert: legacyFactoryAlert),
                legacyPreset(minutes: 10, alert: alert(sound: "Ping"))
            ]
        ], in: fixture.defaults)

        let settings = AppSettings(defaults: fixture.defaults)

        XCTAssertFalse(settings.defaultLoop)
        // Both were made from a default alert, the old factory one or the
        // one saved, and now both follow the defaults.
        XCTAssertTrue(settings.quickStartPresets.allSatisfy(\.usesDefaultAlert))
        XCTAssertEqual(settings.quickStartPresets.map(\.alert.soundName), ["Ping", "Ping"])
    }

    func testPresetsMadeUnderOldDefaultsPickUpTheCurrentDefaults() throws {
        // Defaults changed to Ping, loop and spoken name after the presets
        // were made with the old factory alert.
        let fixture = makeDefaults()
        defer { fixture.cleanup() }
        try store([
            "defaultSoundName": "Ping", "defaultVolume": 0.8, "defaultLoop": true,
            "defaultNotificationsEnabled": true, "defaultSnoozeMinutes": 5, "defaultSpeaksName": true,
            "quickStartPresets": [legacyPreset(minutes: 5, alert: legacyFactoryAlert)]
        ], in: fixture.defaults)

        let preset = try XCTUnwrap(AppSettings(defaults: fixture.defaults).quickStartPresets.first)

        XCTAssertTrue(preset.usesDefaultAlert)
        XCTAssertEqual(preset.alert, PresetAlertOptions(
            soundName: "Ping", volume: 0.8, loop: true, notify: true, snoozeMinutes: 5, speaksName: true
        ))
    }

    func testTheMigrationRunsOnceAndLaterChoicesStay() throws {
        let fixture = makeDefaults()
        defer { fixture.cleanup() }
        try store(["hapticsEnabled": false], in: fixture.defaults)

        let first = AppSettings(defaults: fixture.defaults)
        XCTAssertTrue(first.defaultLoop)
        first.defaultLoop = false
        var ownAlert = try XCTUnwrap(first.quickStartPresets.first)
        ownAlert.usesDefaultAlert = false
        first.updatePreset(ownAlert)

        let second = AppSettings(defaults: fixture.defaults)
        XCTAssertFalse(second.defaultLoop)
        XCTAssertFalse(second.quickStartPresets[0].usesDefaultAlert)
        XCTAssertTrue(second.quickStartPresets.dropFirst().allSatisfy(\.usesDefaultAlert))
    }

    func testRunningAnOlderBuildDoesNotRunTheMigrationAgain() throws {
        let fixture = makeDefaults()
        defer { fixture.cleanup() }
        let settings = AppSettings(defaults: fixture.defaults)
        // Back to exactly the old factory alert, by hand.
        settings.defaultLoop = false

        // A build from before 1.8 rewrites the settings with only the fields
        // it knows.
        let data = try XCTUnwrap(fixture.defaults.data(forKey: storageKey))
        var saved = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["keepsMacAwakeDuringTimers", "alertsDuringMeetings"] {
            saved[key] = nil
        }
        saved["quickStartPresets"] = (saved["quickStartPresets"] as? [[String: Any]])?.map {
            $0.filter { $0.key != "usesDefaultAlert" }
        }
        try store(saved, in: fixture.defaults)

        let reopened = AppSettings(defaults: fixture.defaults)
        XCTAssertFalse(reopened.defaultLoop)
        XCTAssertTrue(reopened.quickStartPresets.allSatisfy { !$0.alert.loop })
    }

    func testChangingADefaultReachesOnlyPresetsThatFollowIt() throws {
        let fixture = makeDefaults()
        defer { fixture.cleanup() }
        let settings = AppSettings(defaults: fixture.defaults)
        var own = try XCTUnwrap(settings.quickStartPresets.first)
        own.usesDefaultAlert = false
        own.alert.soundName = "Hero"
        settings.updatePreset(own)

        settings.defaultSoundName = "Submarine"
        settings.defaultSpeaksName = true
        settings.defaultVolume = 0.5

        XCTAssertEqual(settings.quickStartPresets[0].alert.soundName, "Hero")
        for preset in settings.quickStartPresets.dropFirst() {
            XCTAssertEqual(preset.alert, settings.defaultAlert)
        }
        XCTAssertEqual(settings.quickStartPresets[1].timerTemplate().options.soundName, "Submarine")
        // And it is saved that way.
        XCTAssertEqual(
            AppSettings(defaults: fixture.defaults).quickStartPresets.map(\.alert),
            settings.quickStartPresets.map(\.alert)
        )
    }

    func testAPresetSavedToFollowTheDefaultsTakesThemWhateverItCarried() {
        let fixture = makeDefaults()
        defer { fixture.cleanup() }
        let settings = AppSettings(defaults: fixture.defaults)

        settings.addPreset(QuickStartPreset(duration: 120, alert: presetAlert(sound: "Frog"), usesDefaultAlert: true))
        XCTAssertEqual(settings.quickStartPresets.last?.alert, settings.defaultAlert)
        settings.restoreDefaultPresets()

        XCTAssertTrue(settings.quickStartPresets.allSatisfy { $0.usesDefaultAlert && $0.alert == settings.defaultAlert })
    }

    func testAPresetSavedBeforeThe18FlagDecodesAsItsOwnAlert() throws {
        var json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(QuickStartPreset(duration: 60))) as? [String: Any]
        )
        json.removeValue(forKey: "usesDefaultAlert")
        let decoded = try JSONDecoder().decode(
            QuickStartPreset.self,
            from: JSONSerialization.data(withJSONObject: json)
        )
        XCTAssertFalse(decoded.usesDefaultAlert)
        XCTAssertTrue(try roundTrip(QuickStartPreset(duration: 60, usesDefaultAlert: true)).usesDefaultAlert)
    }

    // MARK: Keeping the Mac awake

    func testIdleSleepIsHeldOffOnlyForATimerThatCanEndOrAnAlertSounding() {
        let running = TimerRecord(fireDate: Date().addingTimeInterval(60), options: TimerOptions(label: "Tea"))
        var paused = running
        paused.pausedRemaining = 30

        XCTAssertTrue(IdleSleepGuard.blocksIdleSleep(enabled: true, timers: [paused, running], alertIsSounding: false))
        XCTAssertFalse(IdleSleepGuard.blocksIdleSleep(enabled: true, timers: [paused], alertIsSounding: false))
        XCTAssertFalse(IdleSleepGuard.blocksIdleSleep(enabled: true, timers: [], alertIsSounding: false))
        XCTAssertTrue(IdleSleepGuard.blocksIdleSleep(enabled: true, timers: [], alertIsSounding: true))
        XCTAssertFalse(IdleSleepGuard.blocksIdleSleep(enabled: false, timers: [running], alertIsSounding: true))
    }

    @MainActor
    func testTheGuardFollowsTimersAndTheSetting() {
        let fixture = makeEngine()
        defer { fixture.cleanup() }
        let defaults = makeDefaults()
        defer { defaults.cleanup() }
        let settings = AppSettings(defaults: defaults.defaults)
        let blocker = BlockerSpy()
        let guardian = IdleSleepGuard(timerEngine: fixture.engine, settings: settings, blocker: blocker)
        defer { withExtendedLifetime(guardian) {} }
        XCTAssertEqual(blocker.calls, [false])

        let timer = fixture.engine.createTimer(duration: 60, options: TimerOptions(label: "Tea"))
        XCTAssertEqual(blocker.calls.last, true)
        fixture.engine.pause(id: timer.id)
        XCTAssertEqual(blocker.calls.last, false)
        fixture.engine.resume(id: timer.id)
        XCTAssertEqual(blocker.calls.last, true)
        settings.keepsMacAwakeDuringTimers = false
        XCTAssertEqual(blocker.calls.last, false)
        settings.keepsMacAwakeDuringTimers = true
        XCTAssertEqual(blocker.calls.last, true)
        fixture.engine.cancel(id: timer.id)
        XCTAssertEqual(blocker.calls, [false, true, false, true, false, true, false])
    }

    // MARK: Quitting with timers running

    func testQuitAsksOnlyWhenATimerCouldEndWhileClosed() {
        let running = TimerRecord(fireDate: Date().addingTimeInterval(60), options: TimerOptions(label: "Tea"))
        var paused = running
        paused.pausedRemaining = 30

        XCTAssertNil(QuitConfirmation.message(for: [], notificationsAllowed: true))
        XCTAssertNil(QuitConfirmation.message(for: [paused], notificationsAllowed: true))
        XCTAssertEqual(
            QuitConfirmation.message(for: [running, paused], notificationsAllowed: true)?.title,
            "Quit with \u{201C}Tea\u{201D} running?"
        )
    }

    func testQuitSaysWhatWillStillAlert() throws {
        let notified = TimerRecord(fireDate: Date().addingTimeInterval(60), options: TimerOptions(label: "Tea"))
        let silent = TimerRecord(fireDate: Date().addingTimeInterval(90), options: TimerOptions(label: "Eggs", notify: false))

        let one = try XCTUnwrap(QuitConfirmation.message(for: [notified], notificationsAllowed: true))
        XCTAssertTrue(one.body.contains("macOS will still show a notification when it ends"))
        XCTAssertTrue(one.body.hasSuffix("It keeps counting and comes back when you open Drag Timer again."))

        let both = try XCTUnwrap(QuitConfirmation.message(for: [notified, notified], notificationsAllowed: true))
        XCTAssertEqual(both.title, "Quit with 2 timers running?")
        XCTAssertTrue(both.body.contains("when each one ends"))

        let mixed = try XCTUnwrap(QuitConfirmation.message(for: [notified, silent], notificationsAllowed: true))
        XCTAssertTrue(mixed.body.contains("Only timers with notifications on"))

        let refused = try XCTUnwrap(QuitConfirmation.message(for: [notified], notificationsAllowed: false))
        XCTAssertTrue(refused.body.hasPrefix("While Drag Timer is closed, nothing will alert you when it ends."))
    }

    func testLoggingOutOrShuttingDownIsNeverHeldUp() {
        func quitEvent(reason: OSType?) -> NSAppleEventDescriptor {
            let event = NSAppleEventDescriptor(
                eventClass: AEEventClass(kCoreEventClass),
                eventID: AEEventID(kAEQuitApplication),
                targetDescriptor: nil,
                returnID: AEReturnID(kAutoGenerateReturnID),
                transactionID: AETransactionID(kAnyTransactionID)
            )
            if let reason {
                event.setAttribute(NSAppleEventDescriptor(enumCode: reason), forKeyword: AEKeyword(kAEQuitReason))
            }
            return event
        }

        XCTAssertFalse(QuitConfirmation.isSessionEnding(nil))
        XCTAssertFalse(QuitConfirmation.isSessionEnding(quitEvent(reason: nil)))
        XCTAssertTrue(QuitConfirmation.isSessionEnding(quitEvent(reason: kAEShutDown)))
        XCTAssertTrue(QuitConfirmation.isSessionEnding(quitEvent(reason: kAEReallyLogOut)))
        XCTAssertTrue(QuitConfirmation.isSessionEnding(quitEvent(reason: kAERestart)))
    }

    // MARK: Meetings

    func testWhatCountsAsAMeeting() {
        XCTAssertEqual(AlertContext.resolve(inMeeting: false, alertsDuringMeetings: true), .normal)
        XCTAssertEqual(AlertContext.resolve(inMeeting: true, alertsDuringMeetings: false), .meetingQuiet)
        XCTAssertEqual(AlertContext.resolve(inMeeting: true, alertsDuringMeetings: true), .meetingForced)

        XCTAssertTrue(SystemMeetingDetector.countsAsMeeting(bundleID: "us.zoom.xos"))
        XCTAssertTrue(SystemMeetingDetector.countsAsMeeting(bundleID: "com.google.Chrome.helper"))
        XCTAssertTrue(SystemMeetingDetector.countsAsMeeting(bundleID: "com.apple.FaceTime"))
        XCTAssertTrue(SystemMeetingDetector.countsAsMeeting(bundleID: "com.apple.WebKit.GPU"))
        XCTAssertFalse(SystemMeetingDetector.countsAsMeeting(bundleID: "com.apple.corespeechd"))
        XCTAssertFalse(SystemMeetingDetector.countsAsMeeting(bundleID: nil))
    }

    func testNoBannerDuringAMeeting() {
        XCTAssertEqual(NotificationService.presentationOptions(mayShowBanner: true), [.banner, .list])
        XCTAssertEqual(NotificationService.presentationOptions(mayShowBanner: false), [.list])
    }

    func testAMeetingNotificationGoesToTheListWithNoBannerOrSound() {
        let timer = TimerRecord(fireDate: Date(), options: TimerOptions(label: "Tea"))

        let usual = NotificationService.content(for: timer, withBanner: true)
        XCTAssertEqual(usual.interruptionLevel, .active)
        XCTAssertNotNil(usual.sound)

        let quiet = NotificationService.content(for: timer, withBanner: false)
        XCTAssertEqual(quiet.interruptionLevel, .passive)
        XCTAssertNil(quiet.sound)
        XCTAssertEqual(quiet.body, "Tea")
        XCTAssertEqual(quiet.categoryIdentifier, usual.categoryIdentifier)
    }

    func testTheBannerIsDecidedJustBeforeTheTimerIsDue() {
        let now = Date()
        XCTAssertEqual(NotificationService.bannerCheckDelay(until: now.addingTimeInterval(60), now: now), 58)
        XCTAssertEqual(NotificationService.bannerCheckDelay(until: now.addingTimeInterval(1), now: now), 0)
        XCTAssertNil(NotificationService.bannerCheckDelay(until: now.addingTimeInterval(0.2), now: now))
        XCTAssertNil(NotificationService.bannerCheckDelay(until: now.addingTimeInterval(-5), now: now))
    }

    @MainActor
    func testInAQuietMeetingTheSoundPlaysOnceWithoutItsName() {
        let fixture = makeEngine(context: .meetingQuiet)
        defer { fixture.cleanup() }
        fixture.engine.createTimer(duration: 60, options: TimerOptions(label: "Tea", loop: true, speaksName: true))
        fixture.engine.createTimer(duration: 60, options: TimerOptions(label: "Eggs", loop: true))
        fixture.clock.date.addTimeInterval(61)

        fixture.engine.processExpiries()

        XCTAssertEqual(fixture.audio.played.count, 1)
        XCTAssertEqual(fixture.audio.played.first?.loop, false)
        XCTAssertEqual(fixture.audio.played.first?.speaksName, false)
        XCTAssertFalse(fixture.engine.showsFloatingAlert)
        // The single pass ends the alert; nothing else is owed a turn.
        fixture.audio.finish()
        XCTAssertNil(fixture.engine.activeAlert)
        XCTAssertEqual(fixture.audio.played.count, 1)
        // The timers themselves keep their alert for a snooze.
        let child = fixture.engine.snoozeExpiry(id: fixture.engine.pendingExpiries[0].id)
        XCTAssertEqual(child?.loop, true)
    }

    @MainActor
    func testAQueuedAlertAsksAgainWhetherTheMeetingIsOn() {
        let fixture = makeEngine(context: .normal)
        defer { fixture.cleanup() }
        fixture.engine.createTimer(duration: 60, options: TimerOptions(label: "Tea", speaksName: true))
        fixture.engine.createTimer(duration: 62, options: TimerOptions(label: "Eggs", loop: true))
        fixture.clock.date.addTimeInterval(61)
        fixture.engine.processExpiries()
        fixture.clock.date.addTimeInterval(2)
        fixture.engine.processExpiries()
        XCTAssertEqual(fixture.audio.played.map(\.label), ["Tea"])

        fixture.context.value = .meetingQuiet
        fixture.audio.finish()

        XCTAssertEqual(fixture.audio.played.map(\.label), ["Tea", "Eggs"])
        XCTAssertEqual(fixture.audio.played.last?.loop, false)
    }

    @MainActor
    func testAForcedMeetingAlertRingsInFullAndAsksForTheFloatingAlert() {
        let fixture = makeEngine(context: .meetingForced)
        defer { fixture.cleanup() }
        fixture.engine.createTimer(duration: 60, options: TimerOptions(label: "Tea", loop: true))
        fixture.engine.createTimer(duration: 60, options: TimerOptions(label: "Eggs"))
        fixture.clock.date.addTimeInterval(61)

        fixture.engine.processExpiries()

        XCTAssertTrue(fixture.engine.showsFloatingAlert)
        XCTAssertEqual(fixture.audio.played.first?.loop, true)
        fixture.engine.markExpiryDone(id: fixture.engine.pendingExpiries[0].id)
        XCTAssertTrue(fixture.engine.showsFloatingAlert)
        fixture.engine.markExpiryDone(id: fixture.engine.pendingExpiries[0].id)
        XCTAssertFalse(fixture.engine.showsFloatingAlert)
    }

    @MainActor
    func testTheFloatingAlertCanBeHiddenAndStaysAwayOutsideMeetings() {
        let fixture = makeEngine(context: .meetingForced)
        defer { fixture.cleanup() }
        fixture.engine.createTimer(duration: 60, options: TimerOptions(label: "Tea"))
        fixture.clock.date.addTimeInterval(61)
        fixture.engine.processExpiries()

        fixture.engine.dismissFloatingAlert()
        XCTAssertFalse(fixture.engine.showsFloatingAlert)
        XCTAssertEqual(fixture.engine.pendingExpiries.count, 1)

        fixture.context.value = .normal
        fixture.engine.createTimer(duration: 60, options: TimerOptions(label: "Eggs"))
        fixture.clock.date.addTimeInterval(61)
        fixture.engine.processExpiries()
        XCTAssertFalse(fixture.engine.showsFloatingAlert)
    }

    // MARK: Helpers

    private let storageKey = "DragTimer.AppSettings.v1"

    private var legacyFactoryAlert: [String: Any] { alert(sound: "Glass") }

    private func alert(sound: String) -> [String: Any] {
        ["soundName": sound, "volume": 0.8, "loop": false, "notify": true, "snoozeMinutes": 5, "speaksName": false]
    }

    private func presetAlert(sound: String) -> PresetAlertOptions {
        PresetAlertOptions(soundName: sound, volume: 0.8, loop: false, notify: true, snoozeMinutes: 5)
    }

    private func legacyPreset(id: UUID = UUID(), minutes: Int, alert: [String: Any]) -> [String: Any] {
        [
            "id": id.uuidString,
            "duration": minutes * 60,
            "label": "",
            "alert": alert,
            "identity": ["color": "blue", "symbolName": "clock"]
        ]
    }

    private func store(_ settings: [String: Any], in defaults: UserDefaults) throws {
        defaults.set(try JSONSerialization.data(withJSONObject: settings), forKey: storageKey)
    }

    private func roundTrip<T: Codable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    }

    private func makeDefaults() -> (defaults: UserDefaults, cleanup: () -> Void) {
        let suite = "DragTimerAlertTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (defaults, { defaults.removePersistentDomain(forName: suite) })
    }

    @MainActor
    private func makeEngine(context: AlertContext = .normal) -> EngineFixture {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DragTimerAlertTests-\(UUID().uuidString)", isDirectory: true)
        let clock = Clock(Date(timeIntervalSinceReferenceDate: 10_000))
        let audio = AudioSpy()
        let contextBox = Box(context)
        let engine = TimerEngine(
            persistence: TimerPersistence(fileURL: directory.appendingPathComponent("timers.json")),
            notificationService: NotificationService(center: nil),
            audioPlayer: audio,
            alertContext: { contextBox.value },
            now: { clock.date }
        )
        return EngineFixture(
            engine: engine,
            clock: clock,
            audio: audio,
            context: contextBox,
            cleanup: { try? FileManager.default.removeItem(at: directory) }
        )
    }

    private struct EngineFixture {
        let engine: TimerEngine
        let clock: Clock
        let audio: AudioSpy
        let context: Box<AlertContext>
        let cleanup: () -> Void
    }

    private final class Clock {
        var date: Date
        init(_ date: Date) { self.date = date }
    }

    private final class Box<Value> {
        var value: Value
        init(_ value: Value) { self.value = value }
    }

    private final class AudioSpy: AudioAlertPlaying {
        var played: [TimerRecord] = []
        private var finished: (() -> Void)?
        func play(timer: TimerRecord) { played.append(timer) }
        func stop() {}
        func setPlaybackFinishedHandler(_ handler: @escaping () -> Void) { finished = handler }
        func finish() { finished?() }
    }

    private final class BlockerSpy: IdleSleepBlocking {
        var calls: [Bool] = []
        func setBlocksIdleSleep(_ blocks: Bool) { calls.append(blocks) }
    }
}
