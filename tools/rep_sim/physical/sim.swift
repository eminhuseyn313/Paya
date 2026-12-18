import Foundation
struct RNG: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s } }
var rng = RNG(s: 7)
func nz(_ a: Double) -> Double { Double.random(in: -a...a, using: &rng) }

struct Sample { var acc: [Double]; var gyro: [Double]; var grav: [Double] }
struct Lift { let name: String; let strokeAmp: Double; let tiltDeg: Double; let period: Double; let reps: Int; let axis: [Double]; let tiltAxis: Int }

/// Physical model: wrist position x(t)=A sin(wt) along `axis` (a = A w^2), forearm tilt theta(t)=tilt*sin(wt) about a body axis.
func simulate(_ L: Lift, restSec: Double = 2, noise: Double = 0.006, jitter: Double = 0.06) -> [Sample] {
    let hz = 25.0
    var out: [Sample] = []
    func still() -> Sample {
        Sample(acc: [nz(noise), nz(noise), nz(noise)], gyro: [nz(0.02), nz(0.02), nz(0.02)], grav: [nz(0.003), nz(0.003), -1 + nz(0.003)])
    }
    for _ in 0..<Int(restSec*hz) { out.append(still()) }
    for _ in 0..<L.reps {
        let T = L.period * (1 + nz(jitter)); let n = Int(T*hz)
        for i in 0..<n {
            let ph = 2 * Double.pi * Double(i)/Double(n)
            let w = 2*Double.pi/T
            let aG = (L.strokeAmp * w*w * -sin(ph)) / 9.81
            let th = L.tiltDeg * .pi/180 * sin(ph)
            let om = L.tiltDeg * .pi/180 * w * cos(ph)
            var g = [0.0, 0.0, -1.0]
            // rotate gravity about tiltAxis
            let c = cos(th), s = sin(th)
            switch L.tiltAxis { case 0: g = [0, -s, -c]; case 1: g = [s, 0, -c]; default: g = [c*0 + s*0.7, s*0.7, -c] }
            var gy = [0.0, 0.0, 0.0]; gy[L.tiltAxis] = om
            out.append(Sample(acc: [aG*L.axis[0] + nz(noise), aG*L.axis[1] + nz(noise), aG*L.axis[2] + nz(noise)],
                              gyro: [gy[0]+nz(0.03), gy[1]+nz(0.03), gy[2]+nz(0.03)],
                              grav: [g[0]+nz(0.003), g[1]+nz(0.003), g[2]+nz(0.003)]))
        }
    }
    for _ in 0..<Int(6*hz) { out.append(still()) }
    return out
}
let lifts: [Lift] = [
  Lift(name: "bench press 3.5s", strokeAmp: 0.20, tiltDeg: 4, period: 3.5, reps: 8, axis: [0.2, 0.2, 0.96], tiltAxis: 0),
  Lift(name: "squat/goblet 4s", strokeAmp: 0.25, tiltDeg: 8, period: 4.0, reps: 8, axis: [0.1, 0.1, 0.99], tiltAxis: 0),
  Lift(name: "biceps curl 3s", strokeAmp: 0.24, tiltDeg: 45, period: 3.0, reps: 10, axis: [0.3, 0.3, 0.9], tiltAxis: 0),
  Lift(name: "hammer curl 2.5s", strokeAmp: 0.22, tiltDeg: 40, period: 2.5, reps: 10, axis: [0.3, 0.3, 0.9], tiltAxis: 1),
  Lift(name: "lateral raise 2.5s", strokeAmp: 0.25, tiltDeg: 45, period: 2.5, reps: 12, axis: [0.9, 0.2, 0.3], tiltAxis: 1),
  Lift(name: "row 2.5s", strokeAmp: 0.17, tiltDeg: 20, period: 2.5, reps: 10, axis: [0.2, 0.95, 0.2], tiltAxis: 0),
  Lift(name: "triceps pushdown 2.2s", strokeAmp: 0.15, tiltDeg: 25, period: 2.2, reps: 12, axis: [0.1, 0.1, 0.99], tiltAxis: 0),
  Lift(name: "shoulder press 3s", strokeAmp: 0.30, tiltDeg: 6, period: 3.0, reps: 8, axis: [0.1, 0.1, 0.99], tiltAxis: 0),
  Lift(name: "fast pushup/swing 1.2s", strokeAmp: 0.20, tiltDeg: 5, period: 1.2, reps: 15, axis: [0.1, 0.1, 0.99], tiltAxis: 1),
  Lift(name: "slow tempo curl 5s", strokeAmp: 0.24, tiltDeg: 45, period: 5.0, reps: 6, axis: [0.3, 0.3, 0.9], tiltAxis: 0),
  Lift(name: "heavy triple 4s", strokeAmp: 0.3, tiltDeg: 5, period: 4.0, reps: 3, axis: [0.1, 0.1, 0.99], tiltAxis: 0),
]
func runOld(_ s: [Sample]) -> Int? {
    var d = RepDetectorOld(sampleRate: 25); var res: Int? = nil
    for v in s { if let r = d.feed(v.acc[0], v.acc[1], v.acc[2]) { res = r.reps } }
    return res
}
func runNew(_ s: [Sample]) -> RepDetector.Result? {
    var d = RepDetector(sampleRate: 25); var res: RepDetector.Result? = nil
    for v in s { if let r = d.feed(v.acc[0], v.acc[1], v.acc[2], gyro: v.gyro, gravity: v.grav) { res = r } }
    return res
}
/// Random fidgeting / walking-like noise that must NOT count as a set.
func fidget(_ kind: Int) -> [Sample] {
    var out: [Sample] = []
    for i in 0..<(60*25) {
        let t = Double(i)/25
        var a = [nz(0.006), nz(0.006), nz(0.006)]; var gy = [nz(0.02), nz(0.02), nz(0.02)]; var g = [nz(0.003), nz(0.003), -1 + nz(0.003)]
        if kind == 0, (i/75) % 4 == 0 { a = [nz(0.12), nz(0.12), nz(0.12)]; gy = [nz(1.2), nz(1.2), nz(1.2)] }          // random gestures
        if kind == 1 { g[0] += 0.002 * t; a = [nz(0.01), nz(0.01), nz(0.01)] }                                          // slow drift, sitting
        if kind == 2, (i/200) % 2 == 0 { a = [nz(0.2), nz(0.2), nz(0.2)] }                                              // phone/typing bursts
        out.append(Sample(acc: a, gyro: gy, grav: g))
    }
    for _ in 0..<150 { out.append(Sample(acc: [nz(0.005), nz(0.005), nz(0.005)], gyro: [0, 0, 0], grav: [0, 0, -1])) }
    return out
}
