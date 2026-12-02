import Combine
import Foundation

enum MenuBarDisplayMode: String, Codable, CaseIterable, Identifiable {
    case deadline
    case count
    case pinned
    case ring

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .deadline: return "Deadline"
        case .count: return "Count"
        case .pinned: return "Pinned"
        case .ring: return "Ring"
        }
    }
}

enum CountdownScale: String, Codable, CaseIterable, Identifiable {
    case standard
    case large
    case extraLarge

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .standard: return "Default"
        case .large: return "Large"
        case .extraLarge: return "Extra large"
        }
    }
    var factor: Double {
        switch self {
        case .standard: return 1
        case .large: return 1.15
        case .extraLarge: return 1.3
        }
    }
}

enum ContrastMode: String, Codable, CaseIterable, Identifiable {
    case system
    case alwaysOn

    var id: String { rawValue }
    var displayName: String { self == .system ? "Follow system" : "Always on" }
}

enum UrgentThreshold: Int, Codable, CaseIterable, Identifiable {
    case off = 0
    case oneMinute = 60
    case threeMinutes = 180
    case fiveMinutes = 300
    case tenMinutes = 600

    var id: Int { rawValue }
    var displayName: String {
        switch self {
        case .off: return "Off"
        case .oneMinute: return "1 minute"
        case .threeMinutes: return "3 minutes"
        case .fiveMinutes: return "5 minutes"
        case .tenMinutes: return "10 minutes"
        }
    }
}

final class AppSettings: ObservableObject {
    /// All fields remain optional in storage so adding a setting never makes an
    /// existing settings blob undecodable. Runtime properties are normalized.
    private struct StoredSettings: Codable {
        var preset: FeelPreset?
        var physics: DragPhysicsSettings?
        var hapticsEnabled: Bool?
        var snapDuringDrag: Bool?
        var defaultSoundName: String?
        var defaultVolume: Double?
        var defaultLoop: Bool?
        var defaultSpeaksName: Bool?
        var defaultNotificationsEnabled: Bool?
        var defaultLabel: String?
        var defaultSnoozeMinutes: Int?
        var quickStartMinutes: [Int]?
        var quickStartPresets: [QuickStartPreset]?
        var routines: [TimerRoutine]?
        var askForLabelAfterDrag: Bool?
        var firePastDueOnWake: Bool?
        var menuBarDisplayMode: MenuBarDisplayMode?
        var pinnedTimerID: UUID?
        var showZeroCount: Bool?
        var countdownScale: CountdownScale?
        var contrastMode: ContrastMode?
        var urgentThreshold: UrgentThreshold?
        var automaticallyChecksForUpdates: Bool?
        var lastUpdateCheckAt: Date?
        var cachedUpdateTag: String?
        var cachedUpdateURLString: String?
        var dismissedReleaseTag: String?
        var hasSeenWelcome: Bool?
        var keepsMacAwakeDuringTimers: Bool?
        var alertsDuringMeetings: Bool?
    }

    private let defaults: UserDefaults

    /// True only for the launch that found no saved settings at all, so an
    /// update never looks like a first run.
    let isFirstLaunch: Bool
    private let storageKey = "DragTimer.AppSettings.v1"
    /// Kept apart from the settings, which builds before 1.8 save again
    /// without the fields they don't know. Opening one of those must not
    /// make the one-time alert migration run a second time.
    private static let alertDefaultsRevisionKey = "DragTimer.alertDefaultsRevision"

    @Published var preset: FeelPreset { didSet { persist() } }
    @Published var physics: DragPhysicsSettings { didSet { persist() } }
    @Published var hapticsEnabled: Bool { didSet { persist() } }
    @Published var snapDuringDrag: Bool { didSet { persist() } }
    @Published var defaultSoundName: String { didSet { defaultAlertDidChange() } }
    @Published var defaultVolume: Double { didSet { defaultAlertDidChange() } }
    @Published var defaultLoop: Bool { didSet { defaultAlertDidChange() } }
    @Published var defaultSpeaksName: Bool { didSet { defaultAlertDidChange() } }
    @Published var defaultNotificationsEnabled: Bool { didSet { defaultAlertDidChange() } }
    @Published var defaultLabel: String { didSet { persist() } }
    @Published var defaultSnoozeMinutes: Int { didSet { defaultAlertDidChange() } }
    @Published private(set) var quickStartPresets: [QuickStartPreset]
    @Published private(set) var routines: [TimerRoutine]
    @Published var askForLabelAfterDrag: Bool { didSet { persist() } }
    @Published var firePastDueOnWake: Bool { didSet { persist() } }
    @Published var menuBarDisplayMode: MenuBarDisplayMode { didSet { persist() } }
    @Published var pinnedTimerID: UUID? { didSet { persist() } }
    @Published var showZeroCount: Bool { didSet { persist() } }
    @Published var countdownScale: CountdownScale { didSet { persist() } }
    @Published var contrastMode: ContrastMode { didSet { persist() } }
    @Published var urgentThreshold: UrgentThreshold { didSet { persist() } }
    @Published var automaticallyChecksForUpdates: Bool { didSet { persist() } }
    @Published var lastUpdateCheckAt: Date? { didSet { persist() } }
    @Published var cachedUpdateTag: String? { didSet { persist() } }
    @Published var cachedUpdateURLString: String? { didSet { persist() } }
    @Published var dismissedReleaseTag: String? { didSet { persist() } }
    /// Whether the guide has been put up on this Mac. Settings saved before
    /// there was a guide have not seen it either, so it opens once after an
    /// update as it does on a first launch.
    @Published var hasSeenWelcome: Bool { didSet { persist() } }
    /// Holds off idle sleep while a timer counts down, since a sleeping Mac
    /// cannot ring. The display can still sleep, and closing the lid still
    /// sleeps the Mac.
    @Published var keepsMacAwakeDuringTimers: Bool { didSet { persist() } }
    /// Off: a timer that ends during a meeting plays its sound once, with no
    /// banner and no spoken name. On: the full alert, plus a floating alert
    /// that shows even while the screen is shared.
    @Published var alertsDuringMeetings: Bool { didSet { persist() } }

    /// 1: loop became the default, and presets can follow the default alert.
    static let alertDefaultsRevision = 1
    static let defaultQuickStartMinutes = [5, 10, 15, 30, 60, 120, 180, 240]
    static let maximumDragDurationHoursRange = 4...24
    static let maximumPresetCount = 12

    var quickStartMinutes: [Int] {
        quickStartPresets.map { Int(($0.duration / 60).rounded()) }
    }

    var maximumDragDurationHours: Int {
        let hours = Int((physics.maximumDuration / (60 * 60)).rounded())
        return min(
            max(hours, Self.maximumDragDurationHoursRange.lowerBound),
            Self.maximumDragDurationHoursRange.upperBound
        )
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.data(forKey: storageKey)
            .flatMap { try? JSONDecoder().decode(StoredSettings.self, from: $0) }
        isFirstLaunch = defaults.data(forKey: storageKey) == nil

        let restoredPreset = stored?.preset ?? .snappy
        preset = restoredPreset
        var restoredPhysics = (stored?.physics ?? .forPreset(.snappy)).sanitized
        if restoredPhysics.snapTolerance == 12 {
            restoredPhysics.snapTolerance = 24
        }
        if restoredPhysics.mappingVersion != DragPhysicsSettings.currentMappingVersion {
            // The mapper now scrubs the detent ladder on a fixed ruler scale,
            // so feel parameters tuned against the old exponential mapping
            // would feel wrong. Re-derive them from the chosen preset; custom
            // settings keep their feel parameters since geometry is fixed.
            if restoredPreset != .custom {
                restoredPhysics = .forPreset(restoredPreset, basedOn: restoredPhysics)
            }
            restoredPhysics.mappingVersion = DragPhysicsSettings.currentMappingVersion
        }
        physics = restoredPhysics
        hapticsEnabled = stored?.hapticsEnabled ?? true
        snapDuringDrag = stored?.snapDuringDrag ?? true
        // The default alert as the build that saved these settings had it,
        // where a missing loop meant off.
        let savedDefaultAlert = PresetAlertOptions(
            soundName: stored?.defaultSoundName ?? AlertSound.glass.rawValue,
            volume: stored?.defaultVolume ?? 0.8,
            loop: stored?.defaultLoop ?? false,
            notify: stored?.defaultNotificationsEnabled ?? true,
            snoozeMinutes: stored?.defaultSnoozeMinutes ?? 5,
            speaksName: stored?.defaultSpeaksName ?? false
        )
        let predatesAlertRevision = stored != nil
            && defaults.integer(forKey: Self.alertDefaultsRevisionKey) < Self.alertDefaultsRevision
        var defaultAlert = savedDefaultAlert
        // A single sound that never repeats is easy to miss, so loop is now
        // the default: on a new install, and in settings from before that
        // whose alert was never changed from the old one. Any alert someone
        // chose by hand, loop off included, is left alone.
        if stored == nil || (predatesAlertRevision && savedDefaultAlert == .legacyFactory) {
            defaultAlert.loop = true
        }
        defaultSoundName = defaultAlert.soundName
        defaultVolume = defaultAlert.volume
        defaultLoop = defaultAlert.loop
        defaultSpeaksName = defaultAlert.speaksName
        defaultNotificationsEnabled = defaultAlert.notify
        defaultLabel = stored?.defaultLabel ?? "Timer"
        defaultSnoozeMinutes = defaultAlert.snoozeMinutes
        askForLabelAfterDrag = stored?.askForLabelAfterDrag ?? true
        firePastDueOnWake = stored?.firePastDueOnWake ?? true
        menuBarDisplayMode = stored?.menuBarDisplayMode ?? .deadline
        pinnedTimerID = stored?.pinnedTimerID
        showZeroCount = stored?.showZeroCount ?? false
        countdownScale = stored?.countdownScale ?? .standard
        contrastMode = stored?.contrastMode ?? .system
        urgentThreshold = stored?.urgentThreshold ?? .oneMinute
        automaticallyChecksForUpdates = stored?.automaticallyChecksForUpdates ?? true
        lastUpdateCheckAt = stored?.lastUpdateCheckAt
        cachedUpdateTag = stored?.cachedUpdateTag
        cachedUpdateURLString = stored?.cachedUpdateURLString
        dismissedReleaseTag = stored?.dismissedReleaseTag
        hasSeenWelcome = stored?.hasSeenWelcome ?? false
        keepsMacAwakeDuringTimers = stored?.keepsMacAwakeDuringTimers ?? true
        alertsDuringMeetings = stored?.alertsDuringMeetings ?? false

        var presets: [QuickStartPreset]
        if let saved = stored?.quickStartPresets {
            presets = saved
            if predatesAlertRevision {
                // Presets saved before they could follow the defaults. One
                // still holding the alert it was made with, the old factory
                // alert or the defaults as saved, was never given an alert of
                // its own, and from now on it follows the defaults.
                for index in presets.indices {
                    let alert = presets[index].alert
                    presets[index].usesDefaultAlert = alert == .legacyFactory || alert == savedDefaultAlert
                }
            }
        } else {
            let legacyMinutes = stored?.quickStartMinutes ?? Self.defaultQuickStartMinutes
            // Made from the defaults, so they follow them.
            presets = Self.presets(from: legacyMinutes, alert: defaultAlert)
        }
        quickStartPresets = Self.sanitizePresets(presets, defaultAlert: defaultAlert)
        routines = Self.sanitizeRoutines(stored?.routines ?? [])

        // Persist once to make migrations stable across subsequent launches.
        persist()
        defaults.set(Self.alertDefaultsRevision, forKey: Self.alertDefaultsRevisionKey)
    }

    func applyPreset(_ newPreset: FeelPreset) {
        guard newPreset != .custom else { return }
        preset = newPreset
        physics = .forPreset(newPreset, basedOn: physics)
    }

    /// Puts every control of the Feel pane back to how a new install has
    /// it. Choosing Snappy from the Preset menu only sets the release; it
    /// leaves snapping, haptics and the drag limit as they are.
    func restoreDragDefaults() {
        hapticsEnabled = true
        snapDuringDrag = true
        preset = .snappy
        physics = .forPreset(.snappy)
    }

    func updatePhysics(_ update: (inout DragPhysicsSettings) -> Void) {
        var copy = physics
        update(&copy)
        physics = copy.sanitized
        if preset != .custom {
            preset = .custom
        }
    }

    func defaultOptions(label: String? = nil) -> TimerOptions {
        TimerOptions(
            label: label ?? defaultLabel,
            soundName: defaultSoundName,
            volume: defaultVolume,
            loop: defaultLoop,
            notify: defaultNotificationsEnabled,
            snoozeMinutes: defaultSnoozeMinutes,
            identity: .default,
            speaksName: defaultSpeaksName
        )
    }

    /// The alert of a preset that uses the default alert.
    var defaultAlert: PresetAlertOptions {
        PresetAlertOptions(defaultOptions())
    }

    func setQuickStartPresets(_ presets: [QuickStartPreset]) {
        quickStartPresets = Self.sanitizePresets(presets, defaultAlert: defaultAlert)
        persist()
    }

    /// Compatibility helper for callers and tests from the v1 preset UI.
    func setQuickStartMinutes(_ minutes: [Int]) {
        quickStartPresets = Self.presets(from: minutes, alert: defaultAlert)
        persist()
    }

    @discardableResult
    func addPreset(_ preset: QuickStartPreset) -> Bool {
        guard quickStartPresets.count < Self.maximumPresetCount else { return false }
        quickStartPresets.append(Self.sanitizePreset(preset, defaultAlert: defaultAlert))
        persist()
        return true
    }

    func updatePreset(_ preset: QuickStartPreset) {
        guard let index = quickStartPresets.firstIndex(where: { $0.id == preset.id }) else { return }
        quickStartPresets[index] = Self.sanitizePreset(preset, defaultAlert: defaultAlert)
        persist()
    }

    @discardableResult
    func duplicatePreset(id: UUID) -> Bool {
        guard quickStartPresets.count < Self.maximumPresetCount,
              let index = quickStartPresets.firstIndex(where: { $0.id == id }) else { return false }
        var copy = quickStartPresets[index]
        copy.id = UUID()
        if !copy.label.isEmpty { copy.label += " Copy" }
        quickStartPresets.insert(copy, at: index + 1)
        persist()
        return true
    }

    func removePreset(id: UUID) {
        quickStartPresets.removeAll { $0.id == id }
        persist()
    }

    func movePreset(id: UUID, offset: Int) {
        guard quickStartPresets.moveElement(id: id, by: offset) else { return }
        persist()
    }

    func movePresets(fromOffsets: IndexSet, toOffset: Int) {
        quickStartPresets.moveElements(fromOffsets: fromOffsets, toOffset: toOffset)
        persist()
    }

    func restoreDefaultPresets() {
        setQuickStartMinutes(Self.defaultQuickStartMinutes)
    }

    @discardableResult
    func addRoutine(_ routine: TimerRoutine) -> Bool {
        let sanitized = Self.sanitizeRoutine(routine)
        guard sanitized.isValid else { return false }
        routines.append(sanitized)
        persist()
        return true
    }

    @discardableResult
    func updateRoutine(_ routine: TimerRoutine) -> Bool {
        let sanitized = Self.sanitizeRoutine(routine)
        guard sanitized.isValid,
              let index = routines.firstIndex(where: { $0.id == routine.id }) else { return false }
        routines[index] = sanitized
        persist()
        return true
    }

    @discardableResult
    func duplicateRoutine(id: UUID) -> Bool {
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return false }
        let source = routines[index]
        let copy = TimerRoutine(
            name: "\(source.name) Copy",
            timers: source.timers.map {
                RoutineTimerDefinition(duration: $0.duration, options: $0.options)
            }
        )
        routines.insert(copy, at: index + 1)
        persist()
        return true
    }

    func removeRoutine(id: UUID) {
        routines.removeAll { $0.id == id }
        persist()
    }

    func moveRoutine(id: UUID, offset: Int) {
        guard routines.moveElement(id: id, by: offset) else { return }
        persist()
    }

    func moveRoutines(fromOffsets: IndexSet, toOffset: Int) {
        routines.moveElements(fromOffsets: fromOffsets, toOffset: toOffset)
        persist()
    }

    /// After a sound is deleted, whatever was set to play it plays
    /// `replacement` instead: the default, presets with their own alert, and
    /// routine timers. Timers already running keep the name and play Glass.
    func replaceSound(named soundName: String, with replacement: String) {
        if defaultSoundName == soundName {
            defaultSoundName = replacement
        }
        quickStartPresets = quickStartPresets.map { preset in
            guard !preset.usesDefaultAlert, preset.alert.soundName == soundName else { return preset }
            var updated = preset
            updated.alert.soundName = replacement
            return updated
        }
        routines = routines.map { routine in
            var updated = routine
            for index in updated.timers.indices where updated.timers[index].options.soundName == soundName {
                updated.timers[index].options.soundName = replacement
            }
            return updated
        }
        persist()
    }

    func setMaximumDragDurationHours(_ hours: Int) {
        let clampedHours = min(
            max(hours, Self.maximumDragDurationHoursRange.lowerBound),
            Self.maximumDragDurationHoursRange.upperBound
        )
        var copy = physics
        copy.maximumDuration = TimeInterval(clampedHours * 60 * 60)
        physics = copy.sanitized
    }

    /// Presets made from the default alert, which they go on following.
    private static func presets(from minutes: [Int], alert: PresetAlertOptions) -> [QuickStartPreset] {
        let normalized = minutes.prefix(maximumPresetCount).map { min(max($0, 1), 1_440) }
        let values = normalized.isEmpty ? defaultQuickStartMinutes : Array(normalized)
        return values.map {
            QuickStartPreset(duration: TimeInterval($0 * 60), alert: alert, usesDefaultAlert: true)
        }
    }

    private static func sanitizePresets(
        _ presets: [QuickStartPreset],
        defaultAlert: PresetAlertOptions
    ) -> [QuickStartPreset] {
        Array(presets.prefix(maximumPresetCount).map { sanitizePreset($0, defaultAlert: defaultAlert) })
    }

    private static func sanitizePreset(
        _ preset: QuickStartPreset,
        defaultAlert: PresetAlertOptions
    ) -> QuickStartPreset {
        QuickStartPreset(
            id: preset.id,
            duration: preset.duration,
            label: preset.label,
            alert: preset.usesDefaultAlert ? defaultAlert : preset.alert,
            identity: preset.identity,
            usesDefaultAlert: preset.usesDefaultAlert
        )
    }

    /// Carries a change to the default alert into every preset that uses it.
    private func defaultAlertDidChange() {
        let synced = Self.sanitizePresets(quickStartPresets, defaultAlert: defaultAlert)
        if synced != quickStartPresets {
            quickStartPresets = synced
        }
        persist()
    }

    private static func sanitizeRoutines(_ routines: [TimerRoutine]) -> [TimerRoutine] {
        routines.map(sanitizeRoutine).filter(\.isValid)
    }

    private static func sanitizeRoutine(_ routine: TimerRoutine) -> TimerRoutine {
        TimerRoutine(id: routine.id, name: routine.name, timers: routine.timers)
    }

    private func persist() {
        let stored = StoredSettings(
            preset: preset,
            physics: physics,
            hapticsEnabled: hapticsEnabled,
            snapDuringDrag: snapDuringDrag,
            defaultSoundName: defaultSoundName,
            defaultVolume: defaultVolume,
            defaultLoop: defaultLoop,
            defaultSpeaksName: defaultSpeaksName,
            defaultNotificationsEnabled: defaultNotificationsEnabled,
            defaultLabel: defaultLabel,
            defaultSnoozeMinutes: defaultSnoozeMinutes,
            quickStartMinutes: nil,
            quickStartPresets: quickStartPresets,
            routines: routines,
            askForLabelAfterDrag: askForLabelAfterDrag,
            firePastDueOnWake: firePastDueOnWake,
            menuBarDisplayMode: menuBarDisplayMode,
            pinnedTimerID: pinnedTimerID,
            showZeroCount: showZeroCount,
            countdownScale: countdownScale,
            contrastMode: contrastMode,
            urgentThreshold: urgentThreshold,
            automaticallyChecksForUpdates: automaticallyChecksForUpdates,
            lastUpdateCheckAt: lastUpdateCheckAt,
            cachedUpdateTag: cachedUpdateTag,
            cachedUpdateURLString: cachedUpdateURLString,
            dismissedReleaseTag: dismissedReleaseTag,
            hasSeenWelcome: hasSeenWelcome,
            keepsMacAwakeDuringTimers: keepsMacAwakeDuringTimers,
            alertsDuringMeetings: alertsDuringMeetings
        )
        guard let data = try? JSONEncoder().encode(stored) else { return }
        defaults.set(data, forKey: storageKey)
    }
}

extension Array where Element: Identifiable {
    /// Moves one element up or down, stopping at either end. Returns whether
    /// anything moved.
    @discardableResult
    mutating func moveElement(id: Element.ID, by offset: Int) -> Bool {
        guard let source = firstIndex(where: { $0.id == id }) else { return false }
        let destination = Swift.min(Swift.max(source + offset, 0), count - 1)
        guard source != destination else { return false }
        insert(remove(at: source), at: destination)
        return true
    }
}

extension Array {
    /// The list-reordering move SwiftUI provides, without importing SwiftUI
    /// into the settings model.
    mutating func moveElements(fromOffsets: IndexSet, toOffset: Int) {
        let moving = fromOffsets.sorted().map { self[$0] }
        for index in fromOffsets.sorted(by: >) { remove(at: index) }
        let removedBeforeDestination = fromOffsets.filter { $0 < toOffset }.count
        let destination = Swift.min(Swift.max(toOffset - removedBeforeDestination, 0), count)
        insert(contentsOf: moving, at: destination)
    }
}
