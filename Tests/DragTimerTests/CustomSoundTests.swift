import AVFoundation
import XCTest
@testable import DragTimer

final class CustomSoundTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DragTimerCustomSoundTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testAnAddedSoundKeepsItsNameEverywhereASoundIsStored() {
        let id = UUID()
        let soundName = CustomSound.soundName(for: id)

        XCTAssertEqual(AlertSound.normalizedName(soundName), soundName)
        XCTAssertEqual(AlertSound.normalizedName("custom:" + id.uuidString.lowercased()), soundName)
        XCTAssertEqual(AlertSound.normalizedName("custom:not-a-uuid"), "Glass")
        XCTAssertEqual(TimerOptions(label: "Tea", soundName: soundName).soundName, soundName)
        XCTAssertEqual(PresetAlertOptions(soundName: soundName).soundName, soundName)
        let timer = TimerRecord(fireDate: Date(), options: TimerOptions(label: "Tea", soundName: soundName))
        XCTAssertEqual(timer.soundName, soundName)
    }

    func testImportingKeepsACopyThatOutlivesTheOriginal() throws {
        let source = try makeAudioFile(named: "Kitchen Bell.wav", seconds: 1.5)
        let library = CustomSoundLibrary(directory: directory.appendingPathComponent("Sounds"))

        let result = try library.importSound(from: source)
        try FileManager.default.removeItem(at: source)

        XCTAssertFalse(result.wasShortened)
        XCTAssertEqual(result.sound.name, "Kitchen Bell")
        XCTAssertEqual(result.sound.duration, 1.5, accuracy: 0.01)
        let copy = try XCTUnwrap(library.fileURL(of: result.sound))
        XCTAssertEqual(copy.pathExtension, "caf")
        XCTAssertEqual(try AVAudioFile(forReading: copy).length, 66_150)
        XCTAssertEqual(library.playableURL(for: result.sound.soundName), copy)
        XCTAssertNoThrow(try AVAudioPlayer(contentsOf: copy))

        let reopened = CustomSoundLibrary(directory: directory.appendingPathComponent("Sounds"))
        XCTAssertEqual(reopened.sounds, [result.sound])
    }

    func testALongFileIsCutToThirtySeconds() throws {
        let source = try makeAudioFile(named: "Song.aiff", seconds: 34)
        let library = CustomSoundLibrary(directory: directory.appendingPathComponent("Sounds"))

        let result = try library.importSound(from: source)

        XCTAssertTrue(result.wasShortened)
        XCTAssertEqual(result.sound.duration, CustomSoundLibrary.maximumDuration, accuracy: 0.01)
        XCTAssertEqual(SoundImportPanel.note(for: result), "Kept the first 30 seconds of \u{201C}Song\u{201D}.")
    }

    func testAFileThatIsNotAudioIsRefusedAndLeavesNothingBehind() throws {
        let source = directory.appendingPathComponent("notes.mp3")
        try Data("not audio".utf8).write(to: source)
        let soundsDirectory = directory.appendingPathComponent("Sounds")
        let library = CustomSoundLibrary(directory: soundsDirectory)

        XCTAssertThrowsError(try library.importSound(from: source)) { error in
            XCTAssertEqual(error as? CustomSoundError, .unreadable(fileName: "notes.mp3"))
        }
        XCTAssertTrue(library.sounds.isEmpty)
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: soundsDirectory.path)) ?? []
        XCTAssertTrue(leftovers.isEmpty)
    }

    func testAFileCutShortKeepsWhatIsThere() throws {
        // Like a partial download: the header promises more audio than the
        // file holds, and reading runs into its end.
        let tone = try makeAudioFile(named: "Partial.wav", seconds: 6)
        let source = directory.appendingPathComponent("Partial.caf")
        let convert = Process()
        convert.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")
        convert.arguments = ["-f", "caff", "-d", "aac", tone.path, source.path]
        try convert.run()
        convert.waitUntilExit()
        XCTAssertEqual(convert.terminationStatus, 0)
        let size = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: source.path)[.size] as? UInt64)
        let handle = try FileHandle(forWritingTo: source)
        try handle.truncate(atOffset: size / 2)
        try handle.close()
        XCTAssertEqual(try AVAudioFile(forReading: source).length, 264_600)
        let library = CustomSoundLibrary(directory: directory.appendingPathComponent("Sounds"))

        let result = try library.importSound(from: source)

        XCTAssertFalse(result.wasShortened)
        XCTAssertGreaterThan(result.sound.duration, 1)
        XCTAssertLessThan(result.sound.duration, 5)
        XCTAssertNoThrow(try AVAudioPlayer(contentsOf: XCTUnwrap(library.fileURL(of: result.sound))))
    }

    func testRenameAndDeleteAreSaved() throws {
        let soundsDirectory = directory.appendingPathComponent("Sounds")
        let library = CustomSoundLibrary(directory: soundsDirectory)
        let sound = try library.importSound(from: makeAudioFile(named: "a.wav", seconds: 0.5)).sound
        let file = try XCTUnwrap(library.fileURL(of: sound))

        library.rename(id: sound.id, to: "  Gong  ")
        library.rename(id: sound.id, to: "   ")
        XCTAssertEqual(CustomSoundLibrary(directory: soundsDirectory).sounds.first?.name, "Gong")
        XCTAssertEqual(library.displayName(for: sound.soundName), "Gong")

        library.remove(id: sound.id)
        XCTAssertTrue(CustomSoundLibrary(directory: soundsDirectory).sounds.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(library.displayName(for: sound.soundName), "Missing sound")
    }

    func testEveryNamePlaysSomethingSensible() {
        let library = CustomSoundLibrary(directory: directory.appendingPathComponent("Sounds"))

        XCTAssertNil(library.playableURL(for: "System"))
        XCTAssertEqual(library.playableURL(for: "Ping"), AlertSound.ping.fileURL)
        XCTAssertEqual(library.playableURL(for: "Pulse"), AlertSound.glass.fileURL)
        // A deleted sound plays Glass rather than nothing.
        XCTAssertEqual(library.playableURL(for: CustomSound.soundName(for: UUID())), AlertSound.glass.fileURL)
        XCTAssertEqual(library.displayName(for: "System"), "System beep")
    }

    func testDeletingASoundMovesWhatUsedItToGlass() {
        let suite = "DragTimerCustomSoundTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        let gone = CustomSound.soundName(for: UUID())
        let kept = CustomSound.soundName(for: UUID())
        settings.defaultSoundName = gone
        var own = settings.quickStartPresets[0]
        own.usesDefaultAlert = false
        own.alert.soundName = gone
        settings.updatePreset(own)
        var other = settings.quickStartPresets[1]
        other.usesDefaultAlert = false
        other.alert.soundName = kept
        settings.updatePreset(other)
        settings.addRoutine(TimerRoutine(name: "Morning", timers: [
            RoutineTimerDefinition(duration: 60, options: TimerOptions(label: "Tea", soundName: gone)),
            RoutineTimerDefinition(duration: 60, options: TimerOptions(label: "Eggs", soundName: kept))
        ]))

        settings.replaceSound(named: gone, with: "Glass")

        XCTAssertEqual(settings.defaultSoundName, "Glass")
        XCTAssertEqual(settings.quickStartPresets[0].alert.soundName, "Glass")
        XCTAssertEqual(settings.quickStartPresets[1].alert.soundName, kept)
        XCTAssertTrue(settings.quickStartPresets.dropFirst(2).allSatisfy { $0.alert.soundName == "Glass" })
        XCTAssertEqual(settings.routines[0].timers.map(\.options.soundName), ["Glass", kept])
        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.routines[0].timers.map(\.options.soundName), ["Glass", kept])
        XCTAssertEqual(reloaded.quickStartPresets[1].alert.soundName, kept)
    }

    /// A 440 Hz tone, mono, 44.1 kHz.
    private func makeAudioFile(named name: String, seconds: Double) throws -> URL {
        let url = directory.appendingPathComponent(name)
        let sampleRate = 44_100.0
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1))
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: url.pathExtension == "aiff"
        ])
        let frames = AVAudioFrameCount(sampleRate * seconds)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        for index in 0..<Int(frames) {
            samples[index] = Float(sin(2 * Double.pi * 440 * Double(index) / sampleRate) * 0.3)
        }
        try file.write(from: buffer)
        return url
    }
}
