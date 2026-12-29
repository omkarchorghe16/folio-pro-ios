import FolioKit
import SwiftUI

struct PromptEditorSheet: View {
    @State private var model: PromptEditorViewModel
    @State private var confirmsSave = false
    @State private var copied = false
    @State private var confirmsDelete = false
    @State private var confirmsClose = false
    @Environment(\.dismiss) private var systemDismiss

    init(summary: PromptSummary, service: any AdminServicing) {
        _model = State(initialValue: PromptEditorViewModel(summary: summary, service: service))
    }

    /// Cancel, or a tap beside the popup.
    private func close() {
        if model.isEdited { confirmsClose = true } else { dismissPopup(systemDismiss) }
    }

    var body: some View {
        PopupFrame(model.summary.title) {
            VStack(alignment: .leading, spacing: 8) {
                if let detail = model.detail {
                    HStack(alignment: .firstTextBaseline) {
                        Text(status(detail)).font(.caption).foregroundStyle(Theme.muted)
                        Spacer()
                        Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                            UIPasteboard.general.string = model.text
                            copied = true
                        }
                        .buttonStyle(.compact)
                        .controlSize(.large)
                        .accessibilityLabel(copied ? "Copied the whole prompt" : "Copy the whole prompt")
                    }
                    PlainTextEditor(text: $model.text).background(Theme.panel)
                    Text("\(model.text.count) characters. Placeholders: \((detail.placeholders ?? []).joined(separator: " "))")
                        .font(.caption).foregroundStyle(Theme.muted)
                    if model.isTooLongForGroq {
                        Text("Too long for Groq: it gets only the fixed rules. Gemini gets the whole prompt.")
                            .font(.caption).foregroundStyle(Theme.muted)
                    }
                    if detail.saved {
                        Button("Delete saved prompt", role: .destructive) { confirmsDelete = true }.disabled(model.isBusy)
                    }
                } else if model.errorText == nil {
                    ProgressView("Loading the prompt…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Button("Retry") { Task { await model.load() } }.prominentButton()
                }
                if let error = model.errorText { Text(error).font(.caption).foregroundStyle(Theme.negative) }
                if let note = model.note { Text(note).font(.caption) }
            }
        } footer: {
            Button("Close") { close() }
                .buttonStyle(.popupSecondary)
            Button("Save") { confirmsSave = true }.buttonStyle(.popupPrimary).disabled(!model.canSave)
        }
        .onTapOutsidePopup { if !model.isBusy { close() } }
        .confirmPopup("Save this prompt?", message: "New analyses on the backend use it.", isPresented: $confirmsSave,
                      confirmTitle: "Save prompt") { Task { await model.save() } }
        .confirmPopup("Delete the saved prompt?", message: "This cannot be undone.", isPresented: $confirmsDelete,
                      confirmTitle: "Delete saved prompt", role: .destructive) { Task { await model.deleteSaved() } }
        .confirmPopup("Discard your changes?", isPresented: $confirmsClose, confirmTitle: "Discard changes", role: .destructive) {
            dismissPopup(systemDismiss)
        }
        .onChange(of: model.text) { copied = false }
        .task { if model.detail == nil { await model.load() } }
    }

    private func status(_ detail: PromptDetail) -> String {
        let source = detail.saved ? "Saved in the database." : "This is the text of the prompt file."
        return switch detail.fileStatus {
        case "IN_SYNC": "\(source) The file \(detail.fileName ?? "") holds the same text."
        case "DIFFERENT": "\(source) The file \(detail.fileName ?? "") differs; analyses use the text below."
        default: source
        }
    }
}
