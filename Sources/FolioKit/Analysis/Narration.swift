import Foundation

/// A part of a report line, as the voice reads it and the screen shows it.
public enum ReadingPlace: Hashable, Sendable {
    /// The name of the section the line is in.
    case heading
    case title
    /// The chip at this place in the line's facts.
    case fact(Int)
    case text
}

/// The word the voice says now: where it is shown, and its place in that text (counted in UTF-16 units).
public struct ReadingWord: Equatable, Sendable {
    public let place: ReadingPlace
    public let word: NSRange
    /// The sentence around it, in running text.
    public let sentence: NSRange?
}

/// One piece of what is read aloud, which remembers where each of its words is shown.
public struct NarrationPiece: Equatable, Sendable {
    struct Span: Equatable, Sendable {
        let place: ReadingPlace
        /// Its place in the spoken text.
        let spoken: NSRange
        /// Where it starts in the text on the screen.
        let shown: Int
        let isProse: Bool
    }

    /// The line on the screen; nil for the words before the first section.
    public let lineID: Int?
    public private(set) var text = ""
    private(set) var spans: [Span] = []

    init(lineID: Int?, text: String = "") {
        self.lineID = lineID
        self.text = text
    }

    /// Adds words that are on the screen at `shown` of `place`.
    mutating func add(_ words: String, at place: ReadingPlace, from shown: Int = 0, isProse: Bool = false) {
        spans.append(Span(place: place, spoken: NSRange(location: text.utf16.count, length: words.utf16.count), shown: shown, isProse: isProse))
        text += words
    }

    /// Adds words that are only heard, such as a pause.
    mutating func add(_ words: String) { text += words }

    /// Where the word at this place of the spoken text is shown; nil for a word that is only heard.
    public func word(at range: NSRange) -> ReadingWord? {
        guard let span = spans.first(where: { NSLocationInRange(range.location, $0.spoken) }) else { return nil }
        let inside = NSIntersectionRange(range, span.spoken)
        guard inside.length > 0 else { return nil }
        func onScreen(_ part: NSRange) -> NSRange {
            NSRange(location: part.location - span.spoken.location + span.shown, length: part.length)
        }
        return ReadingWord(place: span.place, word: onScreen(inside), sentence: span.isProse ? sentence(around: inside, in: span.spoken).map(onScreen) : nil)
    }

    private func sentence(around word: NSRange, in part: NSRange) -> NSRange? {
        var found: NSRange?
        (text as NSString).enumerateSubstrings(in: part, options: [.bySentences, .substringNotRequired]) { _, sentence, _, stop in
            guard NSLocationInRange(word.location, sentence) else { return }
            found = sentence
            stop.pointee = true
        }
        return found
    }
}

extension ReportLine {
    /// The line as it is read aloud. Without the column names for a later row of a table: the listener has just heard them.
    func narration(namingColumns: Bool) -> NarrationPiece {
        var piece = NarrationPiece(lineID: id)
        func pause() { if !piece.text.isEmpty { piece.add(". ") } }
        if let title { piece.add(title.withoutFullStop, at: .title) }
        let details = cells.isEmpty ? facts : cells
        if !details.isEmpty { pause() }
        for (index, fact) in details.enumerated() {
            if index > 0 { piece.add(", ") }
            let label = namingColumns ? fact.label : nil
            guard let (place, start) = shownPlace(ofDetail: index) else {
                piece.add([label, fact.spokenValue].compactMap { $0 }.joined(separator: " "))
                continue
            }
            if let label {
                piece.add(label, at: place, from: start)
                piece.add(" ")
            }
            let value = start + (fact.label.map { $0.utf16.count + 2 } ?? 0)
            // "not given" is heard for a dash.
            if fact.spokenValue == fact.value { piece.add(fact.value, at: place, from: value) } else { piece.add(fact.spokenValue) }
        }
        if !text.isEmpty, cells.isEmpty {
            pause()
            piece.add(text.withoutFullStop, at: .text, isProse: true)
        }
        piece.add(".")
        return piece
    }

    /// Where a detail is shown: a fact is a chip; a cell is a chip when it is a rating word, otherwise a part of the text.
    private func shownPlace(ofDetail index: Int) -> (ReadingPlace, Int)? {
        guard !cells.isEmpty else { return (.fact(index), 0) }
        let before = cells[..<index]
        if cells[index].tone != nil {
            let chip = before.filter { $0.tone != nil }.count
            return facts.indices.contains(chip) ? (.fact(chip), 0) : nil
        }
        let start = before.filter { $0.tone == nil }.reduce(0) { $0 + $1.display.utf16.count + Self.cellSeparator.utf16.count }
        return start + cells[index].display.utf16.count <= text.utf16.count ? (.text, start) : nil
    }

    /// Between the cells of a table row on the screen.
    static let cellSeparator = " · "
}

private extension String {
    /// The pause after it is added anyway.
    var withoutFullStop: String { hasSuffix(".") ? String(dropLast()) : self }
}

extension AnalysisReport {
    /// The text to read aloud in order, in pieces that pause and resume cleanly. Column names are read with a table's first row only.
    public static func narration(subject: String, sections: [ReportSection]) -> [NarrationPiece] {
        var pieces = [NarrationPiece(lineID: nil, text: "\(subject) analysis. These are AI-generated estimates and can be wrong.")]
        for section in sections {
            var heading = NarrationPiece(lineID: section.lines.first?.id)
            heading.add(section.title, at: .heading)
            heading.add(".")
            pieces.append(heading)
            for (index, line) in section.lines.enumerated() {
                let isLaterRow = index > 0 && line.hasColumns(of: section.lines[index - 1])
                pieces.append(line.narration(namingColumns: !isLaterRow))
            }
        }
        return pieces
    }
}
