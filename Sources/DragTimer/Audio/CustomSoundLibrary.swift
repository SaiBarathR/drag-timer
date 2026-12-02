import AppKit
import AVFoundation
import Combine
import Foundation
import os

/// An alert sound added from an audio file. Timers, presets and settings
/// refer to it by `soundName`, in the same field that holds the name of a
/// system sound, so nothing saved needs a new shape.
struct CustomSound: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var fileName: String
    var duration: TimeInterval

    private static let soundNamePrefix = "custom:"

    var soundName: String { Self.soundName(for: id) }

    static func soundName(for id: UUID) -> String {
        soundNamePrefix + id.uuidString
    }

    /// Nil for a system sound's name.
    static func id(fromSoundName soundName: String) -> UUID? {
        guard soundName.hasPrefix(soundNamePrefix) else { return nil }
        return UUID(uuidString: String(soundName.dropFirst(soundNamePrefix.count)))
    }
}

enum CustomSoundError: LocalizedError, Equatable {
    case unreadable(fileName: String)
    case empty(fileName: String)

    var errorDescription: String? {
        switch self {
        case let .unreadable(fileName):
            return "Drag Timer can\u{2019}t play \u{201C}\(fileName)\u{201D}."
        case let .empty(fileName):
            return "\u{201C}\(fileName)\u{201D} has no sound in it."
        }
    }

    var recoverySuggestion: String? {
        "Choose an audio file, such as MP3, M4A, WAV or AIFF."
    }
}

/// The sounds someone has added, each kept as Drag Timer's own copy, so
/// moving or deleting the original changes nothing.
final class CustomSoundLibrary: ObservableObject {
    /// Long enough for any alarm, which loops anyway, and short enough that
    /// a spoken name is not kept waiting behind a whole song.
    static let maximumDuration: TimeInterval = 30

    static let shared = CustomSoundLibrary(
        directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DragTimer", isDirectory: true)
            .appendingPathComponent("Sounds", isDirectory: true)
    )

    struct ImportResult: Equatable {
        var sound: CustomSound
        /// The file ran longer than `maximumDuration`, and only its start was kept.
        var wasShortened: Bool
    }

    @Published private(set) var sounds: [CustomSound]
    let directory: URL

    private static let logger = Logger(subsystem: "com.dragtimer.app", category: "sounds")
    private var indexURL: URL { directory.appendingPathComponent("sounds.json") }

    init(directory: URL) {
        self.directory = directory
        let index = directory.appendingPathComponent("sounds.json")
        sounds = (try? Data(contentsOf: index))
            .flatMap { try? JSONDecoder().decode([CustomSound].self, from: $0) } ?? []
    }

    func sound(id: UUID) -> CustomSound? {
        sounds.first { $0.id == id }
    }

    func fileURL(of sound: CustomSound) -> URL? {
        let url = directory.appendingPathComponent(sound.fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// The file a sound name plays: nil for the system beep, which macOS
    /// plays itself, and Glass for a sound whose file is gone.
    func playableURL(for soundName: String) -> URL? {
        if let id = CustomSound.id(fromSoundName: soundName) {
            return sound(id: id).flatMap(fileURL(of:)) ?? AlertSound.glass.fileURL
        }
        let sound = AlertSound(rawValue: AlertSound.normalizedName(soundName)) ?? .glass
        guard sound != .systemBeep else { return nil }
        return Bundle.main.url(forResource: sound.rawValue, withExtension: "aiff")
            ?? sound.fileURL
            ?? AlertSound.glass.fileURL
    }

    func displayName(for soundName: String) -> String {
        if let id = CustomSound.id(fromSoundName: soundName) {
            return sound(id: id)?.name ?? "Missing sound"
        }
        return (AlertSound(rawValue: soundName) ?? .glass).displayName
    }

    /// Copies up to `maximumDuration` of an audio file in any format macOS
    /// reads into the library, as uncompressed 16-bit audio.
    @discardableResult
    func importSound(from source: URL) throws -> ImportResult {
        let fileName = source.lastPathComponent
        let input: AVAudioFile
        do {
            input = try AVAudioFile(forReading: source)
        } catch {
            throw CustomSoundError.unreadable(fileName: fileName)
        }
        let format = input.processingFormat
        let frameLimit = AVAudioFramePosition(format.sampleRate * Self.maximumDuration)
        let frames = min(input.length, frameLimit)
        guard frames > 0, format.sampleRate > 0 else { throw CustomSoundError.empty(fileName: fileName) }

        let id = UUID()
        let storedName = "\(id.uuidString).caf"
        let destination = directory.appendingPathComponent(storedName)
        let written: AVAudioFramePosition
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            written = try Self.copy(frames: frames, from: input, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw CustomSoundError.unreadable(fileName: fileName)
        }
        guard written > 0 else {
            try? FileManager.default.removeItem(at: destination)
            throw CustomSoundError.empty(fileName: fileName)
        }

        let name = source.deletingPathExtension().lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let sound = CustomSound(
            id: id,
            name: name.isEmpty ? "Sound" : name,
            fileName: storedName,
            duration: Double(written) / format.sampleRate
        )
        sounds.append(sound)
        saveIndex()
        return ImportResult(sound: sound, wasShortened: written == frames && input.length > frames)
    }

    func rename(id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = sounds.firstIndex(where: { $0.id == id }) else { return }
        sounds[index].name = trimmed
        saveIndex()
    }

    func remove(id: UUID) {
        guard let index = sounds.firstIndex(where: { $0.id == id }) else { return }
        let sound = sounds.remove(at: index)
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(sound.fileName))
        saveIndex()
    }

    private static func copy(
        frames: AVAudioFramePosition,
        from input: AVAudioFile,
        to destination: URL
    ) throws -> AVAudioFramePosition {
        let format = input.processingFormat
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        // Closed when it goes out of scope, before anything reads the copy.
        let output = try AVAudioFile(
            forWriting: destination,
            settings: settings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        )
        let chunk: AVAudioFrameCount = 32_768
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else {
            throw CustomSoundError.unreadable(fileName: destination.lastPathComponent)
        }
        var written: AVAudioFramePosition = 0
        while written < frames {
            do {
                try input.read(into: buffer, frameCount: AVAudioFrameCount(min(AVAudioFramePosition(chunk), frames - written)))
            } catch where written > 0 {
                // The audio ends before the header says, as in a partial
                // download. Keep what is there.
                break
            }
            guard buffer.frameLength > 0 else { break }
            try output.write(from: buffer)
            written += AVAudioFramePosition(buffer.frameLength)
        }
        return written
    }

    private func saveIndex() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(sounds).write(to: indexURL, options: .atomic)
        } catch {
            Self.logger.error("Could not save sounds: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// Asks for an audio file and adds it to the library.
enum SoundImportPanel {
    /// Nil when the panel was cancelled.
    static func run(into library: CustomSoundLibrary = .shared) -> Result<CustomSoundLibrary.ImportResult, Error>? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Add Sound"
        panel.message = "Choose an audio file. Drag Timer keeps a copy of up to 30 seconds of it."
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return Result { try library.importSound(from: url) }
    }

    static func present(_ error: Error) {
        let alert = NSAlert(error: error)
        alert.alertStyle = .warning
        alert.runModal()
    }

    static func note(for result: CustomSoundLibrary.ImportResult) -> String? {
        result.wasShortened ? "Kept the first 30 seconds of \u{201C}\(result.sound.name)\u{201D}." : nil
    }
}
