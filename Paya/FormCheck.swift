import SwiftUI
@preconcurrency import AVFoundation
import Vision

// MARK: - Backlog U1 A (Emin, Dec 24): film one set, every rep gets a colour and one tip
// The phone watches your set live with Apple's body-pose detection (on the device, no upload,
// nothing saved). Each rep is scored on range of motion, lockout, speed and left/right balance.
// Green = good, amber = one thing to fix, red = rep was clearly short.

nonisolated enum FormJoint { case knee, hip, elbow }

nonisolated struct FormProfile {
    let joint: FormJoint
    let bottom: Double      // angle the rep should reach at the bottom (degrees)
    let top: Double         // angle at full extension
    let shortTip: (String, String)
    let lockTip: (String, String)

    static func forExercise(_ name: String) -> FormProfile {
        let n = name.lowercased()
        func has(_ w: [String]) -> Bool { w.contains { n.contains($0) } }
        if has(["deadlift", "rdl", "romanian", "hip thrust", "good morning", "swing", "hinge"]) {
            return FormProfile(joint: .hip, bottom: 110, top: 165,
                               shortTip: ("Hinge deeper at the hips", "Ombadan daha çox əyil"),
                               lockTip: ("Stand fully tall at the top", "Yuxarıda tam düzəl"))
        }
        if has(["squat", "lunge", "split", "step-up", "leg press", "goblet", "pistol"]) {
            return FormProfile(joint: .knee, bottom: 100, top: 160,
                               shortTip: ("Go a bit lower", "Bir az da aşağı en"),
                               lockTip: ("Straighten your legs at the top", "Yuxarıda ayaqları düzəlt"))
        }
        if has(["curl", "row", "pulldown", "pull-up", "chin-up", "face pull"]) {
            return FormProfile(joint: .elbow, bottom: 60, top: 150,
                               shortTip: ("Pull all the way in", "Sona qədər çək"),
                               lockTip: ("Let your arms straighten", "Qolları tam aç"))
        }
        return FormProfile(joint: .elbow, bottom: 95, top: 160,
                           shortTip: ("Lower it further", "Daha aşağı endir"),
                           lockTip: ("Lock your arms at the top", "Yuxarıda qolları tam aç"))
    }
}

nonisolated struct FormRep: Identifiable {
    enum Grade { case good, fix, short }
    let id: Int
    let minAngle: Double
    let maxAngle: Double
    let seconds: Double
    let imbalance: Double
    let thumb: CGImage?
    var grade: Grade = .good
    var tip: String = ""
}

/// Runs body-pose detection on camera frames and splits the angle trace into reps.
nonisolated final class FormAnalyzer: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let profile: FormProfile
    var onRep: (@MainActor (FormRep) -> Void)?
    var onAngle: (@MainActor (Double?) -> Void)?

    private let lock = NSLock()
    private var counting = false
    private var frame = 0
    private var high: Double = 0
    private var low: Double = 999
    private var lowThumb: CGImage?
    private var down = false
    private var downAt = Date()
    private var sideGap: [Double] = []
    private var reps = 0
    private let ci = CIContext()

    init(profile: FormProfile) { self.profile = profile }

    func setCounting(_ on: Bool) {
        lock.lock(); counting = on; high = 0; low = 999; down = false; lowThumb = nil; sideGap = []; if on { reps = 0 }; lock.unlock()
    }

    private func angle(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Double {
        let v1 = CGVector(dx: a.x - b.x, dy: a.y - b.y), v2 = CGVector(dx: c.x - b.x, dy: c.y - b.y)
        let dot = v1.dx * v2.dx + v1.dy * v2.dy
        let m = (hypot(v1.dx, v1.dy) * hypot(v2.dx, v2.dy))
        guard m > 0 else { return 180 }
        let cosine: Double = Double(max(-1, min(1, dot / m)))
        return Foundation.acos(cosine) * 180 / Double.pi
    }

    private func sideAngle(_ p: VNHumanBodyPoseObservation, left: Bool) -> (Double, Float)? {
        typealias J = VNHumanBodyPoseObservation.JointName
        let names: (J, J, J)
        switch profile.joint {
        case .knee: names = left ? (.leftHip, .leftKnee, .leftAnkle) : (.rightHip, .rightKnee, .rightAnkle)
        case .hip: names = left ? (.leftShoulder, .leftHip, .leftKnee) : (.rightShoulder, .rightHip, .rightKnee)
        case .elbow: names = left ? (.leftShoulder, .leftElbow, .leftWrist) : (.rightShoulder, .rightElbow, .rightWrist)
        }
        guard let a = try? p.recognizedPoint(names.0), let b = try? p.recognizedPoint(names.1),
              let c = try? p.recognizedPoint(names.2) else { return nil }
        let conf = min(a.confidence, b.confidence, c.confidence)
        guard conf > 0.3 else { return nil }
        return (angle(a.location, b.location, c.location), conf)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        frame += 1
        guard frame % 2 == 0, let px = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }   // ~15 fps
        let req = VNDetectHumanBodyPoseRequest()
        try? VNImageRequestHandler(cvPixelBuffer: px, orientation: .right).perform([req])
        guard let pose = req.results?.first else { Task { @MainActor in self.onAngle?(nil) }; return }
        let l = sideAngle(pose, left: true), r = sideAngle(pose, left: false)
        guard let best = [l, r].compactMap({ $0 }).max(by: { $0.1 < $1.1 }) else { Task { @MainActor in self.onAngle?(nil) }; return }
        let a = best.0
        Task { @MainActor in self.onAngle?(a) }

        lock.lock(); defer { lock.unlock() }
        guard counting else { return }
        if let l, let r { sideGap.append(abs(l.0 - r.0)) }
        if !down {
            high = max(high, a)
            if high - a > 35 { down = true; downAt = Date(); low = a; lowThumb = nil }
        } else {
            if a < low {
                low = a
                if frame % 4 == 0 { lowThumb = thumb(px) }
            }
            if a - low > 35 {
                // Rep done: back up by at least 35° from the bottom.
                reps += 1
                if lowThumb == nil { lowThumb = thumb(px) }
                let gap = sideGap.isEmpty ? 0 : sideGap.sorted()[sideGap.count / 2]
                let rep = FormRep(id: reps, minAngle: low, maxAngle: high, seconds: Date().timeIntervalSince(downAt),
                                  imbalance: gap, thumb: lowThumb)
                down = false; high = a; sideGap = []
                Task { @MainActor in self.onRep?(rep) }
            }
        }
    }

    private func thumb(_ px: CVPixelBuffer) -> CGImage? {
        let img = CIImage(cvPixelBuffer: px).oriented(.right)
        let s = 240 / max(img.extent.width, img.extent.height)
        return ci.createCGImage(img.transformed(by: CGAffineTransform(scaleX: s, y: s)), from: img.extent.applying(CGAffineTransform(scaleX: s, y: s)))
    }
}

enum FormScorer {
    static func grade(_ reps: [FormRep], profile p: FormProfile) -> [FormRep] {
        let bestDepth = reps.map(\.minAngle).min() ?? p.bottom
        return reps.map { r in
            var r = r
            if r.minAngle > p.bottom + 25 && r.minAngle > bestDepth + 20 {
                r.grade = .short; r.tip = NCopy.t(p.shortTip.0, p.shortTip.1)
            } else if r.minAngle > p.bottom + 10 {
                r.grade = .fix; r.tip = NCopy.t(p.shortTip.0, p.shortTip.1)
            } else if r.maxAngle < p.top - 15 {
                r.grade = .fix; r.tip = NCopy.t(p.lockTip.0, p.lockTip.1)
            } else if r.seconds < 0.9 {
                r.grade = .fix; r.tip = NCopy.t("Slow down on the way down", "Aşağı yavaş en")
            } else if r.imbalance > 20 {
                r.grade = .fix; r.tip = NCopy.t("One side lags behind", "Bir tərəf geri qalır")
            } else {
                r.grade = .good; r.tip = NCopy.t("Good: full range, steady", "Yaxşı: tam hərəkət, sabit")
            }
            return r
        }
    }
}

@MainActor
@Observable
final class FormCamera {
    let session = AVCaptureSession()
    let analyzer: FormAnalyzer
    private let queue = DispatchQueue(label: "paya.formcheck")
    var allowed: Bool? = nil
    var bodySeen = false
    var reps: [FormRep] = []
    var counting = false

    init(profile: FormProfile) {
        analyzer = FormAnalyzer(profile: profile)
        analyzer.onRep = { [weak self] r in self?.reps.append(r); Haptics.light() }
        analyzer.onAngle = { [weak self] a in self?.bodySeen = a != nil }
    }

    func start() async {
        let ok = await AVCaptureDevice.requestAccess(for: .video)
        allowed = ok
        guard ok else { return }
        let s = session, a = analyzer, q = queue
        q.async {
            if !s.inputs.isEmpty { if !s.isRunning { s.startRunning() }; return }
            s.beginConfiguration()
            s.sessionPreset = .vga640x480
            // Back camera: the phone stands on the floor or a bench facing you.
            if let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
               let input = try? AVCaptureDeviceInput(device: cam), s.canAddInput(input) { s.addInput(input) }
            let out = AVCaptureVideoDataOutput()
            out.alwaysDiscardsLateVideoFrames = true
            out.setSampleBufferDelegate(a, queue: q)
            if s.canAddOutput(out) { s.addOutput(out) }
            s.commitConfiguration()
            s.startRunning()
        }
    }

    func stop() { let s = session; queue.async { s.stopRunning() } }

    func toggle() {
        counting.toggle()
        if counting { reps = [] }
        analyzer.setCounting(counting)
        Haptics.success()
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    final class V: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> V {
        let v = V(); v.preview.session = session; v.preview.videoGravity = .resizeAspectFill; return v
    }
    func updateUIView(_ uiView: V, context: Context) {}
}

/// Full-screen: camera while you lift, then the rep scores.
struct FormCheckView: View {
    let exerciseName: String
    @Environment(\.dismiss) private var dismiss
    @State private var cam: FormCamera
    @State private var graded: [FormRep]? = nil
    @State private var picked = 1
    private let profile: FormProfile

    init(exerciseName: String) {
        self.exerciseName = exerciseName
        let p = FormProfile.forExercise(exerciseName)
        profile = p
        _cam = State(initialValue: FormCamera(profile: p))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let graded { results(graded) } else { camera }
        }
        .task { await cam.start() }
        .onDisappear { cam.stop() }
    }

    private var camera: some View {
        ZStack {
            if cam.allowed == false {
                VStack(spacing: 12) {
                    Image(systemName: "video.slash.fill").font(.system(size: 40)).foregroundColor(.white)
                    Text(verbatim: NCopy.t("Camera is off for Paya", "Paya üçün kamera bağlıdır"))
                        .font(.pulse(size: 17, weight: .semibold)).foregroundColor(.white)
                    Button { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } label: {
                        Text(verbatim: NCopy.t("Open Settings", "Ayarları aç")).font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(.white).padding(.horizontal, 20).frame(minHeight: 44)
                            .background(Capsule().fill(Pulse.energy))
                    }
                }
            } else {
                CameraPreview(session: cam.session).ignoresSafeArea()
            }
            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundColor(.white)
                            .frame(width: 44, height: 44).background(Circle().fill(.black.opacity(0.5)))
                    }
                    .accessibilityLabel(Text(verbatim: NCopy.t("Close", "Bağla")))
                    Spacer()
                    Text(verbatim: cam.bodySeen ? NCopy.t("I can see you", "Səni görürəm") : NCopy.t("Step into the frame", "Kadra gir"))
                        .font(.pulse(size: 14, weight: .semibold)).foregroundColor(.white)
                        .padding(.horizontal, 12).frame(minHeight: 36)
                        .background(Capsule().fill(cam.bodySeen ? Pulse.positive.opacity(0.85) : .black.opacity(0.5)))
                }
                .padding(.horizontal, 16)
                Spacer()
                if cam.counting {
                    Text(verbatim: "\(cam.reps.count)")
                        .font(.system(size: 88, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundColor(.white).shadow(radius: 8)
                        .accessibilityLabel(Text(verbatim: NCopy.f("%lld reps", "%lld təkrar", cam.reps.count)))
                } else {
                    Text(verbatim: NCopy.t("Stand the phone 2–3 m away, side on", "Telefonu 2–3 m uzağa, yandan qoy"))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(.white)
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .background(Capsule().fill(.black.opacity(0.5)))
                }
                Button {
                    if cam.counting {
                        cam.toggle()
                        graded = FormScorer.grade(cam.reps, profile: profile)
                        picked = graded?.first(where: { $0.grade != .good })?.id ?? 1
                        cam.stop()
                    } else { cam.toggle() }
                } label: {
                    Text(verbatim: cam.counting ? NCopy.t("Finish set", "Seti bitir") : NCopy.t("Start", "Başla"))
                        .font(.pulse(size: 17, weight: .semibold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(RoundedRectangle(cornerRadius: 18).fill(cam.counting ? Pulse.critical : Pulse.energy))
                }
                .buttonStyle(.plain)
                .disabled(cam.allowed != true)
                .padding(16)
            }
        }
    }

    private func color(_ g: FormRep.Grade) -> Color {
        switch g { case .good: return Pulse.positive; case .fix: return Pulse.warning; case .short: return Pulse.critical }
    }

    private func results(_ reps: [FormRep]) -> some View {
        let good = reps.filter { $0.grade == .good }.count
        let sel = reps.first { $0.id == picked }
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(verbatim: Tr.exercise(exerciseName)).font(.pulse(size: 17, weight: .semibold)).foregroundColor(.white)
                Spacer()
                Button { dismiss() } label: {
                    Text(verbatim: NCopy.t("Done", "Hazır")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.energy)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            if reps.isEmpty {
                Text(verbatim: NCopy.t("No reps seen. Keep your whole body in the frame.", "Təkrar görünmədi. Bütün bədən kadrda olsun."))
                    .font(.pulse(size: 15)).foregroundColor(.white.opacity(0.8))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: "\(good)/\(reps.count)").font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(.white)
                    Text(verbatim: NCopy.t("good reps", "düzgün təkrar")).font(.pulse(size: 15)).foregroundColor(.white.opacity(0.7))
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(reps) { r in
                            Button { Haptics.light(); picked = r.id } label: {
                                Text(verbatim: "\(r.id)").font(.pulse(size: 15, weight: .bold)).foregroundColor(.white)
                                    .frame(width: 44, height: 44)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(color(r.grade)))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white, lineWidth: picked == r.id ? 3 : 0).padding(-3))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: NCopy.f("Rep %lld", "Təkrar %lld", r.id) + ": " + r.tip))
                        }
                    }
                    .padding(4)
                }
                if let sel {
                    HStack(alignment: .top, spacing: 12) {
                        if let t = sel.thumb {
                            Image(decorative: t, scale: 1).resizable().scaledToFill()
                                .frame(width: 84, height: 112).clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: NCopy.f("Rep %lld", "Təkrar %lld", sel.id)).font(.pulse(size: 13)).foregroundColor(.white.opacity(0.6))
                            Text(verbatim: sel.tip).font(.pulse(size: 17, weight: .semibold)).foregroundColor(color(sel.grade))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.08)))
                }
            }
            Spacer()
            Button {
                graded = nil; picked = 1
                Task { await cam.start() }
            } label: {
                Text(verbatim: NCopy.t("Film another set", "Daha bir set çək")).font(.pulse(size: 16, weight: .semibold))
                    .foregroundColor(.white).frame(maxWidth: .infinity, minHeight: 50)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
    }
}

/// The button on exercise pages that opens the form check.
struct FormCheckButton: View {
    let exerciseName: String
    @State private var open = false
    var body: some View {
        Button { Haptics.light(); open = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "video.fill").foregroundColor(Pulse.energy)
                Text(verbatim: NCopy.t("Check my form", "Formamı yoxla")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 14).frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .fullScreenCover(isPresented: $open) { FormCheckView(exerciseName: exerciseName) }
    }
}
