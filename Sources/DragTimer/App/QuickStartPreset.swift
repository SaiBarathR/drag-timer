import Foundation

struct PresetAlertOptions: Codable, Equatable {
    /// The alert every build before 1.8 gave a new install: Glass once at
    /// 80%, with a notification. Saved settings that still match it were
    /// never changed by hand.
    static let legacyFactory = PresetAlertOptions(
        soundName: AlertSound.glass.rawValue,
        volume: 0.8,
        loop: false,
        notify: true,
        snoozeMinutes: 5,
        speaksName: false
    )

    var soundName: String
    var volume: Double
    var loop: Bool
    var notify: Bool
    var snoozeMinutes: Int
    var speaksName: Bool

    init(
        soundName: String = AlertSound.glass.rawValue,
        volume: Double = 0.8,
        loop: Bool = false,
        notify: Bool = true,
        snoozeMinutes: Int = 5,
        speaksName: Bool = false
    ) {
        self.soundName = AlertSound.normalizedName(soundName)
        self.volume = min(max(volume, 0), 1)
        self.loop = loop
        self.notify = notify
        self.snoozeMinutes = min(max(snoozeMinutes, 1), 60)
        self.speaksName = speaksName
    }

    private enum CodingKeys: String, CodingKey {
        case soundName, volume, loop, notify, snoozeMinutes, speaksName
    }

    /// Written out so that presets saved before `speaksName` existed still
    /// decode.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        soundName = try container.decode(String.self, forKey: .soundName)
        volume = try container.decode(Double.self, forKey: .volume)
        loop = try container.decode(Bool.self, forKey: .loop)
        notify = try container.decode(Bool.self, forKey: .notify)
        snoozeMinutes = try container.decode(Int.self, forKey: .snoozeMinutes)
        speaksName = try container.decodeIfPresent(Bool.self, forKey: .speaksName) ?? false
    }
}

extension PresetAlertOptions {
    init(_ options: TimerOptions) {
        self.init(
            soundName: options.soundName,
            volume: options.volume,
            loop: options.loop,
            notify: options.notify,
            snoozeMinutes: options.snoozeMinutes,
            speaksName: options.speaksName
        )
    }
}

extension TimerOptions {
    init(label: String, alert: PresetAlertOptions, identity: TimerIdentity = .default) {
        self.init(
            label: label,
            soundName: alert.soundName,
            volume: alert.volume,
            loop: alert.loop,
            notify: alert.notify,
            snoozeMinutes: alert.snoozeMinutes,
            identity: identity,
            speaksName: alert.speaksName
        )
    }
}

struct QuickStartPreset: Codable, Identifiable, Equatable {
    var id: UUID
    var duration: TimeInterval
    var label: String
    var alert: PresetAlertOptions
    var identity: TimerIdentity
    /// The preset's alert is the default alert in General, kept equal to it
    /// by `AppSettings` whenever a default changes. `alert` still holds the
    /// values, so a preset reads the same to anything that only knows them.
    var usesDefaultAlert: Bool

    init(
        id: UUID = UUID(),
        duration: TimeInterval,
        label: String = "",
        alert: PresetAlertOptions = PresetAlertOptions(),
        identity: TimerIdentity = .default,
        usesDefaultAlert: Bool = false
    ) {
        self.id = id
        self.duration = min(max(duration.rounded(), 1), 24 * 60 * 60)
        self.label = label.trimmingCharacters(in: .whitespacesAndNewlines)
        self.alert = alert
        self.identity = identity
        self.usesDefaultAlert = usesDefaultAlert
    }

    private enum CodingKeys: String, CodingKey {
        case id, duration, label, alert, identity, usesDefaultAlert
    }

    /// Written out so that presets saved before 1.8 still decode. Whether
    /// those follow the default alert is decided by `AppSettings`, which
    /// knows what the defaults were.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
        label = try container.decode(String.self, forKey: .label)
        alert = try container.decode(PresetAlertOptions.self, forKey: .alert)
        identity = try container.decode(TimerIdentity.self, forKey: .identity)
        usesDefaultAlert = try container.decodeIfPresent(Bool.self, forKey: .usesDefaultAlert) ?? false
    }

    func timerTemplate() -> TimerTemplate {
        TimerTemplate(
            duration: duration,
            options: TimerOptions(label: label.isEmpty ? "Timer" : label, alert: alert, identity: identity),
            origin: .preset
        )
    }
}
