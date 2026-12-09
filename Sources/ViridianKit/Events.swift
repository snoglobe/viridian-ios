import Foundation

/// A value of the service's JSON whose shape is not known beforehand: what a tool was given, mostly.
public enum JSONValue: Codable, Hashable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() {
            self = .null
        } else if let bool = try? value.decode(Bool.self) {
            self = .bool(bool)
        } else if let number = try? value.decode(Double.self) {
            self = .number(number)
        } else if let string = try? value.decode(String.self) {
            self = .string(string)
        } else if let array = try? value.decode([JSONValue].self) {
            self = .array(array)
        } else {
            self = .object(try value.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .null: try value.encodeNil()
        case .bool(let bool): try value.encode(bool)
        case .number(let number): try value.encode(number)
        case .string(let string): try value.encode(string)
        case .array(let array): try value.encode(array)
        case .object(let object): try value.encode(object)
        }
    }

    public var string: String? {
        if case .string(let string) = self { return string }
        return nil
    }

    public subscript(key: String) -> JSONValue? {
        if case .object(let object) = self { return object[key] }
        return nil
    }

    /// As a line a person reads: a command as it is, a path as it is, anything else as JSON.
    public var shown: String {
        switch self {
        case .null: return ""
        case .bool(let bool): return bool ? "true" : "false"
        case .number(let number):
            return number.rounded() == number && abs(number) < 1e15 ? String(Int(number)) : String(number)
        case .string(let string): return string
        case .array, .object:
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        }
    }
}

/// One event of a conversation, as `GET /v1/conversations/{id}/events` gives it. Every field but
/// its place (`seq`), its time and its kind is there only for the kinds that have it.
public struct Event: Codable, Hashable, Sendable {
    public var seq: Int
    public var at: Double
    public var kind: String
    /// Which message a piece of text belongs to, or which tool call an update is about.
    public var id: String?
    public var text: String?
    /// The number of the thing said that this is about: of `said`, `turn` and `had`.
    public var n: Int?
    /// Of `said`: `prompt` or `stop`.
    public var what: String?
    /// Of `turn`: `began` or `ended`. Of `machine`: `awake`, `asleep` or `lost`.
    public var state: String?
    /// Of a turn that ended: `end_turn`, `cancelled`, `error`.
    public var stop: String?
    public var error: String?
    /// Of `machine` when it wakes: whether it has been here before.
    public var again: Bool?
    public var why: String?
    // Of `tool`. An update says only what is new: a reader lays it over what it had.
    public var name: String?
    public var title: String?
    public var status: String?
    public var input: JSONValue?
    public var output: String?
    public var exitCode: Int?
    public var server: String?
    public var tool: String?
    /// Of `context`: how much of the model's context is in use.
    public var used: Int?
    public var size: Int?
    public var entries: [PlanEntry]?
    /// Of `used`: how long the conversation had its machine, in seconds, and what that and its model's
    /// tokens came to, in millionths of a dollar. No amount where the service sells nothing.
    public var machineS: Double?
    public var amountMicros: Int?
    /// Of `had`: the thing said was dealt with by failing, its machine having come to nothing (`why`).
    public var failed: Bool?

    enum CodingKeys: String, CodingKey {
        case seq, at, kind, id, text, n, what, state, stop, error, again, why
        case name, title, status, input, output, server, tool, used, size, entries, failed
        case exitCode = "exit_code"
        case machineS = "machine_s"
        case amountMicros = "amount_micros"
    }

    public init(seq: Int, at: Double = 0, kind: String) {
        self.seq = seq
        self.at = at
        self.kind = kind
    }
}

public struct PlanEntry: Codable, Hashable, Sendable {
    public var text: String
    public var status: String
}

public struct Conversation: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var state: String
    public var machine: String
    public var said: Int
    public var had: Int
    public var events: Int
    public var createdAt: Double
    public var updatedAt: Double

    enum CodingKeys: String, CodingKey {
        case id, title, state, machine, said, had, events
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public var isOpen: Bool { state == "open" }
}
