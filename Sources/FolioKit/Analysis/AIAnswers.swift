import Foundation

/// How AI answers are named and chosen. Nobody picks a provider: the backend asks Gemini, then Groq, among those an
/// admin switched on, and keeps one analysis per subject.
public enum AIAnswers {
    /// The name of who wrote a saved analysis; an unknown provider is shown as sent.
    public static func providerName(_ code: String) -> String {
        ["GEMINI": "Gemini", "GROQ": "Groq", "CLAUDE": "Claude"][code] ?? code
    }

    /// The one being written now, else the newest saved one (a subject saved before only one was kept can still have two).
    public static func latest<T>(_ answers: [T], generatedAt: (T) -> Date?) -> T? {
        answers.first { generatedAt($0) == nil }
            ?? answers.max { (generatedAt($0) ?? .distantPast) < (generatedAt($1) ?? .distantPast) }
    }

    /// Why a new answer cannot be asked for: the saved one was written on the current calendar day. Nil when it can; an admin always can.
    public static func fetchBlock(generatedAt: Date?, isAdmin: Bool, now: Date = Date(), calendar: Calendar = .current) -> String? {
        guard !isAdmin, let generatedAt, calendar.isDate(generatedAt, inSameDayAs: now) else { return nil }
        return "Analysed today. You can fetch a new one tomorrow."
    }

    /// A reason without the AI services' names.
    public static func withoutProviderNames(_ reason: String) -> String {
        reason.replacingOccurrences(of: "\\b(Gemini|Groq|Claude)\\b", with: "the AI service", options: .regularExpression)
            .replacingOccurrences(of: "(^|\\. )the AI", with: "$1The AI", options: .regularExpression)
    }

    /// One plain message for a request no provider could answer: what happened, then each different reason once.
    public static func failureMessage(_ reasons: [String], hasSaved: Bool) -> String {
        var seen: Set<String> = []
        let sentences = reasons.map { reason -> String in
            let plain = withoutProviderNames(reason.replacingOccurrences(of: ". The saved analysis is unchanged", with: ""))
            return plain.hasSuffix(".") ? plain : plain + "."
        }.filter { seen.insert($0).inserted }
        let saved = hasSaved ? " The analysis shown is the saved one, unchanged." : ""
        return (["The AI analysis could not be written. Please try again in a little while." + saved] + sentences)
            .joined(separator: " ")
    }
}
