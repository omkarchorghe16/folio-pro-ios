import Foundation

/// Any JSON. AI analyses are read this way, so that a part a provider left out or changed does not lose the rest.
public indirect enum JSONValue: Equatable, Sendable, Decodable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    subscript(key: String) -> JSONValue {
        if case let .object(fields) = self { fields[key] ?? .null } else { .null }
    }

    var list: [JSONValue] { if case let .array(values) = self { values } else { [] } }
    var number: Double? { if case let .number(value) = self { value } else { nil } }

    /// A non-empty text or a number as text.
    var text: String? {
        switch self {
        case let .string(value): value.isEmpty ? nil : value
        case let .number(value): value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US")))
        default: nil
        }
    }

    /// `VERY_HIGH` as "Very high".
    var word: String? {
        text.map { $0.replacingOccurrences(of: "_", with: " ").lowercased() }.map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }
}
