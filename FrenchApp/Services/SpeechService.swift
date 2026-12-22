import AVFoundation
import os

/// Ein vorlesbarer Text samt Sprache (BCP-47, z. B. "fr-FR").
struct SpeechText: Hashable {
    let text: String
    let language: String
    /// Figur, die den Satz sagt (Szene, Gespräch) — sie hat ihre eigene Stimme.
    /// nil = die Hauptstimme der Sprache.
    var speaker: String?

    /// Schlüssel der Aufnahme in `index.json`: „Oui !“ klingt bei Paul anders als bei
    /// Julie. Gleich gebaut in `clip_key` (tools/generate_speech.py).
    var clipKey: String { speaker.map { "\($0)|\(text)" } ?? text }
}

/// Sprachausgabe der App: Prüfungs-/Hörverstehen-Audio und die
/// Lautsprecher-Buttons in Übungen und Vokabeltraining — Stimme der
/// jeweiligen Lernsprache (fr-FR bzw. de-DE), funktioniert offline.
///
/// Zuerst kommt die natürliche Stimme: mitgelieferte KI-Aufnahmen
/// (`SpeechClipLibrary`, erzeugt mit `tools/vertonen.sh`). Gibt es zu einem
/// Text keine Aufnahme — oder hat jemand in den Einstellungen eine iOS-Stimme
/// gewählt —, liest AVSpeechSynthesizer vor.
/// @unchecked Sendable: wird nur vom Main Thread benutzt (UI-Callbacks).
final class SpeechService: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate, @unchecked Sendable {
    static let shared = SpeechService()

    /// Abspieltempo der Aufnahmen auf A1/A2 (wie bisher etwas langsamer).
    static let beginnerClipRate: Float = 0.9

    private static let log = Logger(subsystem: "design.avrunding.frenchapp", category: "Speech")

    private let synthesizer = AVSpeechSynthesizer()
    private let clips: SpeechClipLibrary
    private var player: AVAudioPlayer?
    private var onFinish: (() -> Void)?
    /// Die laufende Ausgabe (Utterance oder Player), zu der `onFinish` gehört.
    /// `didFinish`/`didCancel` kommen asynchron — ohne diese Zuordnung würde der
    /// Abbruch der vorigen Ausgabe den Callback der nächsten auslösen und deren
    /// Button zurückspringen lassen.
    private var activePlayback: AnyObject?

    init(clips: SpeechClipLibrary = .shared) {
        self.clips = clips
        super.init()
        synthesizer.delegate = self
        // Anruf, Siri, Wecker: Der Player pausiert dann still und meldet nie
        // ein Ende — ohne Stopp blieben Abspielknöpfe (Prüfung!) gesperrt.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(audioSessionInterrupted(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
    }

    var isSpeaking: Bool { synthesizer.isSpeaking || (player?.isPlaying ?? false) }

    /// Läuft gerade eine mitgelieferte Aufnahme (statt der iOS-Stimme)?
    var isPlayingRecording: Bool { player?.isPlaying ?? false }

    /// Liest den Text vor; auf A1/A2 etwas langsamer (wie im Prüfungs-Audio).
    func speak(
        _ text: String, level: CEFRLevel, language: String = "fr-FR", speaker: String? = nil,
        onFinish: (() -> Void)? = nil
    ) {
        let speech = SpeechText(text: text, language: language, speaker: speaker)
        stop()
        self.onFinish = onFinish

        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)

        if Self.prefersRecordedVoice(for: language) {
            if let url = clips.url(for: speech), playClip(url, level: level) {
                return
            }
            #if DEBUG
            if clips.hasClips(for: language), !clips.isSkipped(speech) {
                Self.log.notice("Keine Aufnahme (\(language, privacy: .public)): \(text, privacy: .public)")
            }
            #endif
        }

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.voice(for: language)
        utterance.rate = level <= .a2 ? 0.42 : 0.48
        utterance.preUtteranceDelay = 0.3
        activePlayback = utterance
        synthesizer.speak(utterance)
    }

    func speak(_ speech: SpeechText, level: CEFRLevel = .a2, onFinish: (() -> Void)? = nil) {
        speak(speech.text, level: level, language: speech.language, speaker: speech.speaker, onFinish: onFinish)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        // AVAudioPlayer.stop() meldet kein didFinish — der Callback kommt unten.
        player?.stop()
        player = nil
        // Direkt aufräumen, damit kein Abspiel-Button im "Läuft …"-Zustand
        // hängen bleibt. Das zugehörige didCancel trifft danach ins Leere —
        // sonst würde es den Callback der nächsten Ausgabe erwischen.
        finish(activePlayback)
    }

    /// Spielt eine Aufnahme ab; false, wenn sie sich nicht öffnen lässt
    /// (dann übernimmt die iOS-Stimme).
    private func playClip(_ url: URL, level: CEFRLevel) -> Bool {
        guard let player = try? AVAudioPlayer(contentsOf: url) else {
            Self.log.error("Aufnahme nicht lesbar: \(url.lastPathComponent, privacy: .public)")
            return false
        }
        player.delegate = self
        player.enableRate = true
        player.rate = level <= .a2 ? Self.beginnerClipRate : 1.0
        guard player.prepareToPlay() else { return false }
        self.player = player
        activePlayback = player
        #if DEBUG
        Self.log.debug("Aufnahme: \(url.lastPathComponent, privacy: .public)")
        #endif
        guard player.play() else {
            self.player = nil
            activePlayback = nil
            return false
        }
        return true
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finish(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finish(utterance)
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if self.player === player { self.player = nil }
        finish(player)
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        if self.player === player { self.player = nil }
        finish(player)
    }

    @objc private func audioSessionInterrupted(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: raw) == .began
        else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.player != nil else { return }
            self.stop()
        }
    }

    /// Ruft den Callback genau einmal auf, und nur für die Ausgabe, zu der
    /// er gehört. Zustand wird vor dem Aufruf gelöst: Der Callback darf
    /// seinerseits `speak` auslösen.
    private func finish(_ playback: AnyObject?) {
        guard onFinish != nil || activePlayback != nil else { return }
        guard playback === activePlayback else { return }
        let pending = onFinish
        onFinish = nil
        activePlayback = nil
        pending?()
    }

    // MARK: - Stimmenwahl

    /// Gespeicherter Wert für „immer die iOS-Stimme (beste installierte)“.
    static let appleVoiceSetting = "apple"

    /// Vorschau-Satz in den Einstellungen. Bewusst nicht lokalisiert: Er ist
    /// Lernsprachen-Text und muss exakt zur mitgelieferten Aufnahme passen.
    static func previewText(for direction: CourseDirection) -> String {
        direction == .german
            ? "Hallo! So klingt deine deutsche Stimme."
            : "Bonjour ! Voici ta voix française."
    }

    /// UserDefaults-Schlüssel der gewählten Stimme, pro Sprache ("voice.fr").
    /// Leer = natürliche Stimme (Aufnahmen), sonst beste iOS-Stimme;
    /// `appleVoiceSetting` = beste iOS-Stimme; sonst eine Stimmen-ID.
    static func voiceDefaultsKey(for language: String) -> String {
        "voice.\(String(language.prefix(2)))"
    }

    /// Aufnahmen nutzen, solange keine iOS-Stimme ausdrücklich gewählt ist.
    static func prefersRecordedVoice(for language: String) -> Bool {
        let setting = UserDefaults.standard.string(forKey: voiceDefaultsKey(for: language)) ?? ""
        return setting.isEmpty
    }

    /// Alle installierten Stimmen der Sprache, beste Qualität zuerst.
    static func availableVoices(for language: String) -> [AVSpeechSynthesisVoice] {
        let prefix = String(language.prefix(2))
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(prefix) }
            .sorted {
                if $0.quality != $1.quality { return rank($0.quality) > rank($1.quality) }
                // Exakte Region (fr-FR) vor Varianten (fr-CA).
                if ($0.language == language) != ($1.language == language) {
                    return $0.language == language
                }
                return $0.name < $1.name
            }
    }

    static func qualityLabel(for voice: AVSpeechSynthesisVoice) -> String? {
        switch voice.quality {
        case .premium: return String(localized: "Premium")
        case .enhanced: return String(localized: "Hohe Qualität")
        default: return nil
        }
    }

    /// In den Einstellungen gewählte iOS-Stimme — nil heißt „beste installierte".
    static func selectedVoiceID(for language: String) -> String? {
        let id = UserDefaults.standard.string(forKey: voiceDefaultsKey(for: language))
        guard let id, !id.isEmpty, id != appleVoiceSetting else { return nil }
        return id
    }

    /// Gewählte Stimme, falls (noch) installiert; sonst die beste verfügbare.
    static func voice(for language: String) -> AVSpeechSynthesisVoice? {
        if let id = selectedVoiceID(for: language),
           let chosen = AVSpeechSynthesisVoice(identifier: id) {
            return chosen
        }
        return availableVoices(for: language).first
            ?? AVSpeechSynthesisVoice(language: language)
    }

    private static func rank(_ quality: AVSpeechSynthesisVoiceQuality) -> Int {
        switch quality {
        case .premium: return 3
        case .enhanced: return 2
        default: return 1
        }
    }
}
