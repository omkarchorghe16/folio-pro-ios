import Foundation
import Testing
@testable import FolioKit

struct NarrationTests {
    /// The words on the screen for each word of the piece, in order, as "place:word"; words that are only heard are left out.
    private func shown(_ piece: NarrationPiece, line: ReportLine) -> [String] {
        var found: [String] = []
        let spoken = piece.text as NSString
        spoken.enumerateSubstrings(in: NSRange(location: 0, length: spoken.length), options: .byWords) { _, range, _, _ in
            guard let word = piece.word(at: range) else { return }
            let text: String = switch word.place {
            case .heading: "Section"
            case .title: line.title ?? ""
            case let .fact(index): line.facts[index].display
            case .text: line.text
            }
            found.append("\(word.place):" + (text as NSString).substring(with: word.word))
        }
        return found
    }

    @Test func everyWordIsFoundWhereItIsShown() {
        let line = ReportLine(id: 4, title: "Rate cuts.", text: "Café sales rise. Costs fall 😀 fast.\n\nNew part", symbol: nil,
                              facts: [ReportFact(label: "Effect", value: "Tailwind"), ReportFact(label: nil, value: "5%")])
        let piece = line.narration(namingColumns: true)
        #expect(piece.text == "Rate cuts. Effect Tailwind, 5%. Café sales rise. Costs fall 😀 fast.\n\nNew part.")
        #expect(shown(piece, line: line) == ["title:Rate", "title:cuts", "fact(0):Effect", "fact(0):Tailwind", "fact(1):5", "text:Café", "text:sales",
                                             "text:rise", "text:Costs", "text:fall", "text:fast", "text:New", "text:part"])
    }

    @Test func theSentenceAroundAWordStaysInItsParagraph() throws {
        let line = ReportLine(id: 1, title: "T", text: "First one. Second one here.\n\nThird", symbol: nil)
        let piece = line.narration(namingColumns: true)
        let at = (piece.text as NSString).range(of: "Second")
        let word = try #require(piece.word(at: at))
        let sentence = try #require(word.sentence)
        #expect((line.text as NSString).substring(with: sentence).trimmingCharacters(in: .whitespacesAndNewlines) == "Second one here.")
    }

    @Test func theCellsOfATableAreFoundInTheTextAndTheChips() throws {
        let content = try JSONDecoder().decode(JSONValue.self, from: Data("""
        {"sections":[{"title":"Products","columns":["Product","Revenue","Trend","Share"],
          "rows":[{"cells":["Suite","$12 billion","Strong",null]},{"cells":["Phone","$7 billion","Weak","9%"]}]}]}
        """.utf8))
        let section = try #require(AnalysisReport.openSections(content, after: []).first)
        let pieces = AnalysisReport.narration(subject: "Alpha", sections: [section])
        #expect(pieces.map(\.text).dropFirst() == ["Products.", "Suite. Revenue $12 billion, Trend Strong, Share not given.", "Phone. $7 billion, Weak, 9%."])
        #expect(pieces[1].word(at: NSRange(location: 0, length: 8))?.place == .heading)
        #expect(shown(pieces[2], line: section.lines[0]) == ["title:Suite", "text:Revenue", "text:12", "text:billion", "fact(0):Trend", "fact(0):Strong", "text:Share"])
        #expect(shown(pieces[3], line: section.lines[1]) == ["title:Phone", "text:7", "text:billion", "fact(0):Weak", "text:9"])
    }
}
