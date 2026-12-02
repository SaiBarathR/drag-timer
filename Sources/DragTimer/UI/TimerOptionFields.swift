import SwiftUI

/// The sound, notification, snooze and identity rows shared by every timer
/// editor: a running timer in the popover, a Quick start preset and a routine
/// timer in Preferences.
struct TimerOptionFields: View {
    @Binding var options: TimerOptions
    /// Given for a preset, which can use the default alert instead of its
    /// own. While it does, the alert rows show the defaults and are locked.
    var usesDefaultAlert: Binding<Bool>?
    /// Editors in Preferences can add a sound from a file. The popover
    /// cannot: the file panel would close it, edits and all.
    var allowsAddingSounds = false

    private var alertIsLocked: Bool { usesDefaultAlert?.wrappedValue == true }

    var body: some View {
        Picker("Color", selection: $options.identity.color) {
            ForEach(TimerColorToken.allCases) { Text($0.displayName).tag($0) }
        }
        Picker("Symbol", selection: $options.identity.symbolName) {
            ForEach(TimerIdentity.allowedSymbols, id: \.self) { name in
                Label(TimerIdentity.displayName(forSymbol: name), systemImage: name).tag(name)
            }
        }
        if let usesDefaultAlert {
            Toggle("Use default alert", isOn: usesDefaultAlert)
            if usesDefaultAlert.wrappedValue {
                Text("Follows the defaults in General, including later changes to them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Group {
            SoundPicker(
                soundName: $options.soundName,
                volume: options.volume,
                allowsAdding: allowsAddingSounds,
                // Not when the defaults were just filled in.
                previews: !alertIsLocked
            )
            if options.soundName == AlertSound.systemBeep.rawValue {
                Text(options.speaksName
                    ? "System beep uses your Mac's alert volume. Volume here sets the spoken name."
                    : "System beep uses your Mac's alert volume.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            LabeledContent("Volume") {
                Slider(value: $options.volume, in: 0...1)
                    // The spoken name follows this volume even when the beep
                    // does not.
                    .disabled(options.soundName == AlertSound.systemBeep.rawValue && !options.speaksName)
            }
            Toggle("Loop sound", isOn: $options.loop)
            Toggle("Say the timer's name", isOn: $options.speaksName)
            Toggle("Show notification", isOn: $options.notify)
            Stepper("Snooze for \(options.snoozeMinutes) min", value: $options.snoozeMinutes, in: 1...60)
        }
        .disabled(alertIsLocked)
    }
}

/// The sound menu: the system sounds, then the ones added from files.
struct SoundPicker: View {
    @Binding var soundName: String
    var volume: Double
    var allowsAdding = false
    /// Plays a sound when it is picked.
    var previews = true

    @ObservedObject private var library = CustomSoundLibrary.shared
    @State private var note: String?

    var body: some View {
        if allowsAdding {
            LabeledContent("Sound") {
                HStack(spacing: 6) {
                    menu.labelsHidden()
                    Button("Add\u{2026}", action: add)
                        .help("Add your own sound from an audio file")
                }
            }
        } else {
            menu
        }
        if let note {
            Text(note).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var menu: some View {
        Picker("Sound", selection: $soundName) {
            ForEach(AlertSound.allCases) { Text($0.displayName).tag($0.rawValue) }
            if !library.sounds.isEmpty || selectionIsMissing {
                Section("Your sounds") {
                    ForEach(library.sounds) { Text($0.name).tag($0.soundName) }
                    // A deleted sound a running timer still names.
                    if selectionIsMissing {
                        Text("Missing sound").tag(soundName)
                    }
                }
            }
        }
        .onChange(of: soundName) { _, soundName in
            guard previews else { return }
            SoundPreview.play(soundName: soundName, volume: volume)
        }
    }

    private var selectionIsMissing: Bool {
        CustomSound.id(fromSoundName: soundName).map { library.sound(id: $0) == nil } ?? false
    }

    private func add() {
        guard let result = SoundImportPanel.run(into: library) else { return }
        switch result {
        case let .success(imported):
            note = SoundImportPanel.note(for: imported)
            soundName = imported.sound.soundName
        case let .failure(error):
            SoundImportPanel.present(error)
        }
    }
}

/// A volume as a percentage. The slider can rest just above zero, where an
/// alert is still played, and that must not read as "0%".
enum VolumeText {
    static func percent(_ volume: Double) -> String {
        let percent = Int((min(max(volume, 0), 1) * 100).rounded())
        return "\(volume > 0 ? max(1, percent) : 0)%"
    }
}

/// A length typed as text and read with `DurationInput`, instead of stepping
/// one minute at a time toward a two-hour timer. A text binding updates on
/// every keystroke, so Save always sees what is in the field; a formatted
/// number field commits only on Return or when focus leaves it.
struct DurationField: View {
    var title = "Duration"
    @Binding var text: String
    /// Text the field was filled with and that is accepted as it stands,
    /// even when it is a length this field could not be given: a timer
    /// extended past a day still has that long left.
    var unedited: String?

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                TextField("25m, 90s, 1h 30m", text: $text)
                    .labelsHidden()
                    .frame(width: 110)
                    .accessibilityLabel(title)
                if let duration = DurationInput.parse(text) {
                    Text(DurationText.planned(duration))
                        .foregroundStyle(.secondary)
                } else if text != unedited {
                    Text("Use 25m or 1h 30m")
                        .foregroundStyle(.red)
                }
            }
            .font(.callout)
        }
    }

    /// How an existing length is shown for editing, in a form the field
    /// reads back to the same value.
    static func text(for duration: TimeInterval) -> String {
        DurationText.typed(duration)
    }
}
