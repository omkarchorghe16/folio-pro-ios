import Foundation
import Testing
@testable import FolioKit

struct AIAnswersTests {
    @Test func takesTheOneBeingWrittenElseTheNewest() {
        let old = Date(timeIntervalSince1970: 1), new = Date(timeIntervalSince1970: 2)
        #expect(AIAnswers.latest([old, new]) { $0 } == new)
        let dates: [Date?] = [new, nil]
        #expect(AIAnswers.latest(dates) { $0 } == .some(nil))
        #expect(AIAnswers.latest([Date]()) { $0 } == nil)
    }

    @Test func saysEachReasonOnceWithoutServiceNames() {
        let message = AIAnswers.failureMessage(["Gemini limit reached. The saved analysis is unchanged", "Groq limit reached"], hasSaved: true)
        #expect(message == "The AI analysis could not be written. Please try again in a little while. "
            + "The analysis shown is the saved one, unchanged. The AI service limit reached.")
    }

    @Test func namesWhoWroteIt() {
        #expect(AIAnswers.providerName("GROQ") == "Groq" && AIAnswers.providerName("OTHER") == "OTHER")
    }
}
