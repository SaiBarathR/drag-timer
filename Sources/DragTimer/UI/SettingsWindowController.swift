import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController {
    init(
        settings: AppSettings,
        updateChecker: UpdateChecker,
        notificationService: NotificationService
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Drag Timer Preferences"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 620, height: 520)
        window.setFrameAutosaveName("DragTimer.Preferences")
        window.contentViewController = NSHostingController(
            rootView: SettingsView(
                settings: settings,
                updateChecker: updateChecker,
                notificationService: notificationService
            )
                .frame(minWidth: 620, minHeight: 520)
        )
        super.init(window: window)
    }

    required init?(coder: NSCoder) { nil }

    override func showWindow(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(sender)
    }
}

private struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var updateChecker: UpdateChecker
    @ObservedObject var notificationService: NotificationService
    @State private var selection: SettingsPane = .general

    var body: some View {
        HStack(spacing: 0) {
            List(SettingsPane.allCases, selection: $selection) { pane in
                Label(pane.title, systemImage: pane.symbolName)
                    .tag(pane)
            }
            .listStyle(.sidebar)
            .frame(width: 170)
            .frame(maxHeight: .infinity)
            .background(Color(nsColor: .controlBackgroundColor))

            Divider()

            Group {
                switch selection {
                case .general:
                    GeneralSettingsView(
                        settings: settings,
                        notificationService: notificationService
                    )
                case .sounds: SoundsSettingsView(settings: settings)
                case .presets: PresetsSettingsView(settings: settings)
                case .routines: RoutinesSettingsView(settings: settings)
                case .menuBar: MenuBarSettingsView(settings: settings)
                case .appearance: AppearanceSettingsView(settings: settings)
                case .feel: FeelSettingsView(settings: settings)
                case .updates: UpdateSettingsView(settings: settings, updateChecker: updateChecker)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(18)
        }
    }
}

enum SettingsPane: String, CaseIterable, Identifiable {
    case general
    case sounds
    case presets
    case routines
    case menuBar
    case appearance
    case feel
    case updates

    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: return "General"
        case .sounds: return "Sounds"
        case .presets: return "Presets"
        case .routines: return "Routines"
        case .menuBar: return "Menu bar"
        case .appearance: return "Appearance"
        case .feel: return "Feel"
        case .updates: return "Updates"
        }
    }
    var symbolName: String {
        switch self {
        case .general: return "gearshape"
        case .sounds: return "speaker.wave.2.fill"
        case .presets: return "bolt.fill"
        case .routines: return "square.stack.3d.up.fill"
        case .menuBar: return "menubar.rectangle"
        case .appearance: return "circle.lefthalf.filled"
        case .feel: return "hand.draw"
        case .updates: return "arrow.triangle.2.circlepath"
        }
    }
}

private struct GeneralSettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var notificationService: NotificationService
    @State private var launchAtLoginEnabled = LaunchAtLoginService.isEnabled
    @State private var launchAtLoginError: String?

    var body: some View {
        Form {
            Section("Defaults for new timers") {
                Toggle("Ask for a label after dragging", isOn: $settings.askForLabelAfterDrag)
                TextField("Default name", text: $settings.defaultLabel)
                SoundPicker(
                    soundName: $settings.defaultSoundName,
                    volume: settings.defaultVolume,
                    allowsAdding: true
                )
                HStack {
                    Text("Volume")
                    Slider(value: $settings.defaultVolume, in: 0...1)
                    Text(VolumeText.percent(settings.defaultVolume))
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
                Toggle("Loop sound until stopped", isOn: $settings.defaultLoop)
                Toggle("Say the timer's name after the sound", isOn: $settings.defaultSpeaksName)
                Toggle("Show a notification", isOn: $settings.defaultNotificationsEnabled)
                Stepper(
                    "Snooze for \(settings.defaultSnoozeMinutes) min",
                    value: $settings.defaultSnoozeMinutes,
                    in: 1...60
                )
                Text("Presets that use the default alert change with these.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("macOS notification permission") {
                NotificationPermissionView(notificationService: notificationService)
            }
            Section {
                Toggle("Alert during meetings", isOn: $settings.alertsDuringMeetings)
                Text(settings.alertsDuringMeetings
                    ? "A timer that ends in a meeting rings as usual and shows a floating alert at the top of the screen, even while you share your screen. Anyone who can see your screen will see it."
                    : "A timer that ends in a meeting plays its sound once, with no banner and no spoken name. The menu bar still shows it finished.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Meetings")
            } footer: {
                Text("You count as in a meeting while another app uses your microphone or camera, or your display is mirrored.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section("Timer behavior") {
                Toggle("Keep Mac awake while a timer runs", isOn: $settings.keepsMacAwakeDuringTimers)
                Text("A sleeping Mac can’t ring. The screen can still turn off, and closing the lid still puts the Mac to sleep.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Fire timers missed during sleep", isOn: $settings.firePastDueOnWake)
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLoginEnabled },
                    set: setLaunchAtLogin
                ))
                if let launchAtLoginError {
                    Text(launchAtLoginError).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            launchAtLoginEnabled = LaunchAtLoginService.isEnabled
            notificationService.refreshAuthorizationStatus()
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLoginService.setEnabled(enabled)
            launchAtLoginEnabled = LaunchAtLoginService.isEnabled
            launchAtLoginError = nil
        } catch {
            launchAtLoginEnabled = LaunchAtLoginService.isEnabled
            launchAtLoginError = "macOS could not update launch-at-login for this app bundle."
        }
    }
}

private struct NotificationPermissionView: View {
    @ObservedObject var notificationService: NotificationService

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if notificationService.permissionState == .checking {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: symbolName)
                        .foregroundStyle(symbolColor)
                }
            }
            .frame(width: 18, height: 20)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.medium)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            action
        }
    }

    @ViewBuilder
    private var action: some View {
        switch notificationService.permissionState {
        case .notDetermined:
            Button("Allow Notifications") {
                notificationService.requestAuthorization()
            }
        case .denied, .authorized, .provisional:
            Button("Open Settings") {
                notificationService.openSystemSettings()
            }
        case .checking, .unavailable:
            EmptyView()
        }
    }

    private var title: String {
        switch notificationService.permissionState {
        case .unavailable: return "Packaged app required"
        case .checking: return "Checking permission…"
        case .notDetermined: return "Permission not requested"
        case .denied: return "Notifications are off"
        case .authorized: return "Notifications are allowed"
        case .provisional: return "Notifications are delivered quietly"
        }
    }

    private var detail: String {
        switch notificationService.permissionState {
        case .unavailable:
            return "Run the packaged Drag Timer.app to manage permission."
        case .checking:
            return "Reading the current macOS notification setting."
        case .notDetermined:
            return "Allow timer-finished banners with Snooze, Mark done, and Restart."
        case .denied:
            return "Enable notifications for Drag Timer in System Settings."
        case .authorized:
            return "macOS can show timer-finished banners and actions."
        case .provisional:
            return "Alerts are currently delivered quietly."
        }
    }

    private var symbolName: String {
        switch notificationService.permissionState {
        case .authorized: return "checkmark.circle.fill"
        case .provisional: return "bell.badge.fill"
        case .denied: return "bell.slash.fill"
        case .notDetermined: return "bell.badge"
        case .unavailable: return "shippingbox"
        case .checking: return "hourglass"
        }
    }

    private var symbolColor: Color {
        switch notificationService.permissionState {
        case .authorized: return .green
        case .provisional, .notDetermined: return .orange
        case .denied: return .red
        case .unavailable, .checking: return .secondary
        }
    }
}

private struct PresetsSettingsView: View {
    @ObservedObject var settings: AppSettings
    /// For the sound names in each row's summary.
    @ObservedObject private var library = CustomSoundLibrary.shared
    @State private var editingPreset: QuickStartPreset?
    @State private var confirmsRestore = false
    @State private var limitMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Quick start presets").font(.headline)
                    Text("Drag rows to reorder, or use the row menu. Up to 12 presets.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    guard settings.quickStartPresets.count < AppSettings.maximumPresetCount else {
                        limitMessage = "You can keep up to 12 presets."
                        return
                    }
                    editingPreset = newPreset
                } label: { Label("Add", systemImage: "plus") }
            }

            if let limitMessage {
                Text(limitMessage).font(.caption).foregroundStyle(.red)
            }

            List {
                ForEach(settings.quickStartPresets) { preset in
                    presetRow(preset)
                        .onTapGesture(count: 2) { editingPreset = preset }
                }
                .onMove(perform: settings.movePresets)
            }
            .listStyle(.inset)

            HStack {
                Button("Restore defaults…") { confirmsRestore = true }
                Spacer()
                Text("Changes apply only to new timers.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(4)
        .onChange(of: settings.quickStartPresets.count) { limitMessage = nil }
        .sheet(item: $editingPreset) { preset in
            PresetEditorView(preset: preset, defaultAlert: settings.defaultAlert) { saved in
                if settings.quickStartPresets.contains(where: { $0.id == saved.id }) {
                    settings.updatePreset(saved)
                } else if !settings.addPreset(saved) {
                    limitMessage = "You can keep up to 12 presets."
                }
            }
        }
        .confirmationDialog("Restore default presets?", isPresented: $confirmsRestore) {
            Button("Restore defaults", role: .destructive) { settings.restoreDefaultPresets() }
        } message: {
            Text("Your current preset list will be replaced.")
        }
    }

    private func presetRow(_ preset: QuickStartPreset) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            TimerIdentityBead(identity: preset.identity, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(preset.label.isEmpty ? DurationText.planned(preset.duration) : preset.label)
                    .fontWeight(.medium)
                Text(preset.label.isEmpty
                    ? alertSummary(preset)
                    : "\(DurationText.planned(preset.duration)) · \(alertSummary(preset))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Button("Edit") { editingPreset = preset }
                Button("Duplicate") {
                    if !settings.duplicatePreset(id: preset.id) {
                        limitMessage = "You can keep up to 12 presets."
                    }
                }
                Button("Move up") { settings.movePreset(id: preset.id, offset: -1) }
                Button("Move down") { settings.movePreset(id: preset.id, offset: 1) }
                Divider()
                Button("Delete", role: .destructive) { settings.removePreset(id: preset.id) }
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Move up") { settings.movePreset(id: preset.id, offset: -1) }
        .accessibilityAction(named: "Move down") { settings.movePreset(id: preset.id, offset: 1) }
    }

    private var newPreset: QuickStartPreset {
        QuickStartPreset(duration: 5 * 60, alert: settings.defaultAlert, usesDefaultAlert: true)
    }

    private func alertSummary(_ preset: QuickStartPreset) -> String {
        var values = [library.displayName(for: preset.alert.soundName)]
        if preset.alert.loop { values.append("loops") }
        if preset.alert.speaksName { values.append("says name") }
        if preset.alert.notify { values.append("notification") }
        let summary = values.joined(separator: ", ")
        return preset.usesDefaultAlert ? "Default alert: \(summary)" : summary
    }
}

private struct PresetEditorView: View {
    let preset: QuickStartPreset
    let defaultAlert: PresetAlertOptions
    let onSave: (QuickStartPreset) -> Void

    var body: some View {
        TimerDefinitionEditorView(
            title: "Quick start preset",
            options: TimerOptions(label: preset.label, alert: preset.alert, identity: preset.identity),
            duration: preset.duration,
            requiresLabel: false,
            defaultAlert: defaultAlert,
            usesDefaultAlert: preset.usesDefaultAlert
        ) { options, duration, usesDefaultAlert in
            onSave(QuickStartPreset(
                id: preset.id,
                duration: duration,
                label: options.label,
                alert: PresetAlertOptions(options),
                identity: options.identity,
                usesDefaultAlert: usesDefaultAlert
            ))
        }
    }
}

private struct SoundsSettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var library = CustomSoundLibrary.shared
    @State private var note: String?
    @State private var renaming: CustomSound?
    @State private var newName = ""
    @State private var deleting: CustomSound?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your sounds").font(.headline)
                    Text("Add an audio file to use it wherever you pick a sound. Up to 30 seconds of it is kept.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: add) { Label("Add", systemImage: "plus") }
            }

            if let note {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }

            List {
                ForEach(library.sounds) { sound in
                    row(sound)
                        .onTapGesture(count: 2) { startRenaming(sound) }
                }
            }
            .listStyle(.inset)
            .overlay {
                if library.sounds.isEmpty {
                    ContentUnavailableView(
                        "No sounds yet",
                        systemImage: "speaker.wave.2",
                        description: Text("Add an MP3, M4A, WAV or AIFF file.")
                    )
                }
            }

            Text("Drag Timer keeps its own copy, so moving or deleting the original file changes nothing.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(4)
        .alert("Rename sound", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        )) {
            TextField("Name", text: $newName)
            Button("Rename") {
                if let renaming { library.rename(id: renaming.id, to: newName) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Delete \u{201C}\(deleting?.name ?? "")\u{201D}?",
            isPresented: Binding(
                get: { deleting != nil },
                set: { if !$0 { deleting = nil } }
            )
        ) {
            Button("Delete", role: .destructive) {
                guard let sound = deleting else { return }
                library.remove(id: sound.id)
                settings.replaceSound(named: sound.soundName, with: AlertSound.glass.rawValue)
            }
        } message: {
            Text("Anything set to play it will play Glass instead.")
        }
    }

    private func row(_ sound: CustomSound) -> some View {
        HStack(spacing: 12) {
            Button {
                SoundPreview.play(soundName: sound.soundName, volume: settings.defaultVolume)
            } label: {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play \(sound.name)")
            .help("Play")
            VStack(alignment: .leading, spacing: 2) {
                Text(sound.name).fontWeight(.medium)
                Text(durationText(sound.duration))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Button("Play") {
                    SoundPreview.play(soundName: sound.soundName, volume: settings.defaultVolume)
                }
                Button("Rename\u{2026}") { startRenaming(sound) }
                Divider()
                Button("Delete\u{2026}", role: .destructive) { deleting = sound }
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 5)
    }

    private func durationText(_ duration: TimeInterval) -> String {
        let seconds = max(1, Int(duration.rounded()))
        return seconds < 60 ? "\(seconds) sec" : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func startRenaming(_ sound: CustomSound) {
        newName = sound.name
        renaming = sound
    }

    private func add() {
        guard let result = SoundImportPanel.run(into: library) else { return }
        switch result {
        case let .success(imported):
            note = SoundImportPanel.note(for: imported)
        case let .failure(error):
            note = nil
            SoundImportPanel.present(error)
        }
    }
}

private struct RoutinesSettingsView: View {
    @ObservedObject var settings: AppSettings
    @State private var editingRoutine: TimerRoutine?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Timer routines").font(.headline)
                    Text("Start several timer snapshots together from the menu bar.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    editingRoutine = TimerRoutine(
                        name: "",
                        timers: [RoutineTimerDefinition(
                            duration: 5 * 60,
                            options: settings.defaultOptions()
                        )]
                    )
                } label: { Label("Add", systemImage: "plus") }
            }

            List {
                ForEach(settings.routines) { routine in
                    routineRow(routine)
                        .onTapGesture(count: 2) { editingRoutine = routine }
                }
                .onMove(perform: settings.moveRoutines)
            }
            .listStyle(.inset)
            .overlay {
                if settings.routines.isEmpty {
                    ContentUnavailableView(
                        "No routines yet",
                        systemImage: "square.stack.3d.up",
                        description: Text("Add a routine, then fill it with timers or copies of Quick start presets.")
                    )
                }
            }

            Text("Changing a routine never changes timers that are already running.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(4)
        .sheet(item: $editingRoutine) { routine in
            RoutineEditorView(
                routine: routine,
                presets: settings.quickStartPresets,
                defaultOptions: settings.defaultOptions()
            ) { saved in
                if settings.routines.contains(where: { $0.id == saved.id }) {
                    _ = settings.updateRoutine(saved)
                } else {
                    _ = settings.addRoutine(saved)
                }
            }
        }
    }

    private func routineRow(_ routine: TimerRoutine) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.name).fontWeight(.medium)
                Text("\(routine.timers.count) \(routine.timers.count == 1 ? "timer" : "timers")")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Button("Edit") { editingRoutine = routine }
                Button("Duplicate") { _ = settings.duplicateRoutine(id: routine.id) }
                Button("Move up") { settings.moveRoutine(id: routine.id, offset: -1) }
                Button("Move down") { settings.moveRoutine(id: routine.id, offset: 1) }
                Divider()
                Button("Delete", role: .destructive) { settings.removeRoutine(id: routine.id) }
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Move up") { settings.moveRoutine(id: routine.id, offset: -1) }
        .accessibilityAction(named: "Move down") { settings.moveRoutine(id: routine.id, offset: 1) }
    }
}

private struct RoutineEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let routine: TimerRoutine
    let presets: [QuickStartPreset]
    let defaultOptions: TimerOptions
    let onSave: (TimerRoutine) -> Void

    @State private var name: String
    @State private var timers: [RoutineTimerDefinition]
    @State private var editingTimer: RoutineTimerDefinition?

    init(
        routine: TimerRoutine,
        presets: [QuickStartPreset],
        defaultOptions: TimerOptions,
        onSave: @escaping (TimerRoutine) -> Void
    ) {
        self.routine = routine
        self.presets = presets
        self.defaultOptions = defaultOptions
        self.onSave = onSave
        _name = State(initialValue: routine.name)
        _timers = State(initialValue: routine.timers)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Timer routine").font(.headline)
                TextField("Routine name", text: $name)
                HStack {
                    Text("Timers").font(.subheadline.weight(.semibold))
                    Spacer()
                    Menu {
                        Button("Add custom timer") {
                            editingTimer = RoutineTimerDefinition(
                                duration: 5 * 60,
                                options: defaultOptions
                            )
                        }
                        if !presets.isEmpty {
                            Divider()
                            ForEach(presets) { preset in
                                Button(presetMenuLabel(preset)) {
                                    timers.append(RoutineTimerDefinition(preset: preset))
                                }
                            }
                        }
                    } label: { Label("Add timer", systemImage: "plus") }
                }
            }
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 10)

            List {
                ForEach(timers) { timer in
                    routineTimerRow(timer)
                        .onTapGesture(count: 2) { editingTimer = timer }
                }
                .onMove(perform: moveTimers)
            }
            .listStyle(.inset)

            Divider()
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                if let validationMessage {
                    Text(validationMessage)
                        .font(.caption).foregroundStyle(.red)
                }
                Button("Save routine") {
                    onSave(TimerRoutine(id: routine.id, name: name, timers: timers))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(validationMessage != nil)
            }
            .padding()
        }
        .frame(width: 540, height: 520)
        .sheet(item: $editingTimer) { timer in
            RoutineTimerEditorView(timer: timer) { saved in
                if let index = timers.firstIndex(where: { $0.id == saved.id }) {
                    timers[index] = saved
                } else {
                    timers.append(saved)
                }
            }
        }
    }

    private func routineTimerRow(_ timer: RoutineTimerDefinition) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            TimerIdentityBead(identity: timer.options.identity, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(timer.options.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Timer"
                    : timer.options.label)
                    .fontWeight(.medium)
                Text(DurationText.planned(timer.duration))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Button("Edit") { editingTimer = timer }
                Button("Duplicate") {
                    guard let index = timers.firstIndex(where: { $0.id == timer.id }) else { return }
                    timers.insert(
                        RoutineTimerDefinition(duration: timer.duration, options: timer.options),
                        at: index + 1
                    )
                }
                Button("Move up") { moveTimer(id: timer.id, offset: -1) }
                Button("Move down") { moveTimer(id: timer.id, offset: 1) }
                Divider()
                Button("Delete", role: .destructive) { timers.removeAll { $0.id == timer.id } }
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 4)
    }

    private func moveTimers(fromOffsets: IndexSet, toOffset: Int) {
        timers.move(fromOffsets: fromOffsets, toOffset: toOffset)
    }

    private func moveTimer(id: UUID, offset: Int) {
        timers.moveElement(id: id, by: offset)
    }

    private func presetMenuLabel(_ preset: QuickStartPreset) -> String {
        let name = preset.label.isEmpty ? DurationText.planned(preset.duration) : preset.label
        return "Copy \(name)"
    }

    private var validationMessage: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Name the routine."
        }
        if timers.isEmpty {
            return "Add at least one timer."
        }
        if timers.contains(where: {
            $0.options.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) {
            return "Name every timer."
        }
        return nil
    }
}

private struct RoutineTimerEditorView: View {
    let timer: RoutineTimerDefinition
    let onSave: (RoutineTimerDefinition) -> Void

    var body: some View {
        TimerDefinitionEditorView(
            title: "Routine timer",
            options: timer.options,
            duration: timer.duration,
            requiresLabel: true
        ) { options, duration, _ in
            onSave(RoutineTimerDefinition(id: timer.id, duration: duration, options: options))
        }
    }
}

private struct TimerDefinitionEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let requiresLabel: Bool
    /// Given for a preset, which can use the default alert instead of its own.
    let defaultAlert: PresetAlertOptions?
    let onSave: (TimerOptions, TimeInterval, Bool) -> Void

    @State private var options: TimerOptions
    @State private var durationText: String
    @State private var usesDefaultAlert: Bool

    init(
        title: String,
        options: TimerOptions,
        duration: TimeInterval,
        requiresLabel: Bool,
        defaultAlert: PresetAlertOptions? = nil,
        usesDefaultAlert: Bool = false,
        onSave: @escaping (TimerOptions, TimeInterval, Bool) -> Void
    ) {
        self.title = title
        self.requiresLabel = requiresLabel
        self.defaultAlert = defaultAlert
        self.onSave = onSave
        _options = State(initialValue: options)
        _durationText = State(initialValue: DurationField.text(for: duration))
        _usesDefaultAlert = State(initialValue: defaultAlert != nil && usesDefaultAlert)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(.headline).padding(.top, 20)
            Form {
                TextField("Label", text: $options.label)
                DurationField(text: $durationText)
                TimerOptionFields(
                    options: $options,
                    usesDefaultAlert: defaultAlert == nil ? nil : $usesDefaultAlert,
                    allowsAddingSounds: true
                )
            }
            .padding()
            .onChange(of: usesDefaultAlert) { _, uses in
                // Shows what the preset will get; turning it off starts
                // its own alert from the same values.
                guard uses, let defaultAlert else { return }
                options = TimerOptions(label: options.label, alert: defaultAlert, identity: options.identity)
            }
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Save") {
                    guard let duration = DurationInput.parse(durationText) else { return }
                    onSave(options, duration, usesDefaultAlert)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(
                    DurationInput.parse(durationText) == nil
                        || (requiresLabel && options.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                )
            }
            .padding()
        }
        .frame(width: 440)
    }
}

private struct MenuBarSettingsView: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Display") {
                Picker("Menu bar priority", selection: $settings.menuBarDisplayMode) {
                    ForEach(MenuBarDisplayMode.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Show zero in count mode", isOn: $settings.showZeroCount)
                    .disabled(settings.menuBarDisplayMode != .count)
                if settings.menuBarDisplayMode == .pinned && settings.pinnedTimerID == nil {
                    Label("Choose Pin to menu bar from a timer's menu.", systemImage: "pin")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("Ring uses the pinned timer when available, otherwise the nearest deadline.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AppearanceSettingsView: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Countdowns") {
                Picker("Countdown size", selection: $settings.countdownScale) {
                    ForEach(CountdownScale.allCases) { Text($0.displayName).tag($0) }
                }
                Picker("High contrast", selection: $settings.contrastMode) {
                    ForEach(ContrastMode.allCases) { Text($0.displayName).tag($0) }
                }
                Picker("Urgent treatment", selection: $settings.urgentThreshold) {
                    ForEach(UrgentThreshold.allCases) { Text($0.displayName).tag($0) }
                }
                Text("Urgency always includes an exclamation symbol and stronger weight; color is never the only cue.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("macOS accessibility") {
                Text("Drag Timer also follows Increase Contrast, Differentiate Without Color, Reduce Transparency, and Reduce Motion.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct FeelSettingsView: View {
    @ObservedObject var settings: AppSettings

    private var throwsOnRelease: Bool { settings.physics.inertiaStrength > 0 }
    private var snapping: Bool { settings.physics.snappingEnabled }

    var body: some View {
        Form {
            Section("Feel") {
                Picker("Preset", selection: Binding(
                    get: { settings.preset },
                    set: { settings.applyPreset($0) }
                )) {
                    ForEach(FeelPreset.choices(current: settings.preset)) {
                        Text($0.displayName).tag($0)
                    }
                }
                Stepper(
                    "Maximum drag duration: \(settings.maximumDragDurationHours) hr",
                    value: Binding(
                        get: { settings.maximumDragDurationHours },
                        set: settings.setMaximumDragDurationHours
                    ),
                    in: AppSettings.maximumDragDurationHoursRange
                )
            }
            Section("Release") {
                slider(
                    "Inertia",
                    value: physicsBinding(\.inertiaStrength),
                    range: 0...0.8,
                    readout: throwsOnRelease
                        ? String(format: "%.2f", settings.physics.inertiaStrength)
                        : "Off"
                )
                slider(
                    "Spring",
                    value: physicsBinding(\.springStiffness),
                    range: 80...260,
                    readout: String(Int(settings.physics.springStiffness.rounded()))
                )
                .disabled(!throwsOnRelease)
                Text(throwsOnRelease
                    ? "A moving release carries past the pointer, then the spring settles it."
                    : "With inertia off, release starts exactly the duration shown. Spring only shapes a thrown release.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("The drag ruler itself is fixed: every step costs the same distance, so 5m, 15m, and 1h always live at the same spot.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Tactile feedback") {
                Toggle("Snap to useful intervals", isOn: Binding(
                    get: { settings.physics.snappingEnabled },
                    set: { value in settings.updatePhysics { $0.snappingEnabled = value } }
                ))
                slider(
                    "Snap range",
                    value: physicsBinding(\.snapTolerance),
                    range: 8...DragPhysicsSettings.snapToleranceRange.upperBound,
                    readout: "\(Int(settings.physics.snapTolerance.rounded())) sec"
                )
                .disabled(!snapping)
                Toggle("Use trackpad haptics", isOn: $settings.hapticsEnabled)
                Toggle("Double tick when a snap engages", isOn: $settings.snapDuringDrag)
                    .disabled(!snapping || !settings.hapticsEnabled)
            }
            Section {
                Button("Restore Snappy drag defaults") { settings.restoreDragDefaults() }
            }
        }
        .formStyle(.grouped)
    }

    private func slider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        readout: String
    ) -> some View {
        HStack {
            Text(title)
            Slider(value: value, in: range)
            Text(readout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(readout)
    }

    private func physicsBinding(_ keyPath: WritableKeyPath<DragPhysicsSettings, Double>) -> Binding<Double> {
        Binding(
            get: { settings.physics[keyPath: keyPath] },
            set: { value in settings.updatePhysics { $0[keyPath: keyPath] = value } }
        )
    }
}

private struct UpdateSettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var updateChecker: UpdateChecker

    var body: some View {
        Form {
            Section("Updates") {
                Toggle("Automatically check for updates", isOn: $settings.automaticallyChecksForUpdates)
                HStack {
                    Button("Check now") { Task { await updateChecker.check(manual: true) } }
                        .disabled(updateChecker.state == .checking)
                    if updateChecker.state == .checking { ProgressView().controlSize(.small) }
                    Text(statusText).font(.caption).foregroundStyle(statusColor)
                }
                if let release = updateChecker.availableRelease {
                    Button("Open \(release.tagName) on GitHub") { updateChecker.openRelease(release) }
                }
                if let lastCheck = settings.lastUpdateCheckAt {
                    Text("Last checked \(lastCheck.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("Drag Timer only opens GitHub Releases. It never downloads or installs an update itself.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var statusText: String {
        switch updateChecker.state {
        case .idle: return ""
        case .checking: return "Checking…"
        case .current: return "Drag Timer is up to date."
        case let .available(release): return "\(release.tagName) is available."
        case let .failed(message): return message
        }
    }

    private var statusColor: Color {
        if case .failed = updateChecker.state { return .red }
        return .secondary
    }
}
