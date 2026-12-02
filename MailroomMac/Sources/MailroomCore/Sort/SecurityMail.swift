import Foundation

/// Mail that carries a way into an account: sign-in codes, sign-in links and password resets.
/// It is never sent to Jev or Claude, whatever is turned on. Anyone holding it could use it.
public enum SecurityMail {
    /// Shown in place of a summary, and sent instead of the subject when a brief is written.
    public static let note = "Security email, such as a sign-in code or password reset. Kept on this Mac: open it to read."

    nonisolated(unsafe) private static let pattern = try! NSRegularExpression(pattern: [
        #"\b(verification|security|confirmation|authentication|access|login|log[- ]?in|sign[- ]?in|one[- ]time|2fa|mfa)[- ](code|pass[- ]?code|password|pin|link)s?\b"#,
        #"\byour (\w+ )?code is\b"#,
        #"\b(otp|passcode|magic link|two[- ]factor|2-step|password reset|reset (your |my )?password|forgot (your )?password)\b"#
    ].joined(separator: "|"), options: [.caseInsensitive])

    /// Looks at the subject, Gmail's preview and the start of the text.
    public static func matches(_ m: Message) -> Bool {
        let text = [m.subject, m.snippet, String(m.excerpt.prefix(1500))].joined(separator: "\n")
        return pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
