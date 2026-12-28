import Foundation
import Testing
@testable import FolioKit

@MainActor
struct NotesTests {
    private func service(_ transport: StubTransport) -> NotesService {
        NotesService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
    }
    private let list = #"[{"id":2,"kind":"TODO","title":"Plan","body":"[x] One\nTwo\n","done":false,"updatedAt":"2026-12-26T10:00:00"}]"#

    @Test func aToDoLineIsTickedInTheTextTheWebReads() {
        let lines = TodoLine.lines(of: "[x] One\n\nTwo")
        #expect(lines.map(\.text) == ["One", "Two"] && lines.map(\.isDone) == [true, false] && lines.map(\.id) == [0, 2])
        #expect(TodoLine.toggled(2, in: "[x] One\n\nTwo") == "[x] One\n\n[x] Two")
        #expect(TodoLine.toggled(0, in: "[X] One\n\nTwo") == "One\n\nTwo")
        #expect(TodoLine.toggled(9, in: "One") == "One")
    }

    @Test func tickingSavesTheWholeNote() async throws {
        let saved = #"{"id":2,"kind":"TODO","title":"Plan","body":"[x] One\n[x] Two\n","done":false}"#
        let transport = StubTransport([.init(body: Data(list.utf8)), .init(body: Data(saved.utf8))])
        let model = NotesViewModel(service: service(transport))
        await model.load()
        let note = try #require(model.shown(.todo).first)
        #expect(note.updatedAt != nil && model.shown(.note).isEmpty)
        await model.toggle(line: 1, of: note)
        #expect(transport.requests.last?.httpMethod == "PUT" && transport.requests.last?.url?.path == "/api/v1/notes/2")
        let body = String(decoding: transport.requests.last?.httpBody ?? Data(), as: UTF8.self)
        #expect(body == #"{"body":"[x] One\n[x] Two\n","done":false,"kind":"TODO","title":"Plan"}"#)
        #expect(TodoLine.lines(of: model.shown(.todo)[0].body).map(\.isDone) == [true, true])
    }

    @Test func aChangeThatIsNotSavedDoesNotLookSaved() async throws {
        let transport = StubTransport([.init(body: Data(list.utf8)), .init(error: URLError(.cannotConnectToHost))])
        let model = NotesViewModel(service: service(transport))
        await model.load()
        let note = try #require(model.shown(.todo).first)
        await model.setDone(note, true)
        #expect(model.shown(.todo) == [note] && model.error?.hasPrefix("Not saved.") == true)
        await model.delete(note)
        #expect(model.shown(.todo) == [note] && model.error?.hasPrefix("Not deleted.") == true)
        await model.load()
        #expect(model.notes != nil && model.error?.contains("could not be loaded") == true)
    }

    @Test func theFormNeedsAChangeWithTextAndKeepsItWhenSavingFails() async {
        let form = NoteFormModel(kind: .note, service: service(StubTransport(json: "{}", status: 500)))
        #expect(!form.canSave)
        #expect(await form.save() == false)
        form.draft.body = String(repeating: "a", count: NoteDraft.bodyLimit + 1)
        #expect(form.isTooLong && !form.canSave)
        form.draft.body = "Text"
        #expect(await form.save() == false)
        #expect(form.draft.body == "Text" && form.error != nil)
    }

    @Test func demoNotesCanBeAddedChangedAndDeleted() async throws {
        let model = NotesViewModel(service: DemoNotesService())
        let form = NoteFormModel(kind: .note, service: model.service)
        form.draft.title = "New"
        #expect(await form.save())
        await model.load()
        let new = try #require(model.shown(.note).first { $0.title == "New" })
        await model.setDone(new, true)
        #expect(model.shown(.note).last?.title == "New", "completed ones follow")
        await model.delete(new)
        #expect(model.shown(.note).count == 1 && UserNote.Kind.todo.title == "To-do")
    }
}
