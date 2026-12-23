import SwiftUI
import HealthKit
import Combine

// MARK: - HRV check on demand (Noop-style idea D10, approved by Emin Dec 23)
//
// One minute sitting still. A short mind-and-body session keeps the heart sensor
// on; afterwards we read what the watch recorded in that minute, best first:
//   1. a beat-to-beat series  -> SDNN of the beat intervals (same unit as Apple's HRV)
//   2. an HRV (SDNN) sample the watch wrote during or right after the minute
//   3. neither: the calm pulse of that minute, labelled as pulse, never as HRV
// The result is compared with the user's 14-day HRV normal. The session is
// discarded, so no workout is saved to Health. Idea from the noop project
// feature list; no code copied.

private enum HRVL {
    static func t(_ en: String) -> String {
        let lang = String((Locale.preferredLanguages.first ?? "en").prefix(2))
        let row: [String: [String: String]] = [
            "Heart recovery": ["az": "Ürək bərpası", "tr": "Kalp toparlanması", "ru": "Восстановление сердца"],
            "HRV · 1 min still": ["az": "HRV · 1 dəq sakit otur", "tr": "HRV · 1 dk sakin otur", "ru": "ВСР · 1 мин не двигайтесь"],
            "Sit still · 1 min": ["az": "1 dəq sakit otur", "tr": "1 dk sakin otur", "ru": "1 мин не двигайтесь"],
            "Start": ["az": "Başla", "tr": "Başla", "ru": "Начать"],
            "Measuring": ["az": "Ölçür", "tr": "Ölçüyor", "ru": "Измерение"],
            "Again": ["az": "Yenidən", "tr": "Tekrar", "ru": "Ещё раз"],
            "Stop": ["az": "Dayandır", "tr": "Durdur", "ru": "Стоп"],
            "like your normal": ["az": "normal kimi", "tr": "normalin gibi", "ru": "как обычно"],
            "above your normal": ["az": "normaldan yuxarı", "tr": "normalinin üstünde", "ru": "выше нормы"],
            "below your normal": ["az": "normaldan aşağı", "tr": "normalinin altında", "ru": "ниже нормы"],
            "No heart-recovery reading · calm pulse": ["az": "Bərpa ölçülmədi · sakit nəbz", "tr": "Toparlanma ölçülemedi · sakin nabız", "ru": "Восстановление не измерено · пульс в покое"],
            "bpm": ["az": "döy/dəq", "tr": "atım/dk", "ru": "уд/мин"],
            "ms": ["az": "ms", "tr": "ms", "ru": "мс"],
            "No reading. Try again": ["az": "Ölçmə alınmadı. Yenidən cəhd et", "tr": "Ölçüm alınamadı. Tekrar dene", "ru": "Нет данных. Повторите"],
            "Finish your workout first": ["az": "Əvvəlcə məşqi bitir", "tr": "Önce antrenmanı bitir", "ru": "Сначала завершите тренировку"],
        ]
        return row[en]?[lang] ?? en
    }
}

struct HRVCheckView: View {
    @StateObject private var check = HRVCheckSession()

    var body: some View {
        VStack(spacing: 8) {
            switch check.phase {
            case .ready:
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 30)).foregroundColor(Color(hex: "3DD6C8"))
                Text(HRVL.t("Heart recovery")).font(.headline).multilineTextAlignment(.center)
                Text(HRVL.t("HRV · 1 min still")).font(.footnote).foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                Button(HRVL.t("Start")) { check.start() }
                    .tint(Color(hex: "3DD6C8"))
                    .disabled(WorkoutManager.shared.isActive)
                if WorkoutManager.shared.isActive {
                    Text(HRVL.t("Finish your workout first")).font(.footnote).foregroundColor(.secondary)
                }
            case .measuring(let left):
                ZStack {
                    Circle().stroke(Color.white.opacity(0.1), lineWidth: 8)
                    Circle().trim(from: 0, to: CGFloat(60 - left) / 60)
                        .stroke(Color(hex: "3DD6C8"), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(left)").font(.system(size: 30, weight: .bold, design: .rounded))
                }
                .frame(width: 100, height: 100)
                Text(HRVL.t("Measuring")).font(.footnote).foregroundColor(.secondary)
                Button(HRVL.t("Stop"), role: .cancel) { check.cancel() }
            case .result(let r):
                resultView(r)
                Button(HRVL.t("Again")) { check.reset() }
            }
        }
        .padding(.horizontal, 6)
        .onDisappear { check.cancel() }
    }

    @ViewBuilder private func resultView(_ r: HRVCheckSession.Reading) -> some View {
        switch r {
        case .hrv(let ms, let normal):
            Text(HRVL.t("Heart recovery")).font(.footnote).foregroundColor(.secondary)
            Text("\(Int(ms.rounded()))").font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundColor(Color(hex: "3DD6C8"))
            Text(compare(ms, normal).map { HRVL.t("ms") + " · " + HRVL.t($0) } ?? HRVL.t("ms")).font(.footnote).foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        case .pulse(let bpm):
            Text("\(bpm)").font(.system(size: 40, weight: .bold, design: .rounded))
            Text(HRVL.t("bpm")).font(.footnote).foregroundColor(.secondary)
            Text(HRVL.t("No heart-recovery reading · calm pulse")).font(.footnote).foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        case .none:
            Text(HRVL.t("No reading. Try again")).font(.footnote).multilineTextAlignment(.center)
        }
    }

    /// Within ±15 % of the 14-day normal counts as normal. No normal yet: no comparison shown.
    private func compare(_ ms: Double, _ normal: Double?) -> String? {
        guard let n = normal, n > 0 else { return nil }
        let r = ms / n
        return r > 1.15 ? "above your normal" : r < 0.85 ? "below your normal" : "like your normal"
    }
}

// MARK: - Session

@MainActor
final class HRVCheckSession: NSObject, ObservableObject {

    enum Reading { case hrv(Double, normal: Double?), pulse(Int), none }
    enum Phase { case ready, measuring(Int), result(Reading) }

    @Published var phase: Phase = .ready

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var timer: Timer?
    private var startDate = Date()
    private var pulses: [Double] = []
    private var secondsLeft = 60

    func start() {
        let hr = HKQuantityType(.heartRate)
        let hrv = HKQuantityType(.heartRateVariabilitySDNN)
        let read: Set<HKObjectType> = [hr, hrv, HKSeriesType.heartbeat()]
        store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: read) { ok, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if ok { self.begin() } else { self.phase = .result(.none) }
            }
        }
    }

    private func begin() {
        let cfg = HKWorkoutConfiguration()
        cfg.activityType = .mindAndBody
        cfg.locationType = .indoor
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: cfg)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: cfg)
            b.delegate = self
            session = s; builder = b
            pulses = []
            startDate = Date()
            s.startActivity(with: startDate)
            b.beginCollection(withStart: startDate) { _, _ in }
        } catch {
            phase = .result(.none); return
        }
        secondsLeft = 60
        phase = .measuring(secondsLeft)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
    }

    private func tick() {
        guard case .measuring = phase else { timer?.invalidate(); return }
        secondsLeft -= 1
        if secondsLeft <= 0 { timer?.invalidate(); timer = nil; finish() } else { phase = .measuring(secondsLeft) }
    }

    func cancel() {
        timer?.invalidate(); timer = nil
        stopSession()
        if case .measuring = phase { phase = .ready }
    }

    func reset() { phase = .ready }

    private func stopSession() {
        session?.end()
        builder?.endCollection(withEnd: Date()) { _, _ in
            Task { @MainActor [weak self] in self?.builder?.discardWorkout(); self?.builder = nil; self?.session = nil }
        }
    }

    private func finish() {
        let end = Date()
        stopSession()
        let start = startDate
        Task { @MainActor [weak self] in
            guard let self else { return }
            // The watch can write HRV a little after the minute ends.
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            let normal = await self.hrvNormal()
            if let sdnn = await self.beatSeriesSDNN(from: start, to: end.addingTimeInterval(60)) {
                self.phase = .result(.hrv(sdnn, normal: normal)); return
            }
            if let v = await self.hrvSample(from: start, to: end.addingTimeInterval(120)) {
                self.phase = .result(.hrv(v, normal: normal)); return
            }
            if !self.pulses.isEmpty {
                let calm = self.pulses.sorted()[self.pulses.count / 4]   // lower quartile = calm part
                self.phase = .result(.pulse(Int(calm.rounded()))); return
            }
            self.phase = .result(.none)
        }
    }

    // MARK: Reads

    private func hrvSample(from: Date, to: Date) async -> Double? {
        await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: HKQuantityType(.heartRateVariabilitySDNN),
                                  predicate: HKQuery.predicateForSamples(withStart: from, end: to),
                                  limit: 1,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, s, _ in
                cont.resume(returning: (s?.first as? HKQuantitySample)?.quantity.doubleValue(for: .secondUnit(with: .milli)))
            }
            store.execute(q)
        }
    }

    private func hrvNormal() async -> Double? {
        let from = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? Date()
        return await withCheckedContinuation { cont in
            let q = HKStatisticsQuery(quantityType: HKQuantityType(.heartRateVariabilitySDNN),
                                      quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: Date()),
                                      options: .discreteAverage) { _, st, _ in
                cont.resume(returning: st?.averageQuantity()?.doubleValue(for: .secondUnit(with: .milli)))
            }
            store.execute(q)
        }
    }

    /// SDNN (ms) of the beat-to-beat intervals in the newest heartbeat series in the window.
    private func beatSeriesSDNN(from: Date, to: Date) async -> Double? {
        let series: HKHeartbeatSeriesSample? = await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: HKSeriesType.heartbeat(),
                                  predicate: HKQuery.predicateForSamples(withStart: from, end: to),
                                  limit: 1,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, s, _ in
                cont.resume(returning: s?.first as? HKHeartbeatSeriesSample)
            }
            store.execute(q)
        }
        guard let series else { return nil }
        let rr: [Double] = await withCheckedContinuation { cont in
            var times: [Double] = []
            var gaps: [Bool] = []
            let q = HKHeartbeatSeriesQuery(heartbeatSeries: series) { _, t, gap, done, _ in
                times.append(t); gaps.append(gap)
                if done {
                    var out: [Double] = []
                    for i in 1..<max(1, times.count) where !gaps[i] {
                        let ms = (times[i] - times[i - 1]) * 1000
                        if ms > 300 && ms < 2000 { out.append(ms) }      // drop artefacts
                    }
                    cont.resume(returning: out)
                }
            }
            store.execute(q)
        }
        guard rr.count >= 20 else { return nil }
        let mean = rr.reduce(0, +) / Double(rr.count)
        return sqrt(rr.reduce(0) { $0 + pow($1 - mean, 2) } / Double(rr.count - 1))
    }
}

extension HRVCheckSession: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let hr = HKQuantityType(.heartRate)
        guard collectedTypes.contains(hr),
              let bpm = workoutBuilder.statistics(for: hr)?.mostRecentQuantity()?
                .doubleValue(for: HKUnit.count().unitDivided(by: .minute())) else { return }
        Task { @MainActor in self.pulses.append(bpm) }
    }
}
