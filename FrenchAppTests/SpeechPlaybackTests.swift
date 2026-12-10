import AVFoundation
import XCTest
@testable import FrenchApp

/// Wiedergabe der mitgelieferten Aufnahmen: Clip statt iOS-Stimme, Ende wird
/// gemeldet, Stopp löst den Callback genau einmal aus — davon hängen die
/// Abspielknöpfe ab (Prüfung: höchstens zwei Abspielungen).
final class SpeechPlaybackTests: XCTestCase {
    private var folder: URL!
    private var savedVoiceSetting: String?
    private let voiceKey = SpeechService.voiceDefaultsKey(for: "fr-FR")

    override func setUpWithError() throws {
        savedVoiceSetting = UserDefaults.standard.string(forKey: voiceKey)
        UserDefaults.standard.removeObject(forKey: voiceKey)   // natürliche Stimme
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try writeSilentClip(to: folder.appendingPathComponent("fr/kurz.m4a"), seconds: 0.3)
        try writeSilentClip(to: folder.appendingPathComponent("fr/lang.m4a"), seconds: 5)
    }

    override func tearDownWithError() throws {
        UserDefaults.standard.set(savedVoiceSetting, forKey: voiceKey)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Stille als AAC — kein Ton im Test, aber echter Dekodier-/Abspielweg.
    private func writeSilentClip(to url: URL, seconds: Double) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 24_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 32_000,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let frames = AVAudioFrameCount(24_000 * seconds)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames))
        buffer.frameLength = frames
        try file.write(from: buffer)
    }

    private func service() -> SpeechService {
        let library = SpeechClipLibrary(
            index: .init(clips: ["fr-FR": ["le chien": "fr/kurz.m4a", "Une longue annonce.": "fr/lang.m4a"]]),
            baseURL: folder
        )
        return SpeechService(clips: library)
    }

    func testRecordedClipPlaysAndReportsFinish() {
        let speech = service()
        let finished = expectation(description: "Ende gemeldet")
        speech.speak("le chien", level: .b1, language: "fr-FR") { finished.fulfill() }
        XCTAssertTrue(speech.isPlayingRecording, "Aufnahme statt iOS-Stimme erwartet")
        wait(for: [finished], timeout: 3)
        XCTAssertFalse(speech.isSpeaking)
    }

    func testStopReportsOnceAndDoesNotLeakIntoNextPlayback() {
        let speech = service()
        var firstCalls = 0
        speech.speak("Une longue annonce.", level: .a1, language: "fr-FR") { firstCalls += 1 }
        XCTAssertTrue(speech.isPlayingRecording)

        speech.stop()
        XCTAssertEqual(firstCalls, 1, "Stopp meldet sofort das Ende")
        XCTAssertFalse(speech.isSpeaking)

        let secondFinished = expectation(description: "zweite Ausgabe beendet")
        speech.speak("le chien", level: .a1, language: "fr-FR") { secondFinished.fulfill() }
        wait(for: [secondFinished], timeout: 3)
        XCTAssertEqual(firstCalls, 1, "Erster Callback darf nicht nochmal kommen")
    }

    func testNewSpeakStopsPreviousRecording() {
        let speech = service()
        var firstCalls = 0
        speech.speak("Une longue annonce.", level: .a1, language: "fr-FR") { firstCalls += 1 }
        let secondFinished = expectation(description: "zweite Ausgabe beendet")
        speech.speak("le chien", level: .a1, language: "fr-FR") { secondFinished.fulfill() }
        XCTAssertEqual(firstCalls, 1)
        wait(for: [secondFinished], timeout: 3)
    }

    func testAppleVoiceSettingSkipsRecordings() {
        UserDefaults.standard.set(SpeechService.appleVoiceSetting, forKey: voiceKey)
        let speech = service()
        speech.speak("le chien", level: .a1, language: "fr-FR")
        XCTAssertFalse(speech.isPlayingRecording)
        speech.stop()
    }

    func testMissingRecordingFallsBackToSynthesizer() {
        let speech = service()
        speech.speak("un texte sans aufnahme", level: .a1, language: "fr-FR")
        XCTAssertFalse(speech.isPlayingRecording)
        speech.stop()
    }
}
