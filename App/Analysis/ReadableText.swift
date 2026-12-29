import FolioKit
import SwiftUI

/// A text that marks the word being read aloud, and more lightly the sentence around it, as the web app does.
struct ReadableText: View {
    let text: String
    /// Where this text starts in the whole text of its line: a line is shown as several paragraphs.
    var start = 0
    /// Nil while this text is not being read.
    let reading: ReadingWord?

    var body: some View { Text(marked) }

    private var marked: AttributedString {
        var result = AttributedString(text)
        guard let reading else { return result }
        if let sentence = range(of: reading.sentence, in: result) { result[sentence].backgroundColor = Theme.accent.opacity(0.22) }
        if let word = range(of: reading.word, in: result) {
            result[word].backgroundColor = Theme.accent
            result[word].foregroundColor = Theme.background
        }
        return result
    }

    private func range(of part: NSRange?, in result: AttributedString) -> Range<AttributedString.Index>? {
        guard let part else { return nil }
        let inside = NSIntersectionRange(NSRange(location: part.location - start, length: part.length), NSRange(location: 0, length: text.utf16.count))
        guard inside.length > 0, let found = Range(inside, in: text),
              let first = AttributedString.Index(found.lowerBound, within: result), let end = AttributedString.Index(found.upperBound, within: result)
        else { return nil }
        return first..<end
    }
}

/// One line of an analysis: its title, short details and paragraphs, with the word being read marked. Only this line is drawn again
/// for each word.
struct AnalysisLineRow: View {
    let line: ReportLine
    let tone: AnalysisTone?
    let reader: SpeechReader

    private struct Paragraph: Identifiable {
        let id: Int
        let text: String
    }

    /// Each paragraph by the place where it starts in the text.
    private var paragraphs: [Paragraph] {
        var start = 0
        return line.text.components(separatedBy: "\n\n").map { part in
            defer { start += part.utf16.count + 2 }
            return Paragraph(id: start, text: part)
        }
    }

    var body: some View {
        let reading = reader.lineID == line.id ? reader.word : nil
        VStack(alignment: .leading, spacing: 5) {
            if let title = line.title {
                ReadableText(text: title, reading: reading?.place == .title ? reading : nil).font(.subheadline.weight(.semibold))
            }
            if !line.facts.isEmpty { FactChips(facts: line.facts, reading: reading) }
            if !line.text.isEmpty {
                ForEach(paragraphs) { paragraph in
                    ReadableText(text: paragraph.text, start: paragraph.id, reading: reading?.place == .text ? reading : nil)
                        .font(.subheadline).foregroundStyle(line.title == nil ? Theme.text : Theme.muted.opacity(0.95))
                }
            }
        }
        .padding(.vertical, 4)
        .padding(.leading, tone == nil ? 0 : 10)
        // The colour of the finding; its word (a rating, or the name of the section) says the same.
        .overlay(alignment: .leading) {
            if let tone { Capsule().fill(Theme.color(of: tone)).frame(width: 3).padding(.vertical, 4) }
        }
    }
}

/// The name of a section, in its own colour when it holds one side only (strengths, weaknesses).
struct AnalysisSectionHeader: View {
    let section: ReportSection
    let reader: SpeechReader

    var body: some View {
        let isRead = reader.lineID != nil && reader.lineID == section.lines.first?.id && reader.word?.place == .heading
        ReadableText(text: section.title, reading: isRead ? reader.word : nil)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(AnalysisTone.of(title: section.title).map(Theme.color(of:)) ?? Theme.text)
            .textCase(nil)
    }
}
