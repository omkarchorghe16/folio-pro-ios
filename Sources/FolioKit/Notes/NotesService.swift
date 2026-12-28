import Foundation

/// A note or a to-do list of the signed-in person (folio-portfolio-api, `/api/v1/notes`), the same as on the web.
public struct UserNote: Decodable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case note = "NOTE"
        case todo = "TODO"

        public var id: String { rawValue }
        public var title: String { self == .note ? "Notes" : "To-do" }
    }

    public let id: Int
    public let kind: Kind
    public let title: String
    public let body: String
    public let done: Bool
    public let updatedAt: Date?

    public init(id: Int, kind: Kind, title: String, body: String = "", done: Bool = false, updatedAt: Date? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.body = body
        self.done = done
        self.updatedAt = updatedAt
    }

    private enum Keys: String, CodingKey { case id, kind, title, body, done, updatedAt }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(Int.self, forKey: .id)
        kind = try c.decode(Kind.self, forKey: .kind)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
    }
}

public struct NoteDraft: Encodable, Equatable, Sendable {
    public static let titleLimit = 200
    public static let bodyLimit = 20_000

    public let kind: UserNote.Kind
    public var title: String
    public var body: String
    public var done: Bool

    public init(kind: UserNote.Kind, title: String = "", body: String = "", done: Bool = false) {
        self.kind = kind
        self.title = title
        self.body = body
        self.done = done
    }

    public init(_ note: UserNote) {
        self.init(kind: note.kind, title: note.title, body: note.body, done: note.done)
    }
}

/// One line of a to-do list. It is stored as text, a finished one starting with "[x] ", so the web and the phone read the same.
public struct TodoLine: Equatable, Identifiable, Sendable {
    public let id: Int
    public let text: String
    public let isDone: Bool

    static let mark = "[x] "

    /// The lines with text; `id` is the place in the body.
    public static func lines(of body: String) -> [TodoLine] {
        body.components(separatedBy: "\n").enumerated().compactMap { index, line in
            let isDone = line.lowercased().hasPrefix(mark)
            let text = (isDone ? String(line.dropFirst(mark.count)) : line).trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : TodoLine(id: index, text: text, isDone: isDone)
        }
    }

    /// The body with one line ticked or unticked; the others stay as they are.
    public static func toggled(_ id: Int, in body: String) -> String {
        var lines = body.components(separatedBy: "\n")
        guard lines.indices.contains(id) else { return body }
        lines[id] = lines[id].lowercased().hasPrefix(mark) ? String(lines[id].dropFirst(mark.count)) : mark + lines[id]
        return lines.joined(separator: "\n")
    }
}

public protocol NotesServicing: Sendable {
    /// Newest first.
    func notes() async throws -> [UserNote]
    func create(_ draft: NoteDraft) async throws -> UserNote
    func update(id: Int, _ draft: NoteDraft) async throws -> UserNote
    func delete(id: Int) async throws
}

public struct NotesService: NotesServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func notes() async throws -> [UserNote] {
        try await client.get([UserNote].self, path: "/api/v1/notes")
    }

    public func create(_ draft: NoteDraft) async throws -> UserNote {
        try await client.post(UserNote.self, path: "/api/v1/notes", body: draft)
    }

    public func update(id: Int, _ draft: NoteDraft) async throws -> UserNote {
        try await client.put(UserNote.self, path: "/api/v1/notes/\(id)", body: draft)
    }

    public func delete(id: Int) async throws {
        try await client.delete(path: "/api/v1/notes/\(id)")
    }
}

public final class DemoNotesService: NotesServicing, @unchecked Sendable {
    private let lock = NSLock()
    private var stored = [
        UserNote(id: 2, kind: .todo, title: "Before the results", body: "[x] Read the last report\nCheck the order book"),
        UserNote(id: 1, kind: .note, title: "Demo note", body: "A made-up note."),
    ]

    public init() {}

    public func notes() async throws -> [UserNote] { lock.withLock { stored } }

    public func create(_ draft: NoteDraft) async throws -> UserNote {
        lock.withLock {
            let note = UserNote(id: (stored.map(\.id).max() ?? 0) + 1, kind: draft.kind, title: draft.title, body: draft.body, done: draft.done)
            stored.insert(note, at: 0)
            return note
        }
    }

    public func update(id: Int, _ draft: NoteDraft) async throws -> UserNote {
        let note = UserNote(id: id, kind: draft.kind, title: draft.title, body: draft.body, done: draft.done)
        lock.withLock { stored = stored.map { $0.id == id ? note : $0 } }
        return note
    }

    public func delete(id: Int) async throws { lock.withLock { stored.removeAll { $0.id == id } } }
}
