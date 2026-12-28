import Foundation
import Observation

/// The notes and to-do lists of the signed-in person.
@MainActor @Observable
public final class NotesViewModel {
    public private(set) var notes: [UserNote]?
    public private(set) var error: String?
    public let service: any NotesServicing
    private var saving: Set<Int> = []

    public init(service: any NotesServicing) {
        self.service = service
    }

    /// Open ones first, then the completed ones; each newest first, as the service sends them.
    public func shown(_ kind: UserNote.Kind) -> [UserNote] {
        let own = (notes ?? []).filter { $0.kind == kind }
        return own.filter { !$0.done } + own.filter(\.done)
    }

    public func load() async {
        error = nil
        do {
            notes = try await service.notes()
        } catch is CancellationError {
            return
        } catch {
            self.error = "Your notes could not be loaded. " + Self.message(error)
        }
    }

    public func setDone(_ note: UserNote, _ done: Bool) async {
        var draft = NoteDraft(note)
        draft.done = done
        await save(note, draft)
    }

    /// Ticks or unticks one line of a to-do list.
    public func toggle(line: Int, of note: UserNote) async {
        var draft = NoteDraft(note)
        draft.body = TodoLine.toggled(line, in: note.body)
        await save(note, draft)
    }

    public func delete(_ note: UserNote) async {
        error = nil
        do {
            try await service.delete(id: note.id)
            notes?.removeAll { $0.id == note.id }
        } catch {
            self.error = "Not deleted. " + Self.message(error)
        }
    }

    /// The list shows a change only once it is saved, so nothing looks saved that is not.
    private func save(_ note: UserNote, _ draft: NoteDraft) async {
        guard saving.insert(note.id).inserted else { return }
        defer { saving.remove(note.id) }
        error = nil
        do {
            let saved = try await service.update(id: note.id, draft)
            notes = notes?.map { $0.id == saved.id ? saved : $0 }
        } catch {
            self.error = "Not saved. " + Self.message(error)
        }
    }

    static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

/// One note being written or changed.
@MainActor @Observable
public final class NoteFormModel: Identifiable {
    public var draft: NoteDraft
    public let note: UserNote?
    public private(set) var isSaving = false
    public private(set) var error: String?
    private let first: NoteDraft
    private let service: any NotesServicing

    public init(kind: UserNote.Kind, note: UserNote? = nil, service: any NotesServicing) {
        let draft = note.map(NoteDraft.init) ?? NoteDraft(kind: kind)
        self.draft = draft
        first = draft
        self.note = note
        self.service = service
    }

    public var isEdited: Bool { draft != first }
    public var isTooLong: Bool { draft.title.count > NoteDraft.titleLimit || draft.body.count > NoteDraft.bodyLimit }
    public var canSave: Bool {
        !isSaving && isEdited && !isTooLong && !(draft.title + draft.body).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// True when saved; a failure keeps what was typed.
    public func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            _ = if let note { try await service.update(id: note.id, draft) } else { try await service.create(draft) }
            return true
        } catch {
            self.error = "Not saved. " + NotesViewModel.message(error)
            return false
        }
    }
}
