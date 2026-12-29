import CoreTransferable
import FolioKit
import SwiftUI
import UIKit

/// The two ways to share an analysis: plain text for a message, a PDF with the charts to keep or print.
struct AnalysisShareMenu: View {
    let text: String
    let pdf: AnalysisPDF

    var body: some View {
        Menu {
            ShareLink(item: pdf, preview: SharePreview(pdf.title)) { Label("PDF with charts", systemImage: "doc.richtext") }
            ShareLink(item: text, subject: Text(pdf.title)) { Label("Text", systemImage: "text.alignleft") }
        } label: {
            Label("Share this analysis", systemImage: "square.and.arrow.up")
        }
    }
}

/// An analysis as an A4 document. It is made on the phone, and only when the person picks where to send it.
struct AnalysisPDF: Transferable {
    let title: String
    let caption: String
    let sections: [ReportSection]

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { SentTransferredFile(try await $0.write()) }
            .suggestedFileName { $0.fileName }
    }

    /// The title without the characters a file name cannot have.
    private var fileName: String {
        let name = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return (name.isEmpty ? "Analysis" : name) + " analysis.pdf"
    }

    @MainActor func write() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "analysis-pdf")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: fileName)
        try data().write(to: url, options: .atomic)
        return url
    }

    // MARK: Pages

    private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin: CGFloat = 44
    private static let width = page.width - 2 * margin

    @MainActor private func data() -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: Self.page)
        return renderer.pdfData { context in
            var top = Self.margin
            var number = 0
            @MainActor func startPage() {
                context.beginPage()
                number += 1
                top = Self.margin
                draw(PDFText("\(title) · page \(number)", .caption2, Theme.paperMuted), in: context.cgContext, at: Self.page.height - 30)
            }
            startPage()
            for block in blocks {
                let height = block.reduce(0) { $0 + size(of: $1).height }
                if top + height > Self.page.height - Self.margin, top > Self.margin { startPage() }
                for part in block {
                    // A single text longer than a page goes on over the next ones.
                    top = drawLong(part, in: context.cgContext, at: top) { startPage(); return top }
                }
            }
        }
    }

    /// What stays together on a page: a heading goes with the first part under it.
    @MainActor private var blocks: [[AnyView]] {
        var result: [[AnyView]] = [[
            AnyView(PDFText(title, .title2.bold())),
            AnyView(PDFText(caption + " Not investment advice.", .caption, Theme.paperMuted).padding(.bottom, 4)),
        ]]
        for section in sections {
            var parts: [AnyView] = []
            if let chart = section.chart { parts.append(AnyView(ReportChartView(chart: chart, ink: .paper).padding(.vertical, 6))) }
            for line in section.rows { parts += Self.views(line) }
            guard let first = parts.first else { continue }
            result.append([AnyView(PDFText(section.title, .headline).padding(.top, 12)), first])
            result += parts.dropFirst().map { [$0] }
        }
        return result
    }

    @MainActor private static func views(_ line: ReportLine) -> [AnyView] {
        var views: [AnyView] = []
        let facts = line.facts.map(\.display).joined(separator: " · ")
        if let title = line.title { views.append(AnyView(PDFText(title, .subheadline.weight(.semibold)).padding(.top, 5))) }
        if !facts.isEmpty { views.append(AnyView(PDFText(facts, .caption, Theme.paperMuted).padding(.top, 1))) }
        for paragraph in line.text.components(separatedBy: "\n\n") where !paragraph.isEmpty {
            views.append(AnyView(PDFText(paragraph, .footnote).padding(.top, 3)))
        }
        return views
    }

    @MainActor private func renderer(_ view: some View) -> ImageRenderer<some View> {
        // The same page for everyone, whatever text size the phone has.
        let renderer = ImageRenderer(content: view.frame(width: Self.width, alignment: .leading)
            .environment(\.dynamicTypeSize, .large).environment(\.colorScheme, .light))
        renderer.proposedSize = ProposedViewSize(width: Self.width, height: nil)
        return renderer
    }

    @MainActor private func size(of view: some View) -> CGSize {
        var size = CGSize.zero
        renderer(view).render { measured, _ in size = measured }
        return size
    }

    @MainActor private func draw(_ view: some View, in context: CGContext, at top: CGFloat) {
        renderer(view).render { size, draw in
            context.saveGState()
            // SwiftUI draws from the bottom up here, the page goes from the top down.
            context.translateBy(x: Self.margin, y: top + size.height)
            context.scaleBy(x: 1, y: -1)
            draw(context)
            context.restoreGState()
        }
    }

    /// Draws a part and gives the place under it. One taller than a page is drawn again on each page, moved up and cut at the margins.
    @MainActor private func drawLong(_ view: some View, in context: CGContext, at start: CGFloat, nextPage: () -> CGFloat) -> CGFloat {
        let height = size(of: view).height
        let room = Self.page.height - 2 * Self.margin
        guard height > room else {
            draw(view, in: context, at: start)
            return start + height
        }
        var drawn: CGFloat = 0
        var top = start
        while drawn < height {
            let visible = min(Self.page.height - Self.margin - top, height - drawn)
            context.saveGState()
            context.clip(to: CGRect(x: 0, y: top, width: Self.page.width, height: visible))
            draw(view, in: context, at: top - drawn)
            context.restoreGState()
            drawn += visible
            top += visible
            if drawn < height { top = nextPage() }
        }
        return top
    }
}

/// A paragraph of the document.
private struct PDFText: View {
    let text: String
    let font: Font
    let color: Color

    init(_ text: String, _ font: Font, _ color: Color = Theme.paperText) {
        self.text = text
        self.font = font
        self.color = color
    }

    var body: some View {
        Text(text).font(font).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
