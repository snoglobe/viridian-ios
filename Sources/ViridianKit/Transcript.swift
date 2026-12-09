import Foundation

/// What a conversation's events come to, as a screen shows it: the things said and done, in the order
/// they began, and what is so of the conversation just now.
///
/// Events arrive in order and are laid over what is there (`apply`): a message grows by its pieces, a
/// tool call by its updates. Applying the same event twice changes nothing, so a reader that asks again
/// from an older place is safe.
public struct Transcript: Equatable, Sendable {
    public enum Item: Identifiable, Equatable, Sendable {
        case said(Said)
        case message(Message)
        case tool(ToolCall)
        case note(Note)

        public var id: String {
            switch self {
            case .said(let said): return "said-\(said.n)"
            case .message(let message): return "message-\(message.id)"
            case .tool(let tool): return "tool-\(tool.id)"
            case .note(let note): return "note-\(note.seq)"
            }
        }
    }

    /// Something the conversation's owner said.
    public struct Said: Equatable, Sendable {
        public var n: Int
        public var text: String
        public var at: Double
        /// Whether its machine has dealt with it.
        public var had: Bool
    }

    /// Something the agent said, or thought: one message, grown from its pieces.
    public struct Message: Equatable, Sendable {
        public var id: String
        public var text: String
        public var isThought: Bool
    }

    /// One thing the agent did.
    public struct ToolCall: Equatable, Sendable {
        public var id: String
        public var name: String = ""
        public var title: String = ""
        /// `edit`, `execute`, `read`, `search`, `other`.
        public var what: String = "other"
        /// `pending`, `in_progress`, `completed`, `failed`.
        public var status: String = "pending"
        public var input: JSONValue?
        public var output: String = ""
        public var exitCode: Int?
        /// Where it is a tool of a server the agent was given: which server, and which tool of its.
        public var server: String?
        public var tool: String?

        public var isRunning: Bool { status == "pending" || status == "in_progress" }
        public var failed: Bool { status == "failed" }

        /// The one line that says what it is: the command, the path, or else its name.
        public var headline: String {
            if let command = input?["command"]?.string, !command.isEmpty { return command }
            if let path = input?["path"]?.string, !path.isEmpty { return path }
            if let tool, let server { return "\(server): \(tool)" }
            return title.isEmpty ? name : title
        }
    }

    /// Something that happened to the conversation and is neither said nor done: its machine woke or
    /// slept, a turn was stopped or failed, it was closed.
    public struct Note: Equatable, Sendable {
        public var seq: Int
        public var text: String
        public var isProblem: Bool
    }

    public private(set) var items: [Item] = []
    /// The place of the last event that was applied: what to ask for events after.
    public private(set) var seq = 0
    public private(set) var title = ""
    /// `asleep`, `waking`, `awake`.
    public private(set) var machine = "asleep"
    /// Whether a turn is under way.
    public private(set) var working = false
    public private(set) var closed = false
    public private(set) var contextUsed = 0
    public private(set) var contextSize = 0
    /// What the conversation has come to so far, in millionths of a dollar: nil where nothing said so.
    public private(set) var costMicros: Int?
    /// How long it has had a machine so far, in seconds.
    public private(set) var machineSeconds = 0.0
    public private(set) var plan: [PlanEntry] = []
    /// The ids of the jobs the agent sent in to the service from this conversation, oldest first.
    public private(set) var jobs: [String] = []

    private var index: [String: Int] = [:]

    public init() {}

    public var toolCalls: [ToolCall] {
        items.compactMap { item in
            if case .tool(let tool) = item { return tool }
            return nil
        }
    }

    /// What the agent is at just now, if anything: the newest thing it does that has not ended.
    public var doing: ToolCall? { toolCalls.last(where: \.isRunning) }

    public mutating func apply(_ events: [Event]) {
        for event in events where event.seq > seq {
            apply(event)
            seq = event.seq
        }
    }

    private mutating func put(_ item: Item) {
        if let at = index[item.id] {
            items[at] = item
        } else {
            index[item.id] = items.count
            items.append(item)
        }
    }

    private func found(_ id: String) -> Item? { index[id].map { items[$0] } }

    private mutating func note(_ event: Event, _ text: String, problem: Bool = false) {
        put(.note(Note(seq: event.seq, text: text, isProblem: problem)))
    }

    private mutating func apply(_ event: Event) {
        switch event.kind {
        case "said":
            guard let n = event.n else { return }
            if event.what == "stop" {
                if event.why == "no_credit" {
                    // The service's own stop: what the turn had used left its account with nothing.
                    note(event, "Stopped: this account has no credit left. Add credit on the website to go on.", problem: true)
                } else if working {
                    note(event, "Asked to stop")
                }
            } else {
                put(.said(Said(n: n, text: event.text ?? "", at: event.at, had: false)))
                if machine == "asleep" { machine = "waking" }
            }
        case "text", "thought":
            guard let id = event.id, let text = event.text else { return }
            var message = Message(id: id, text: "", isThought: event.kind == "thought")
            if case .message(let before)? = found("message-\(id)") { message = before }
            message.text += text
            put(.message(message))
        case "tool":
            guard let id = event.id else { return }
            var call = ToolCall(id: id)
            if case .tool(let before)? = found("tool-\(id)") { call = before }
            if let name = event.name { call.name = name }
            if let title = event.title { call.title = title }
            if let what = event.what { call.what = what }
            if let status = event.status { call.status = status }
            if let input = event.input { call.input = input }
            if let output = event.output { call.output = output }
            if let exitCode = event.exitCode { call.exitCode = exitCode }
            if let server = event.server { call.server = server }
            if let tool = event.tool { call.tool = tool }
            put(.tool(call))
            if call.server == "viridian", call.tool == "submit_job", call.status == "completed",
               let job = Self.jobID(in: call.output), !jobs.contains(job) {
                jobs.append(job)
            }
        case "turn":
            if event.state == "began" {
                working = true
            } else if event.state == "ended" {
                working = false
                // Nothing goes on once the turn is over, whatever was not told to have ended.
                for (at, item) in items.enumerated() {
                    if case .tool(var call) = item, call.isRunning {
                        call.status = event.stop == "end_turn" ? "completed" : "failed"
                        items[at] = .tool(call)
                    }
                }
                if event.stop == "cancelled" {
                    note(event, "Stopped")
                } else if event.stop == "error" {
                    note(event, "The turn failed: \(event.error ?? "no reason was given")", problem: true)
                }
            }
        case "had":
            guard let n = event.n else { return }
            for (at, item) in items.enumerated() {
                if case .said(var said) = item, said.n <= n, !said.had {
                    said.had = true
                    items[at] = .said(said)
                }
            }
            if event.failed == true {
                // Its machine could not be started, and is tried no more until something else is said.
                working = false
                note(event, "What you said was not dealt with: its machine could not be started. Say it again to try once more.", problem: true)
            }
        case "machine":
            switch event.state {
            case "awake":
                machine = "awake"
                if event.again == true { note(event, "Its machine woke as it was") }
            case "asleep":
                machine = "asleep"
                working = false
            default:
                machine = "asleep"
                working = false
                note(event, "Its machine was lost: \(event.why ?? "no reason was given")", problem: true)
            }
        case "title":
            if let title = event.title, self.title.isEmpty { self.title = title }
        case "context":
            contextUsed = event.used ?? contextUsed
            contextSize = event.size ?? contextSize
        case "plan":
            plan = event.entries ?? []
        case "used":
            machineSeconds += event.machineS ?? 0
            if let amount = event.amountMicros { costMicros = (costMicros ?? 0) + amount }
        case "closed":
            closed = true
            working = false
            note(event, "Closed")
        default:
            break
        }
    }

    /// What it has come to, as a person reads money: to the cent from a dollar up, and finer under it.
    /// In whole numbers throughout: money is not rounded by way of a fraction that cannot be written.
    public var cost: String? {
        guard let micros = costMicros else { return nil }
        let fine = (micros + 50) / 100
        if fine < 10_000 { return String(format: "$0.%04d", fine) }
        let cents = (micros + 5_000) / 10_000
        return String(format: "$%d.%02d", cents / 100, cents % 100)
    }

    /// The id of a job in what `submit_job` answered: the service's tool answers with the job as JSON.
    static func jobID(in output: String) -> String? {
        guard let range = output.range(of: #"job_[0-9a-f]{11,}"#, options: .regularExpression) else { return nil }
        return String(output[range])
    }
}
