import Foundation

// MARK: - Why did AI not answer? (pure Foundation, tested on Linux)
//
// Turns "something failed" into ONE plain reason, a kind (so the screen can offer the right
// button: Sign in, Test AI connection) and a short code the owner can copy and send for help.
// No health data is ever in a code.

enum AIFailureKind: String {
    case signIn, expired, notDeployed, notConfigured, upstream, unusable, badRequest, offline, quota, other
}

struct AIFailure: Equatable {
    var kind: AIFailureKind
    var text: String
    /// Short, copyable: for example "srv502 bad model output".
    var code: String
}

enum AIFailureMapper {

    typealias Translate = (String) -> String

    static func map(status: Int?, detail: String, tr: Translate = { $0 }) -> AIFailure {
        let d = detail.lowercased()
        let code = "srv" + (status.map(String.init) ?? "none") + (detail.isEmpty ? "" : " " + detail)
        guard let status else {
            return AIFailure(kind: .offline, text: tr("Cannot reach the AI server. Check your connection and try again."), code: code)
        }
        switch status {
        case 401, 403:
            return AIFailure(kind: .expired, text: tr("Your sign-in has expired. Sign out and sign in again (Settings > Account)."), code: code)
        case 404:
            return AIFailure(kind: .notDeployed, text: tr("The AI server is not set up yet."), code: code)
        case 429:
            return AIFailure(kind: .quota, text: tr("You have used all your AI messages for this month."), code: code)
        case 400:
            return AIFailure(kind: .badRequest, text: tr("There is not enough logged yet for the AI. Log a meal, sleep or a workout first."), code: code)
        case 500 where d.contains("not configured"):
            return AIFailure(kind: .notConfigured, text: tr("The AI server has no AI key yet. Tell the Paya team."), code: code)
        case 502 where d.contains("bad model output"):
            return AIFailure(kind: .unusable, text: tr("The AI answered, but not in a form Paya can use. Try again in a moment."), code: code)
        case 502:
            return AIFailure(kind: .upstream, text: tr("Google's AI did not answer. Try again in a minute."), code: code)
        default:
            return AIFailure(kind: .other, text: tr("The AI server had a problem. Try again later."), code: code)
        }
    }

    /// From the message text SupabaseClient.askCoach throws:
    /// "Not signed in", "AI server error 502: bad model output", "quota reached".
    static func fromMessage(_ message: String, tr: Translate = { $0 }) -> AIFailure {
        let m = message.lowercased()
        if m.contains("not signed in") {
            return AIFailure(kind: .signIn, text: tr("AI needs a free Paya account. Sign in to use it."), code: "no token")
        }
        if m.contains("quota reached") {
            return map(status: 429, detail: "", tr: tr)
        }
        if let r = message.range(of: "AI server error ") {
            let rest = message[r.upperBound...]
            let digits = rest.prefix(while: { $0.isNumber })
            if let code = Int(digits) {
                var detail = String(rest.dropFirst(digits.count))
                if detail.hasPrefix(":") { detail = String(detail.dropFirst()) }
                return map(status: code, detail: detail.trimmingCharacters(in: .whitespaces), tr: tr)
            }
        }
        return AIFailure(kind: .other, text: tr("AI is not available right now."),
                         code: "other " + String(message.prefix(40)))
    }

    /// The AI answered but Paya could not use any of it.
    static func unreadable(tr: Translate = { $0 }) -> AIFailure {
        AIFailure(kind: .unusable, text: tr("The AI answered, but not in a form Paya can use. Try again in a moment."), code: "decode")
    }
}

// MARK: - The "Test AI connection" report

struct AITestStep: Equatable {
    var title: String
    var passed: Bool
    /// A short plain sentence: what is wrong, or "ok".
    var note: String
}

enum AIDiagnostics {

    /// One line to copy. Only yes/no flags, a status number, the server's short error and counts.
    static func code(on: Bool, consent: Bool, token: Bool, online: Bool,
                     status: Int?, detail: String, used: Int, limit: Int, pro: Bool, parse: String?) -> String {
        func f(_ b: Bool) -> String { b ? "1" : "0" }
        var s = "AI1 on=" + f(on) + " consent=" + f(consent) + " token=" + f(token) + " net=" + f(online)
        s += " srv=" + (status.map(String.init) ?? "-")
        if !detail.isEmpty { s += " '" + detail.replacingOccurrences(of: "'", with: "") + "'" }
        s += " used=" + String(used) + "/" + String(limit) + " pro=" + f(pro)
        if let parse { s += " parse=" + parse }
        return s
    }
}
