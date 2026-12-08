import AudioToolbox
import Foundation
import UIKit

/// Vibrations-Feedback. In den Einstellungen abschaltbar (`haptics`).
enum Haptics {
    static let settingsKey = "haptics"

    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: settingsKey) as? Bool ?? true
    }

    static func tap() {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func thump() {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func correct() {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func wrong() {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    static func celebrate() {
        guard isEnabled else { return }
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { generator.impactOccurred(intensity: 0.7) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

/// Kurze Soundeffekte, komplett im Code synthetisiert (keine Audiodateien im Bundle).
///
/// Abgespielt wird über Systemsounds: Die respektieren den Stummschalter und
/// fassen die `AVAudioSession` nicht an — die Sprachausgabe (`SpeechService`)
/// und die Aufnahme im Sprechtraining laufen ungestört weiter.
enum SoundFX {
    enum Sound: String, CaseIterable {
        case tap, correct, wrong, complete, engine, unlock, pop
    }

    static let settingsKey = "soundEffects"

    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: settingsKey) as? Bool ?? true
    }

    private static let queue = DispatchQueue(label: "soundfx", qos: .userInitiated)
    private static var soundIDs: [Sound: SystemSoundID] = [:]

    /// Erzeugt die Sounddateien im Cache vor — beim App-Start aufrufen.
    static func prepare() {
        queue.async { _ = loadAll() }
    }

    static func play(_ sound: Sound) {
        guard isEnabled else { return }
        queue.async {
            guard let id = loadAll()[sound] else { return }
            AudioServicesPlaySystemSound(id)
        }
    }

    private static func loadAll() -> [Sound: SystemSoundID] {
        if !soundIDs.isEmpty { return soundIDs }
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("sfx-v1", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for sound in Sound.allCases {
            let url = directory.appendingPathComponent("\(sound.rawValue).wav")
            if !FileManager.default.fileExists(atPath: url.path) {
                try? wavData(for: sound).write(to: url, options: .atomic)
            }
            var id: SystemSoundID = 0
            if AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError {
                soundIDs[sound] = id
            }
        }
        return soundIDs
    }

    // MARK: - Synthese

    static let sampleRate = 44_100.0

    private struct Note {
        var frequency: Double
        var endFrequency: Double?
        var start: Double
        var duration: Double
        var volume: Double
        /// 0 = reiner Sinus, 1 = obertonreich (weicher Rechteck-Charakter).
        var brightness: Double = 0.15
    }

    private static func notes(for sound: Sound) -> [Note] {
        switch sound {
        case .tap:
            return [Note(frequency: 720, endFrequency: 520, start: 0, duration: 0.045, volume: 0.25)]
        case .pop:
            return [Note(frequency: 420, endFrequency: 980, start: 0, duration: 0.08, volume: 0.4)]
        case .correct:
            return [
                Note(frequency: 880, start: 0, duration: 0.14, volume: 0.42),
                Note(frequency: 1318.5, start: 0.09, duration: 0.32, volume: 0.45),
            ]
        case .wrong:
            return [
                Note(frequency: 233, start: 0, duration: 0.16, volume: 0.42, brightness: 0.5),
                Note(frequency: 175, start: 0.13, duration: 0.28, volume: 0.42, brightness: 0.5),
            ]
        case .unlock:
            return [
                Note(frequency: 587, endFrequency: 1175, start: 0, duration: 0.16, volume: 0.36),
                Note(frequency: 1568, start: 0.14, duration: 0.12, volume: 0.32),
                Note(frequency: 2093, start: 0.22, duration: 0.3, volume: 0.3),
            ]
        case .complete:
            return [
                Note(frequency: 523.25, start: 0, duration: 0.16, volume: 0.4),
                Note(frequency: 659.25, start: 0.11, duration: 0.16, volume: 0.4),
                Note(frequency: 783.99, start: 0.22, duration: 0.16, volume: 0.4),
                Note(frequency: 1046.5, start: 0.33, duration: 0.6, volume: 0.45),
                Note(frequency: 783.99, start: 0.33, duration: 0.6, volume: 0.22),
            ]
        case .engine:
            // Tuckernder Kleinwagen: tiefe, kurze Stöße, die schneller und höher werden.
            var result: [Note] = []
            var time = 0.0
            var step = 0
            while time < 1.5 {
                let progress = time / 1.5
                let rev = sin(progress * .pi)
                result.append(Note(
                    frequency: 82 + 46 * rev,
                    endFrequency: 70 + 40 * rev,
                    start: time,
                    duration: 0.07,
                    volume: 0.30 * (0.55 + 0.45 * rev) * (step % 2 == 0 ? 1 : 0.8),
                    brightness: 0.8
                ))
                time += 0.085 - 0.03 * rev
                step += 1
            }
            return result
        }
    }

    /// 16-Bit-Mono-PCM-Samples des Sounds (für Tests direkt prüfbar).
    static func samples(for sound: Sound) -> [Int16] {
        let notes = notes(for: sound)
        let length = notes.map { $0.start + $0.duration }.max() ?? 0
        var buffer = [Double](repeating: 0, count: Int((length + 0.02) * sampleRate))

        for note in notes {
            let first = Int(note.start * sampleRate)
            let count = Int(note.duration * sampleRate)
            var phase = 0.0
            for i in 0..<count where first + i < buffer.count {
                let t = Double(i) / Double(count)
                let frequency = note.endFrequency.map { note.frequency + ($0 - note.frequency) * t }
                    ?? note.frequency
                phase += 2 * .pi * frequency / sampleRate
                let tone = sin(phase)
                    + note.brightness * 0.5 * sin(3 * phase)
                    + note.brightness * 0.25 * sin(5 * phase)
                // Kurzer Anschlag gegen Knackser, dann exponentielles Ausklingen.
                let attack = min(1, Double(i) / (0.004 * sampleRate))
                let release = min(1, Double(count - i) / (0.006 * sampleRate))
                let envelope = attack * release * exp(-3.2 * t)
                buffer[first + i] += tone * envelope * note.volume
            }
        }
        return buffer.map { Int16(max(-1, min(1, $0)) * 32_000) }
    }

    /// Vollständige WAV-Datei (RIFF-Header + PCM).
    static func wavData(for sound: Sound) -> Data {
        let pcm = samples(for: sound)
        let dataSize = UInt32(pcm.count * 2)
        var data = Data()

        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }

        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36) + dataSize)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        append(UInt32(16))                      // Länge des fmt-Blocks
        append(UInt16(1))                       // PCM
        append(UInt16(1))                       // Mono
        append(UInt32(sampleRate))
        append(UInt32(sampleRate) * 2)          // Byte-Rate
        append(UInt16(2))                       // Block-Ausrichtung
        append(UInt16(16))                      // Bit pro Sample
        data.append(contentsOf: Array("data".utf8))
        append(dataSize)
        for sample in pcm { append(sample) }
        return data
    }
}
