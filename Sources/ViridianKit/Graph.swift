import CoreGraphics
import Foundation

// What a job's graph is made of before anything is drawn: where each score goes, which dot a finger is
// nearest, a patch as its files and lines, and what an agent was asked and said as the rows a conversation
// is shown in. Nothing here is a view, so all of it is tested where there is no screen.

/// A dot of a job's graph that somebody chose: one agent of one round.
public struct AgentPick: Hashable, Identifiable, Sendable {
    public var job: String
    public var round: Int
    public var agent: Int

    public init(job: String, round: Int, agent: Int) {
        self.job = job
        self.round = round
        self.agent = agent
    }

    public var id: String { "\(job)-\(round)-\(agent)" }
}

/// A job's rounds laid out to be drawn as the service's own picture of a job has them: across, the rounds,
/// from the code as it was sent in; up, the score, with better always up. From what a round began with, a
/// line goes to each of its agents' versions, placed at its score; the line that is kept goes from what
/// each round began with to what the next one did.
public struct GraphPlan: Equatable, Sendable {
    public struct Dot: Equatable, Identifiable, Sendable {
        public var round: Int
        public var agent: Int
        /// Across: the column of its round, with the code sent in at 0.
        public var x: Double
        /// Up: 0 at the floor of what is drawn, 1 at the best score there is.
        public var y: Double
        public var score: Double?
        /// Whether it is this agent's change its round kept.
        public var kept: Bool
        /// Whether it is not where its score is: it has none, or one further down than is drawn.
        public var off: Bool

        public var id: String { "\(round)-\(agent)" }
    }

    /// What a round began from, which is what the round before it came to. At column 0, the code sent in.
    public struct Level: Equatable, Sendable {
        public var column: Int
        public var y: Double
        public var score: Double
    }

    public private(set) var levels: [Level] = []
    public private(set) var dots: [Dot] = []
    /// The numbers of the rounds that are over, by column: the first is at column 1.
    public private(set) var rounds: [Int] = []
    /// Whether a round is being run now: it is a column of its own, with nothing in it yet.
    public private(set) var underWay = false
    public private(set) var maximize = true

    /// How many columns there are after the first: the rounds that are over, and the one under way.
    public var columns: Int { rounds.count + (underWay ? 1 : 0) }

    /// - Parameters:
    ///   - start: what the code scored as it was sent in, where that is known before any round is over.
    ///   - underWay: whether the job is still running a round.
    public init(start: Double?, rounds: [JobRounds.Round], maximize: Bool, underWay: Bool) {
        let rounds = rounds.sorted { $0.round < $1.round }
        self.maximize = maximize
        self.underWay = underWay
        self.rounds = rounds.map(\.round)
        var scores: [Double] = []
        if let first = rounds.first?.baseline ?? start { scores.append(first) }
        scores += rounds.map(\.score)
        guard !scores.isEmpty else {
            self.underWay = false
            return
        }
        func better(_ score: Double) -> Double { maximize ? score : -score }
        let agents = rounds.flatMap { $0.agents ?? [] }.compactMap(\.score)
        let low = scores.map(better).min() ?? 0
        let high = (scores + agents).map(better).max() ?? 0
        // Where nothing is better than anything else there is still something to draw: a level line.
        let span = high > low ? high - low : max(abs(high) * 0.1, 1)
        // Under the lowest of what was kept there is room for what scored worse, half as much as there is
        // above it. What scored worse still is drawn at the floor: a change that broke everything would
        // otherwise press every other score into one line.
        let floor = low - span / 2
        let top = low + span
        func up(_ score: Double) -> Double { (better(score) - floor) / (top - floor) }
        levels = scores.enumerated().map { Level(column: $0.offset, y: up($0.element), score: $0.element) }
        for (at, round) in rounds.enumerated() {
            for agent in round.agents ?? [] {
                let y = agent.score.map(up)
                dots.append(
                    Dot(
                        round: round.round, agent: agent.agent, x: Double(at + 1), y: max(y ?? 0, 0),
                        score: agent.score, kept: round.promoted && round.kept == agent.agent,
                        off: y == nil || (y ?? 0) < 0))
            }
        }
    }

    // Where things are in a drawing of some size. The plot keeps clear of the edges: at the bottom there is
    // a line of words under it.

    public static let inset = (leading: CGFloat(22), trailing: CGFloat(22), top: CGFloat(24), bottom: CGFloat(34))
    /// The narrowest a column is drawn. A job with more rounds than fit is drawn wider than its room, and scrolled.
    public static let narrowest: CGFloat = 46

    /// How wide a drawing has to be for every column to be told from the next.
    public var needed: CGFloat {
        Self.inset.leading + Self.inset.trailing + CGFloat(max(columns, 1)) * Self.narrowest
    }

    public func point(x: Double, y: Double, in size: CGSize) -> CGPoint {
        let inset = Self.inset
        let across = max(size.width - inset.leading - inset.trailing, 1)
        let high = max(size.height - inset.top - inset.bottom, 1)
        // With nothing but the code sent in, it is in the middle.
        let part = columns == 0 ? 0.5 : x / Double(columns)
        return CGPoint(x: inset.leading + across * part, y: inset.top + high * (1 - min(max(y, 0), 1)))
    }

    public func point(of dot: Dot, in size: CGSize) -> CGPoint { point(x: dot.x, y: dot.y, in: size) }

    /// The dot nearest a place that was touched, where one is within reach: dots are small, so the whole
    /// drawing takes the touch. Of dots that lie on one another, the one that was kept, and else the first.
    public func nearest(to place: CGPoint, in size: CGSize, within reach: CGFloat = 40) -> Dot? {
        var best: (dot: Dot, far: CGFloat)?
        for dot in dots {
            let at = point(of: dot, in: size)
            let far = hypot(at.x - place.x, at.y - place.y)
            guard far <= reach else { continue }
            guard let have = best else {
                best = (dot, far)
                continue
            }
            let asFar = abs(far - have.far) < 0.5
            if far < have.far - 0.5 || (asFar && dot.kept && !have.dot.kept) { best = (dot, far) }
        }
        return best?.dot
    }
}

/// A score as a person reads it: with as many digits as tell it from its neighbours, and no more.
public func scoreText(_ score: Double) -> String {
    if score == score.rounded(), abs(score) < 1e12 {
        return score.formatted(.number.precision(.fractionLength(0)))
    }
    return score.formatted(.number.precision(.significantDigits(1...4)))
}

/// A patch as a person reads it: its files, each with its lines.
public struct Patch: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case added, removed, context, hunk, note
    }

    public struct Line: Equatable, Identifiable, Sendable {
        public var id: Int
        public var kind: Kind
        public var text: String
    }

    public struct File: Equatable, Identifiable, Sendable {
        public var id: Int
        public var path: String
        public var added = 0
        public var removed = 0
        public var lines: [Line] = []
    }

    public private(set) var files: [File] = []

    public init(_ text: String) {
        var inHunk = false
        var number = 0
        func line(_ kind: Kind, _ text: String) -> Line {
            number += 1
            return Line(id: number, kind: kind, text: text)
        }
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let row = raw.hasSuffix("\r") ? String(raw.dropLast()) : String(raw)
            if row.hasPrefix("diff --git ") {
                // "diff --git a/PATH b/PATH": the path it has afterwards, until a line below says otherwise.
                let path = row.range(of: " b/").map { String(row[$0.upperBound...]) } ?? row
                files.append(File(id: files.count, path: path))
                inHunk = false
                continue
            }
            guard !files.isEmpty else { continue }
            let at = files.count - 1
            if row.hasPrefix("@@") {
                inHunk = true
                files[at].lines.append(line(.hunk, row))
            } else if !inHunk {
                // Before a file's first hunk: what git says of the file, of which a person wants little.
                if row.hasPrefix("new file mode") {
                    files[at].lines.append(line(.note, "New file"))
                } else if row.hasPrefix("deleted file mode") {
                    files[at].lines.append(line(.note, "Deleted"))
                } else if row.hasPrefix("rename from ") {
                    files[at].lines.append(line(.note, "Renamed from \(row.dropFirst("rename from ".count))"))
                } else if row.hasPrefix("Binary files ") || row.hasPrefix("GIT binary patch") {
                    files[at].lines.append(line(.note, "A binary file: it differs"))
                } else if row.hasPrefix("+++ b/") {
                    files[at].path = String(row.dropFirst("+++ b/".count))
                }
            } else if row.hasPrefix("+") {
                files[at].added += 1
                files[at].lines.append(line(.added, row))
            } else if row.hasPrefix("-") {
                files[at].removed += 1
                files[at].lines.append(line(.removed, row))
            } else if row.hasPrefix("\\") {
                files[at].lines.append(line(.note, String(row.dropFirst(2))))
            } else if !row.isEmpty {
                // A line that is as it was begins with a space, even an empty one: a row with nothing in
                // it is the end of the patch, and no line of any file.
                files[at].lines.append(line(.context, row))
            }
        }
    }

    public var added: Int { files.reduce(0) { $0 + $1.added } }
    public var removed: Int { files.reduce(0) { $0 + $1.removed } }
}

/// What an agent of a job was asked and said, as the rows a conversation is shown in.
public struct Trace: Equatable, Sendable {
    /// What it was asked before the model first spoke: the harness's own words, and the task.
    public private(set) var asked: [String] = []
    public private(set) var items: [Transcript.Item] = []

    public init(_ messages: [AgentRead.Message]) {
        var spoken = false
        var calls: [String: Int] = [:]
        for (at, message) in messages.enumerated() {
            let text = message.text + (message.cut.map { "\n… \($0) more characters" } ?? "")
            switch message.role {
            case "assistant":
                spoken = true
                if let thought = message.thought, !thought.isEmpty {
                    items.append(.message(.init(id: "t\(at)", text: thought, isThought: true)))
                }
                if !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    items.append(.message(.init(id: "m\(at)", text: text, isThought: false)))
                }
                for (nth, tool) in (message.tools ?? []).enumerated() {
                    var call = Transcript.ToolCall(id: "c\(at)-\(nth)")
                    call.name = tool.name
                    call.title = tool.name
                    call.what = Self.kind(of: tool.name)
                    call.status = "completed"
                    call.input = try? JSONDecoder().decode(JSONValue.self, from: Data(tool.arguments.utf8))
                    if call.input == nil, !tool.arguments.isEmpty { call.title = "\(tool.name) \(tool.arguments)" }
                    if !tool.id.isEmpty { calls[tool.id] = items.count }
                    items.append(.tool(call))
                }
            case "tool":
                if let id = message.toolCallId, let place = calls[id], case .tool(var call) = items[place] {
                    call.output = text
                    items[place] = .tool(call)
                } else {
                    items.append(.note(.init(seq: at, text: text, isProblem: false)))
                }
            default:
                if !spoken {
                    if !text.isEmpty { asked.append(text) }
                } else if text.count <= 80 {
                    // The harness's own words, between the model's: a line, as a note.
                    items.append(.note(.init(seq: at, text: text, isProblem: false)))
                } else {
                    // And where it says more than a line (what it made of a long conversation): to be read
                    // as text is, and told from what the model said by how it is set.
                    items.append(.message(.init(id: "h\(at)", text: text, isThought: true)))
                }
            }
        }
    }

    /// What a tool does, by what it is called: which symbol it is shown with.
    static func kind(of name: String) -> String {
        let name = name.lowercased()
        if ["shell", "bash", "exec", "run", "command"].contains(where: name.contains) { return "execute" }
        if ["write", "edit", "patch", "replace", "create"].contains(where: name.contains) { return "edit" }
        if ["search", "grep", "glob", "find"].contains(where: name.contains) { return "search" }
        if ["read", "view", "cat", "list"].contains(where: name.contains) { return "read" }
        return "other"
    }
}
