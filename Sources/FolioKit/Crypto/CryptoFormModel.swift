import Foundation
import Observation

/// Adds a group of coins, or a coin with the groups it belongs to (the web's "Add group" and "Add coin").
@MainActor @Observable
public final class CryptoFormModel: Identifiable {
    public enum Kind: Sendable { case group, coin }

    public let kind: Kind
    public let groups: [CryptoGroup]
    public var name = ""
    public var about = ""
    public var symbol = ""
    public private(set) var chosen: Set<Int>
    public private(set) var error: String?
    public private(set) var isSaving = false
    private let service: any CryptoCatalogServicing

    /// `group` is ticked at first: the one that is open.
    public init(kind: Kind, groups: [CryptoGroup] = [], group: Int? = nil, service: any CryptoCatalogServicing) {
        self.kind = kind
        self.groups = groups
        self.service = service
        chosen = group.map { [$0] } ?? []
    }

    public func toggle(_ group: CryptoGroup) {
        if chosen.remove(group.id) == nil { chosen.insert(group.id) }
    }

    /// True when it was added.
    public func save() async -> Bool {
        guard !isSaving else { return false }
        error = problem
        guard error == nil else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            switch kind {
            case .group: try await service.addGroup(name: trimmed(name), description: about.isEmpty ? nil : String(trimmed(about).prefix(500)))
            case .coin:
                let title = trimmed(name)
                try await service.addCoin(symbol: trimmed(symbol).uppercased(), name: title.isEmpty ? nil : title, groupIDs: chosen.sorted())
            }
            return true
        } catch {
            self.error = "Not added. " + ((error as? APIError)?.userMessage ?? error.localizedDescription)
            return false
        }
    }

    private var problem: String? {
        switch kind {
        case .group: trimmed(name).isEmpty ? "Enter a group name." : name.count > 100 ? "The name is too long." : nil
        case .coin:
            if trimmed(symbol).isEmpty { "Enter the coin's ticker." } else if chosen.isEmpty { "Tick at least one group." } else { nil }
        }
    }

    private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}
