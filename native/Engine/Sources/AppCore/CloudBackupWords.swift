import Foundation

/* What the account says when the server turns a request down. The server's own text is never
   shown: it can name tables, columns and rules, and on sign-up it can say whether an email already
   has an account. Known answers get our words; anything else is one plain line with the status
   number, which is enough to look the failure up. */
public enum AccountWords {
    /// What was being asked of the sign-in service.
    public enum Doing: Sendable { case signIn, signUp, checkPassword, newPassword, recover, refresh }

    /// The line for anything not known.
    public static func unknown(_ status: Int) -> String { "Could not reach your account. Try again. (\(status))" }

    static let tooMany = "Too many tries. Wait a minute, then try again."

    /// A request to the account's tables that the server turned down.
    public static func rest(status: Int) -> String {
        status == 429 ? tooMany : unknown(status)
    }

    /// The sign-in service turned a request down. `code` is its error_code when it sends one,
    /// `said` its message (msg, error_description or message): both only ever matched, never shown.
    public static func auth(status: Int, code: String?, said: String?, doing: Doing) -> String {
        let code = (code ?? "").lowercased(), said = (said ?? "").lowercased()
        func has(_ codes: [String], _ phrases: [String]) -> Bool {
            codes.contains(code) || phrases.contains { said.contains($0) }
        }
        if status == 429 || has(["over_request_rate_limit", "over_email_send_rate_limit", "over_sms_send_rate_limit"], ["rate limit", "for security purposes"]) {
            return tooMany
        }
        if status >= 500 || status < 400 { return unknown(status) }
        if has(["email_not_confirmed"], ["email not confirmed"]) { return "Confirm your account from the email, then sign in." }
        if has(["email_address_invalid"], ["unable to validate email address", "invalid format"]) { return "That email address does not look right." }
        switch doing {
        case .signIn:
            if has(["invalid_credentials"], ["invalid login credentials"]) { return "That email and password don't match." }
        case .checkPassword:
            if has(["invalid_credentials"], ["invalid login credentials"]) { return "That is not your current password." }
        case .signUp:
            if has(["weak_password"], ["password should"]) { return "Choose a longer or stronger password." }
            if has(["signup_disabled", "email_provider_disabled"], ["signups not allowed", "signups are disabled"]) { return "New accounts are closed for now." }
            // Every other refusal reads the same, so an email that already has an account is not
            // told apart from any other reason.
            return "Could not create that account. If you already have one, sign in instead. (\(status))"
        case .newPassword:
            if has(["same_password"], ["should be different"]) { return "The new password is the same as the current one" }
            if has(["weak_password"], ["password should"]) { return "Choose a longer or stronger password." }
        case .recover, .refresh:
            break
        }
        return unknown(status)
    }
}
