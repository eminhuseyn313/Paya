import Foundation

/// Dec 26 (Emin: "Dəvət internet olsa da yalandan yoxdur deyir, işləmir").
/// Every Gym Duo / challenge / invite failure used to say "check the internet", even when the
/// phone was online and the server had answered (most often: the database step not run yet,
/// so the new tables don't exist). This turns any error into the real cause, in one short line.
nonisolated enum ServerProblem {
    enum Kind { case offline, signedOut, setupMissing, refused, serverDown, other }

    static func kind(of error: Error) -> Kind {
        if let u = error as? URLError {
            switch u.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
                 .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .timedOut:
                return .offline
            default: return .other
            }
        }
        guard let e = error as? SupabaseClient.SyncError else { return .other }
        switch e {
        case .networkError: return .offline
        case .auth: return .signedOut
        case .server(_, let status, let code):
            // PGRST205 / PGRST202 / 42P01 / 42883: a table or function the app needs isn't in the database.
            if let code, ["PGRST205", "PGRST202", "42P01", "42883", "PGRST204", "42703"].contains(code) { return .setupMissing }
            if status == 404 { return .setupMissing }
            if status == 401 { return .signedOut }
            if status == 403 || code == "42501" { return .refused }
            if status >= 500 { return .serverDown }
            return .other
        default: return .other
        }
    }

    /// One plain line for the screen. `action` is what failed, e.g. "Couldn't start it." / "Başlamadı."
    static func text(for error: Error, action: (en: String, az: String)? = nil) -> String {
        let reason: String
        switch kind(of: error) {
        case .offline:
            reason = NCopy.t("No internet connection.", "İnternet yoxdur.")
        case .signedOut:
            reason = NCopy.t("Sign in to Paya first (Settings › Account).", "Əvvəl Paya hesabına daxil ol (Ayarlar › Hesab).")
        case .setupMissing:
            reason = NCopy.t("The database step isn't done yet: on the Mac double-click \"4 Copy Database Setup\" and press Run in Supabase.",
                             "Baza addımı hələ edilməyib: Mac-də \"4 Copy Database Setup\"-a iki dəfə klik et və Supabase-də Run bas.")
        case .refused:
            reason = NCopy.t("The server refused it. Run \"4 Copy Database Setup\" again.",
                             "Server qəbul etmədi. \"4 Copy Database Setup\"-u yenidən işə sal.")
        case .serverDown:
            reason = NCopy.t("The server isn't answering right now. Try again in a minute.",
                             "Server hazırda cavab vermir. Bir dəqiqədən sonra yenə yoxla.")
        case .other:
            reason = NCopy.t("Something went wrong. Try again.", "Nəsə alınmadı. Yenə yoxla.") + code(of: error)
        }
        guard let action else { return reason }
        return NCopy.t(action.en, action.az) + " " + reason
    }

    /// A short code so a screenshot tells what happened, e.g. " (403 · 42501)".
    private static func code(of error: Error) -> String {
        if case .server(_, let status, let code)? = error as? SupabaseClient.SyncError {
            return " (\(status)\(code.map { " · \($0)" } ?? ""))"
        }
        return ""
    }
}
