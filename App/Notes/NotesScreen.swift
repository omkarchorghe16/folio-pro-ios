import FolioKit
import SwiftUI

/// The person's notes and to-do lists, the same as on the web.
struct NotesScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeNotesService() {
            NotesContent(service: service).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct NotesContent: View {
    @State private var model: NotesViewModel
    @State private var kind = UserNote.Kind.note
    @State private var form: NoteFormModel?
    @State private var deleting: UserNote?

    init(service: any NotesServicing) {
        _model = State(initialValue: NotesViewModel(service: service))
    }

    var body: some View {
        List {
            Section {
                Picker("Kind", selection: $kind) {
                    ForEach(UserNote.Kind.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                    if model.notes == nil { Button("Retry") { Task { await model.load() } } }
                }
            }
            .compactRow()
            if model.notes == nil, model.error == nil {
                ProgressView("Loading your notes…").compactRow()
            }
            if model.notes != nil, model.shown(kind).isEmpty {
                Text(kind == .note ? "No notes yet." : "No to-do lists yet.").foregroundStyle(Theme.muted).compactRow()
            }
            ForEach(model.shown(kind)) { note in
                Section { card(note) }.compactRow()
            }
        }
        .themedScroll()
        .navigationTitle("Notes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(kind == .note ? "Add note" : "Add to-do list", systemImage: "plus") {
                    form = NoteFormModel(kind: kind, service: model.service)
                }
            }
        }
        .task { await model.load() }
        .refreshable { await model.load() }
        .popup(item: $form) { form in
            NoteEditorPopup(model: form) { await model.load() }
        }
        .confirmPopup("Delete \(name(deleting))?", message: "This cannot be undone.", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), confirmTitle: "Delete", role: .destructive) {
            if let note = deleting { Task { await model.delete(note) } }
        }
    }

    private func name(_ note: UserNote?) -> String {
        guard let note, !note.title.isEmpty else { return note?.kind == .todo ? "this to-do list" : "this note" }
        return "“\(note.title)”"
    }

    @ViewBuilder private func card(_ note: UserNote) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !note.title.isEmpty { Text(note.title).font(.headline).strikethrough(note.done) }
            if note.kind == .note, !note.body.isEmpty { Text(note.body).textSelection(.enabled) }
            if note.done { Label("Completed", systemImage: "checkmark.circle").font(.caption).foregroundStyle(Theme.positive) }
            if let updated = note.updatedAt {
                Text("Changed \(updated.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(Theme.muted)
            }
        }
        if note.kind == .todo {
            ForEach(TodoLine.lines(of: note.body)) { line in
                Button {
                    Task { await model.toggle(line: line.id, of: note) }
                } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: line.isDone ? "checkmark.square.fill" : "square")
                            .foregroundStyle(line.isDone ? Theme.positive : Theme.muted)
                        Text(line.text).strikethrough(line.isDone).foregroundStyle(line.isDone ? Theme.muted : Theme.text)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(line.text)
                .accessibilityValue(line.isDone ? "Done" : "Not done")
            }
        }
        HStack {
            Button("Edit") { form = NoteFormModel(kind: note.kind, note: note, service: model.service) }
            Button(note.done ? "Reopen" : "Complete") {
                Task { await model.setDone(note, !note.done) }
            }
            Spacer()
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = note }.labelStyle(.iconOnly)
        }
        .font(.subheadline)
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
}

private struct NoteEditorPopup: View {
    @State private var model: NoteFormModel
    @State private var confirmsClose = false
    @Environment(\.dismiss) private var systemDismiss
    private let onSaved: () async -> Void

    init(model: NoteFormModel, onSaved: @escaping () async -> Void) {
        _model = State(initialValue: model)
        self.onSaved = onSaved
    }

    private var title: String {
        let name = model.draft.kind == .note ? "note" : "to-do list"
        return model.note == nil ? "Add \(name)" : "Edit \(name)"
    }

    /// Cancel, or a tap beside the popup.
    private func close() {
        if model.isEdited { confirmsClose = true } else { dismissPopup(systemDismiss) }
    }

    var body: some View {
        PopupFrame(title) {
            Form {
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                }
                Section {
                    TextField("Title", text: $model.draft.title)
                    TextField(model.draft.kind == .note ? "Text" : "One thing to do per line", text: $model.draft.body, axis: .vertical)
                        .lineLimit(6...16)
                } footer: {
                    if model.isTooLong { Text("Too long to save. Shorten it.").foregroundStyle(Theme.negative) }
                }
                .listRowBackground(Theme.panelRaised)
            }
            .popupScroll()
        } footer: {
            Button("Cancel") { close() }
                .buttonStyle(.popupSecondary)
            Button("Save") {
                Task {
                    guard await model.save() else { return }
                    dismissPopup(systemDismiss)
                    await onSaved()
                }
            }
            .buttonStyle(.popupPrimary)
            .disabled(!model.canSave)
        }
        .onTapOutsidePopup { close() }
        .confirmPopup("Discard your changes?", isPresented: $confirmsClose, confirmTitle: "Discard changes", role: .destructive) {
            dismissPopup(systemDismiss)
        }
    }
}

#Preview {
    NavigationStack { NotesScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}
