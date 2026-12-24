import Foundation
import AVFoundation
import Speech

/// Backlog W4 B (Emin, 24 Dec): "AirPods soruşur". After you tick a set, Paya asks in your earbuds
/// "How many reps?" and listens ~5 s. Say "8" (reps) or "80, 8" (weight, reps) and the set is corrected.
/// Off by default; turned on in Settings → Training. Silence or no match changes nothing.
@MainActor
final class VoiceSetLogger: NSObject {
    static let shared = VoiceSetLogger()
    static let enabledKey = "voice_set_log_enabled"

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: Self.enabledKey) }

    private let synth = AVSpeechSynthesizer()
    private let dictation = SpeechDictationService()
    private var transcript = ""
    private var pending: ((Double?, Int) -> Void)?
    private var listenTask: Task<Void, Never>?

    /// Asks after a set. `apply(weight, reps)` runs on the main actor when a number is heard.
    func ask(apply: @escaping (Double?, Int) -> Void) {
        guard isEnabled else { return }
        listenTask?.cancel()
        dictation.stop()
        pending = apply
        transcript = ""
        speak(NCopy.t("How many reps?", "Neçə dəfə vurdun?"))
        listenTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)   // let the question finish
            guard let self, !Task.isCancelled else { return }
            self.dictation.onTranscriptUpdate = { [weak self] t in self?.transcript = t }
            await self.dictation.start()
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            self.dictation.stop()
            self.finish()
        }
    }

    private func finish() {
        defer { pending = nil }
        guard let apply = pending, let parsed = Self.parse(transcript) else { return }
        apply(parsed.weight, parsed.reps)
        let said = parsed.weight.map { NCopy.f("%@ kilos, %lld reps saved", "%@ kq, %lld dəfə yazıldı", Self.num($0), parsed.reps) }
            ?? NCopy.f("%lld reps saved", "%lld dəfə yazıldı", parsed.reps)
        speak(said)
        Haptics.success()
    }

    private func speak(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
        try? session.setActive(true)
        let u = AVSpeechUtterance(string: text)
        // iOS has no Azerbaijani voice; Turkish reads Azerbaijani text closely.
        let lang = NCopy.t("en-US", "tr-TR")
        u.voice = AVSpeechSynthesisVoice(language: lang) ?? AVSpeechSynthesisVoice(language: "en-US")
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        synth.speak(u)
    }

    private static func num(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v)
    }

    // MARK: Parsing ("8", "80 8", "eighty eight", "səksən səkkiz")

    /// Numbers in order; reps = the last one, weight = the one before it.
    /// "80 8" / "səksən səkkiz" → 80 kg × 8. Three spoken numbers like "səksən beş səkkiz" → 85 kg × 8.
    nonisolated static func parse(_ text: String) -> (weight: Double?, reps: Int)? {
        var raw: [Double] = []
        let tokens = text.lowercased()
            .replacingOccurrences(of: ",", with: " ").replacingOccurrences(of: "×", with: " ")
            .split(whereSeparator: { $0 == " " || $0 == "x" || $0 == "-" })
        for tok in tokens {
            let t = String(tok).trimmingCharacters(in: .punctuationCharacters)
            if let v = Double(t.replacingOccurrences(of: ",", with: ".")) { raw.append(v) }
            else if let w = Self.wordValue(t) { raw.append(Double(w)) }
        }
        var numbers = raw
        if numbers.count >= 3, numbers[0] >= 20, numbers[0].truncatingRemainder(dividingBy: 10) == 0, numbers[1] < 10 {
            numbers = [numbers[0] + numbers[1]] + Array(numbers.dropFirst(2))
        }
        guard let last = numbers.last, last >= 1, last <= 100, last == last.rounded() else { return nil }
        let reps = Int(last)
        if numbers.count >= 2, let w = numbers.dropLast().last, w > 0, w <= 500 { return (w, reps) }
        return (nil, reps)
    }

    nonisolated private static func wordValue(_ t: String) -> Int? {
        let table: [String: Int] = [
            "bir": 1, "iki": 2, "üç": 3, "dörd": 4, "dört": 4, "beş": 5, "altı": 6, "yeddi": 7, "yedi": 7,
            "səkkiz": 8, "sekiz": 8, "doqquz": 9, "dokuz": 9, "on": 10, "iyirmi": 20, "yirmi": 20, "otuz": 30,
            "qırx": 40, "kırk": 40, "əlli": 50, "elli": 50, "altmış": 60, "yetmiş": 70, "səksən": 80, "seksen": 80,
            "doxsan": 90, "doksan": 90, "yüz": 100,
            "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
            "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16,
            "seventeen": 17, "eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
            "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90, "hundred": 100
        ]
        return table[t]
    }
}
