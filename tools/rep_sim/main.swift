import Foundation

struct RNG: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s } }
var rng = RNG(s: 42)
func noise(_ a: Double) -> Double { Double.random(in: -a...a, using: &rng) }

/// simulate: still lead-in, N reps of sinusoidal arm motion (period T s, amplitude A g, 3 axes), then still.
func simulate(reps: Int, period: Double, amp: Double, jitter: Double = 0.0, fade: Double = 0.0, noiseG: Double = 0.02) -> [[Double]] {
    let hz = 25.0
    var out: [[Double]] = []
    for _ in 0..<Int(1.5*hz) { out.append([noise(noiseG), noise(noiseG), noise(noiseG)]) }
    for r in 0..<reps {
        let T = period * (1 + noise(jitter))
        let a = amp * (1 - fade * Double(r) / Double(max(reps,1)))
        let n = Int(T*hz)
        for i in 0..<n {
            let ph = 2 * Double.pi * Double(i)/Double(n)
            out.append([a*sin(ph) + noise(noiseG), 0.4*a*sin(ph+0.6) + noise(noiseG), 0.2*a*cos(ph) + noise(noiseG)])
        }
    }
    for _ in 0..<Int(5*hz) { out.append([noise(noiseG), noise(noiseG), noise(noiseG)]) }
    return out
}

var START = 0.07, END = 0.04
func run(_ s: [[Double]]) -> RepDetector.Result? {
    var d = RepDetector(sampleRate: 25); d.startThreshold = START; d.endThreshold = END
    var res: RepDetector.Result? = nil
    for v in s { if let r = d.feed(v[0], v[1], v[2]) { res = r } }
    return res
}


func simulate2(reps: Int, period: Double, amp: Double, jitter: Double, noiseG: Double, asym: Bool, drift: Double) -> [[Double]] {
    let hz = 25.0
    var out: [[Double]] = []
    for _ in 0..<Int(1.5*hz) { out.append([noise(noiseG), noise(noiseG), noise(noiseG)]) }
    for _ in 0..<reps {
        let T = period * (1 + noise(jitter)); let n = Int(T*hz)
        for i in 0..<n {
            var x = Double(i)/Double(n)
            if asym { x = x < 0.35 ? x/0.35*0.5 : 0.5 + (x-0.35)/0.65*0.5 } // fast up, slow down
            let ph = 2*Double.pi*x
            out.append([amp*sin(ph)+drift+noise(noiseG), 0.5*amp*sin(ph+0.8)+noise(noiseG), 0.3*amp*cos(ph)+noise(noiseG)])
        }
        if Bool.random(using: &rng) && jitter > 0.2 { for _ in 0..<Int(0.4*hz) { out.append([noise(noiseG),noise(noiseG),noise(noiseG)]) } }
    }
    for _ in 0..<Int(5*hz) { out.append([noise(noiseG),noise(noiseG),noise(noiseG)]) }
    return out
}
struct Case { let name: String; let reps: Int; let period: Double; let amp: Double; let jit: Double; let nz: Double; let asym: Bool }
let cases: [Case] = [
 Case(name:"light/slow arm (curl, 0.10g, 3s)", reps:10, period:3, amp:0.10, jit:0.05, nz:0.03, asym:true),
 Case(name:"very slow tempo 5s", reps:6, period:5, amp:0.25, jit:0.05, nz:0.02, asym:true),
 Case(name:"fast reps 1.5s", reps:15, period:1.5, amp:0.5, jit:0.1, nz:0.03, asym:true),
 Case(name:"uneven tempo +-30%", reps:10, period:3, amp:0.3, jit:0.30, nz:0.03, asym:true),
 Case(name:"noisy sensor", reps:10, period:3, amp:0.2, jit:0.1, nz:0.05, asym:true),
 Case(name:"short set 3 reps", reps:3, period:3, amp:0.3, jit:0.05, nz:0.02, asym:true),
 Case(name:"short set 5 reps", reps:5, period:3, amp:0.3, jit:0.05, nz:0.02, asym:true),
 Case(name:"drifting wrist angle", reps:10, period:3, amp:0.3, jit:0.05, nz:0.03, asym:true),
]
for (st,en) in [(0.07,0.04)] {
START = st; END = en
print("=== start \(st) end \(en)")
var fp = 0
for k in 0..<30 {
    var sg: [[Double]] = []
    for i in 0..<Int(90*25) { let b = (i/50)%3 == k%3 ? 0.22 : 0.03; sg.append([noise(b),noise(b),noise(b)]) }
    for _ in 0..<125 { sg.append([noise(0.01),noise(0.01),noise(0.01)]) }
    if run(sg) != nil { fp += 1 }
}
print("false positives (random movement): \(fp)/30")
var tot=0, ex=0, w1=0, miss=0
print("case | true | detected (avg over 20 runs, exact/±1/miss)")
for c in cases {
  var e=0,w=0,m=0,sum=0
  for _ in 0..<20 {
    let r = run(simulate2(reps:c.reps,period:c.period,amp:c.amp,jitter:c.jit,noiseG:c.nz,asym:c.asym,drift:c.name.contains("drift") ? 0.15 : 0))
    if let r = r { sum += r.reps; if r.reps==c.reps {e+=1}; if abs(r.reps-c.reps)<=1 {w+=1} } else { m+=1 }
  }
  tot+=20; ex+=e; w1+=w; miss+=m
  print("\(c.name) | \(c.reps) | avg \(m==20 ? 0 : sum/(20-m)) | exact \(e)/20, ±1 \(w)/20, missed \(m)/20")
}
print("TOTAL \(tot): exact \(ex), ±1 \(w1), missed \(miss)")
}
// live count mid-set
var d = RepDetector(sampleRate:25); var live: [Int] = []
let sig = simulate2(reps:10,period:3,amp:0.3,jitter:0.05,noiseG:0.03,asym:true,drift:0)
for (i,v) in sig.enumerated() { _ = d.feed(v[0],v[1],v[2]); if i % 125 == 0, let la = d.liveAnalysis() { live.append(la.repTimes.count) } }
print("live rep count every 5s during a 10-rep set:", live)
