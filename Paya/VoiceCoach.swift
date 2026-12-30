import Foundation
import SwiftUI
import AVFoundation

/// Backlog W3 B (Emin, 24 Dec): "Nə vaxt danışsın, seç". A voice in your earbuds during the workout,
/// only at the moments you switch on in Settings → Səsli məşqçi (all off until you choose):
/// rest over (+ the next set), next exercise, a new record, halfway through the workout.
/// Also speaks for "Seti səslə yaz" (W4), so the two never talk over each other.
@MainActor
final class VoiceCoach: NSObject {
    static let shared = VoiceCoach()

    enum Moment: String, CaseIterable, Identifiable {
        case rest, next, record, half
        var id: String { rawValue }
        var key: String { "voice_coach_\(rawValue)" }
        var title: String {
            switch self {
            case .rest: return NCopy.t("When rest is over", "Fasilə bitəndə")
            case .next: return NCopy.t("Next exercise", "Növbəti hərəkət")
            case .record: return NCopy.t("On a new record", "Rekordda")
            case .half: return NCopy.t("Halfway through", "Məşqin yarısında")
            }
        }
        var sample: String {
            switch self {
            case .rest: return NCopy.t("Rest is over. Bench press, 80 kilos, 8 reps.", "Fasilə bitdi. Bench press, 80 kilo, 8 təkrar.")
            case .next: return NCopy.t("Next: Leg press, 120 kilos.", "Növbəti: Leg press, 120 kilo.")
            case .record: return NCopy.t("New record! 105 kilos.", "Yeni rekord! 105 kilo.")
            case .half: return NCopy.t("Halfway there.", "Yarısını etdin.")
            }
        }
    }

    private let synth = AVSpeechSynthesizer()
    private var saidHalfway = false

    /// Set by the workout screen's model: the next set as a spoken line ("Bench press, 80 kq, 8 dəfə").
    var nextSetLine: (() -> String?)?

    var isSpeaking: Bool { synth.isSpeaking }

    func isOn(_ m: Moment) -> Bool { UserDefaults.standard.bool(forKey: m.key) }
    var anyOn: Bool { Moment.allCases.contains { isOn($0) } }

    func sessionStarted() { saidHalfway = false }

    // MARK: Moments

    func restOver() {
        guard isOn(.rest) else { return }
        let next = nextSetLine?()
        speak(NCopy.t("Rest is over.", "Fasilə bitdi.") + (next.map { " " + $0 } ?? ""))
    }

    func nextExercise(_ line: String) {
        guard isOn(.next) else { return }
        speak(NCopy.f("Next: %@.", "Növbəti: %@.", line))
    }

    func record(_ weightText: String) {
        guard isOn(.record) else { return }
        speak(NCopy.f("New record! %@.", "Yeni rekord! %@.", weightText))
    }

    func progress(done: Int, total: Int) {
        guard isOn(.half), !saidHalfway, total >= 4, done * 2 >= total else { return }
        saidHalfway = true
        let left = total - done
        speak(NCopy.f("Halfway there. %lld sets to go.", "Yarısını etdin. %lld set qalıb.", left))
    }

    func preview() {
        let on = Moment.allCases.filter { isOn($0) }
        speak((on.isEmpty ? Moment.allCases : on).map(\.sample).joined(separator: " "))
    }

    // MARK: Speaking

    func speak(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
        try? session.setActive(true)
        let u = AVSpeechUtterance(string: text)
        // Dec 30 (copy audit 9932): an Azerbaijani voice first. iOS ships none today, so Turkish (closest
        // pronunciation) is the fallback before English, which would read Azerbaijani text much worse.
        let wanted = NCopy.t("en-US", "az-AZ")
        u.voice = AVSpeechSynthesisVoice(language: wanted)
            ?? (wanted == "az-AZ" ? AVSpeechSynthesisVoice(language: "tr-TR") : nil)
            ?? AVSpeechSynthesisVoice(language: "en-US")
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        synth.speak(u)
    }
}


/// Settings → Training → Səsli məşqçi: one switch per moment, plus "Dinlə" to hear it.
struct VoiceCoachSettingsView: View {
    @AppStorage(VoiceCoach.Moment.rest.key) private var rest = false
    @AppStorage(VoiceCoach.Moment.next.key) private var next = false
    @AppStorage(VoiceCoach.Moment.record.key) private var record = false
    @AppStorage(VoiceCoach.Moment.half.key) private var half = false

    var body: some View {
        List {
            Section {
                Toggle(VoiceCoach.Moment.rest.title, isOn: $rest)
                Toggle(VoiceCoach.Moment.next.title, isOn: $next)
                Toggle(VoiceCoach.Moment.record.title, isOn: $record)
                Toggle(VoiceCoach.Moment.half.title, isOn: $half)
            } footer: {
                Text(NCopy.t("Speaks in your AirPods or speaker during a workout.", "Məşq zamanı AirPods-da və ya dinamikdə danışır."))
            }
            .tint(Pulse.positive)
            Section {
                Button { VoiceCoach.shared.preview() } label: {
                    Label(NCopy.t("Listen", "Dinlə"), systemImage: "play.circle.fill")
                        .font(.pulse(size: 16, weight: .semibold)).frame(minHeight: 44)
                }
            }
        }
        .navigationTitle(NCopy.t("Voice coach", "Səsli məşqçi"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
