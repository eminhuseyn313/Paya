// Paya: after an upload, waits for Apple to process the build, sets the "What to test" note,
// adds the build to every external TestFlight group and asks Apple for beta review.
// Run by release.sh:  swift tools/testflight/distribute.swift <buildNumber>
// Uses the same App Store Connect API key as release.sh (~/.paya_asc and ~/.paya_asc_key.p8).
import Foundation
import CryptoKit

let bundleId = "Paya.Paya"
let home = FileManager.default.homeDirectoryForCurrentUser.path
guard CommandLine.arguments.count > 1 else { print("usage: distribute.swift <build>"); exit(1) }
let buildNumber = CommandLine.arguments[1]

func cfg(_ key: String) -> String {
    let text = (try? String(contentsOfFile: home + "/.paya_asc", encoding: .utf8)) ?? ""
    for line in text.split(separator: "\n") where line.hasPrefix(key + "=") { return String(line.dropFirst(key.count + 1)) }
    return ""
}
let kid = cfg("KID"), iss = cfg("ISS")
guard let pem = try? String(contentsOfFile: home + "/.paya_asc_key.p8", encoding: .utf8),
      let key = try? P256.Signing.PrivateKey(pemRepresentation: pem) else { print("❌ API key not found. Run 2 Send to TestFlight once to set it up."); exit(1) }

func b64url(_ d: Data) -> String {
    d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
}
func token() -> String {
    let header = try! JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": kid, "typ": "JWT"])
    let now = Int(Date().timeIntervalSince1970)
    let payload = try! JSONSerialization.data(withJSONObject: ["iss": iss, "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"])
    let signing = b64url(header) + "." + b64url(payload)
    let sig = try! key.signature(for: Data(signing.utf8))
    return signing + "." + b64url(sig.rawRepresentation)
}

@discardableResult
func call(_ method: String, _ path: String, _ body: [String: Any]? = nil) -> (Int, [String: Any]) {
    var req = URLRequest(url: URL(string: "https://api.appstoreconnect.apple.com" + path)!)
    req.httpMethod = method
    req.setValue("Bearer " + token(), forHTTPHeaderField: "Authorization")
    if let body {
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
    }
    let sem = DispatchSemaphore(value: 0)
    var out: (Int, [String: Any]) = (0, [:])
    URLSession.shared.dataTask(with: req) { data, resp, _ in
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        out = (code, json)
        sem.signal()
    }.resume()
    sem.wait()
    return out
}
func items(_ j: [String: Any]) -> [[String: Any]] { j["data"] as? [[String: Any]] ?? [] }

// 1. App
let (_, apps) = call("GET", "/v1/apps?filter[bundleId]=\(bundleId)")
guard let appId = items(apps).first?["id"] as? String else { print("❌ App \(bundleId) not found in App Store Connect."); exit(1) }

// 2. Wait for the build to finish processing (up to 45 minutes)
print("Waiting for Apple to process build \(buildNumber) (usually 5–20 minutes)…")
var buildId: String?
for _ in 0..<90 {
    let (_, b) = call("GET", "/v1/builds?filter[app]=\(appId)&filter[version]=\(buildNumber)&limit=1")
    if let first = items(b).first, let attrs = first["attributes"] as? [String: Any] {
        let state = attrs["processingState"] as? String ?? ""
        if state == "VALID" { buildId = first["id"] as? String; break }
        if state == "FAILED" || state == "INVALID" { print("❌ Apple rejected build \(buildNumber) while processing (\(state)). Check your email."); exit(1) }
    }
    Thread.sleep(forTimeInterval: 30)
}
guard let buildId else { print("⏳ Build still processing after 45 min. Run again later: swift tools/testflight/distribute.swift \(buildNumber)"); exit(1) }
print("✅ Build \(buildNumber) is ready.")

// 3. "What to test" note
let notesPath = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("whats-new.txt").path
let notes = (try? String(contentsOfFile: notesPath, encoding: .utf8)) ?? ""
if !notes.isEmpty {
    let (_, locs) = call("GET", "/v1/builds/\(buildId)/betaBuildLocalizations")
    if let loc = items(locs).first?["id"] as? String {
        call("PATCH", "/v1/betaBuildLocalizations/\(loc)", ["data": ["type": "betaBuildLocalizations", "id": loc, "attributes": ["whatsNew": notes]]])
    } else {
        call("POST", "/v1/betaBuildLocalizations", ["data": ["type": "betaBuildLocalizations",
            "attributes": ["locale": "en-US", "whatsNew": notes],
            "relationships": ["build": ["data": ["type": "builds", "id": buildId]]]]])
    }
    print("✅ \"What to test\" note set.")
}

// 4. Add to every external group
let (_, groups) = call("GET", "/v1/betaGroups?filter[app]=\(appId)&limit=50")
let external = items(groups).filter { (($0["attributes"] as? [String: Any])?["isInternalGroup"] as? Bool) == false }
for g in external {
    guard let gid = g["id"] as? String else { continue }
    let name = (g["attributes"] as? [String: Any])?["name"] as? String ?? gid
    let (code, _) = call("POST", "/v1/betaGroups/\(gid)/relationships/builds", ["data": [["type": "builds", "id": buildId]]])
    print(code < 300 ? "✅ Added to tester group \"\(name)\"." : "⚠️ Could not add to \"\(name)\" (code \(code)). Add it by hand in TestFlight.")
}
if external.isEmpty { print("ℹ️ No external tester group found.") }

// 5. Ask Apple for beta review (needed before external testers get it; often approved within a day)
let (rc, rj) = call("POST", "/v1/betaAppReviewSubmissions", ["data": ["type": "betaAppReviewSubmissions",
    "relationships": ["build": ["data": ["type": "builds", "id": buildId]]]]])
if rc < 300 { print("✅ Sent to Apple's beta review. External testers get it once Apple approves.") }
else if rc == 409 || rc == 422 {
    let detail = ((rj["errors"] as? [[String: Any]])?.first?["detail"] as? String) ?? ""
    print("ℹ️ Beta review: \(detail.isEmpty ? "already submitted or not needed" : detail)")
} else { print("⚠️ Beta review request failed (code \(rc)). Submit it by hand in TestFlight.") }
print("Done.")
