import SwiftUI

// The look of it: few colours, the system's own type, monospace where a machine is quoted.

enum Look {
    static let accent = Color(red: 0.13, green: 0.55, blue: 0.36)
    static let problem = Color(red: 0.78, green: 0.22, blue: 0.20)
    static let quiet = Color.secondary
    static let corner: CGFloat = 14

    static var card: Color {
        #if os(iOS)
        Color(uiColor: .secondarySystemBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    static var page: Color {
        #if os(iOS)
        Color(uiColor: .systemBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }
}

/// A screen is wide when there is room for the conversation and its pane side by side: the inner
/// screen of an iPhone Duo, opened. Folded, and on any other iPhone held upright, it is not.
public enum Width {
    public static let wide: CGFloat = 600

    public static func isWide(_ width: CGFloat) -> Bool { width >= wide }
}

/// Something is going on: an arc that turns. Drawn here, so that it is the same wherever the app is drawn.
struct Turning: View {
    var size: CGFloat = 12
    @State private var turned = false

    var body: some View {
        Circle()
            .trim(from: 0.1, to: 0.8)
            .stroke(Color.orange, style: StrokeStyle(lineWidth: max(1.5, size / 7), lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(turned ? 360 : 0))
            .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: turned)
            .onAppear { turned = true }
            .accessibilityLabel("Working")
    }
}

/// How far along something is: a bar, filled so far.
struct Bar: View {
    let done: Double
    let colour: Color

    var body: some View {
        GeometryReader { size in
            ZStack(alignment: .leading) {
                Capsule().fill(colour.opacity(0.15))
                Capsule().fill(colour).frame(width: max(6, size.size.width * min(max(done, 0), 1)))
            }
        }
        .frame(height: 6)
    }
}

// What was said and done, as rows.

struct SaidRow: View {
    let said: Transcript.Said

    var body: some View {
        HStack {
            Spacer(minLength: 40)
            Text(said.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Look.accent.opacity(said.had ? 0.92 : 0.6), in: RoundedRectangle(cornerRadius: Look.corner))
                .foregroundStyle(.white)
                .textSelection(.enabled)
        }
    }
}

struct MessageRow: View {
    let message: Transcript.Message

    var body: some View {
        Text(message.text.trimmingCharacters(in: .whitespacesAndNewlines))
            .font(message.isThought ? .callout.italic() : .body)
            .foregroundStyle(message.isThought ? Look.quiet : Color.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
    }
}

struct ToolRow: View {
    let call: Transcript.ToolCall
    var compact = false
    @State private var opened = false

    private var glyph: String {
        switch call.what {
        case "edit": return "pencil"
        case "execute": return "terminal"
        case "read": return "doc.text"
        case "search": return "magnifyingglass"
        default: return call.server == nil ? "wrench.and.screwdriver" : "bolt.horizontal"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: glyph)
                    .font(.footnote)
                    .foregroundStyle(Look.quiet)
                    .frame(width: 18)
                Text(call.headline)
                    .font(.system(.footnote, design: .monospaced))
                    .lineLimit(opened ? 6 : 1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                status
            }
            if opened, !call.output.isEmpty {
                Text(call.output.trimmingCharacters(in: .newlines))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Look.quiet)
                    .lineLimit(compact ? 8 : 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Look.card, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy(duration: 0.15)) { opened.toggle() } }
        .accessibilityLabel("\(call.title.isEmpty ? call.name : call.title): \(call.headline)")
    }

    @ViewBuilder private var status: some View {
        if call.isRunning {
            Turning()
        } else if call.failed {
            Image(systemName: "xmark.circle.fill").foregroundStyle(Look.problem).font(.footnote)
        } else {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Look.accent).font(.footnote)
        }
    }
}

struct NoteRow: View {
    let note: Transcript.Note

    var body: some View {
        Text(note.text)
            .font(.caption)
            .foregroundStyle(note.isProblem ? Look.problem : Look.quiet)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 2)
    }
}

/// Everything said and done in a conversation, oldest first. Not a scroll view itself, so that it can be
/// drawn whole where it is looked at without a screen.
public struct TranscriptRows: View {
    let transcript: Transcript

    public init(transcript: Transcript) {
        self.transcript = transcript
    }

    public var body: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(transcript.items) { item in
                switch item {
                case .said(let said): SaidRow(said: said)
                case .message(let message): MessageRow(message: message)
                case .tool(let call): ToolRow(call: call)
                case .note(let note): NoteRow(note: note)
                }
            }
            if transcript.working && transcript.doing == nil {
                HStack(spacing: 8) {
                    Turning(size: 14)
                    Text("Thinking").font(.footnote).foregroundStyle(Look.quiet)
                }
            }
        }
    }
}

// The pane: what is going on, without reading the conversation.

struct Chip: View {
    let text: String
    let colour: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(colour.opacity(0.14), in: Capsule())
            .foregroundStyle(colour)
    }
}

struct JobCard: View {
    let id: String
    let job: Job?
    let line: String?

    private var rounds: Int { job?.spec.rounds ?? 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Job").font(.subheadline.weight(.semibold))
                Text(String(id.suffix(6))).font(.system(.caption, design: .monospaced)).foregroundStyle(Look.quiet)
                Spacer()
                Chip(text: state, colour: colour)
            }
            if let job {
                Bar(done: Double(min(job.roundsDone, rounds)) / Double(max(rounds, 1)), colour: colour)
                HStack {
                    Text("Round \(min(job.roundsDone + (job.isOver ? 0 : 1), rounds)) of \(rounds)")
                    if let agents = job.spec.agents { Text("· \(agents) agents") }
                    Spacer()
                    if let start = job.startScore {
                        Text(scores(start, job.bestScore)).monospacedDigit()
                    }
                }
                .font(.caption)
                .foregroundStyle(Look.quiet)
            }
            if let line, !line.isEmpty {
                Text(line.trimmingCharacters(in: .whitespaces))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Look.quiet)
                    .lineLimit(2)
            }
        }
        .padding(12)
        .background(Look.card, in: RoundedRectangle(cornerRadius: Look.corner))
    }

    private var state: String {
        guard let job else { return "…" }
        if job.waiting && job.state != "succeeded" { return "waiting" }
        return job.state
    }

    private var colour: Color {
        switch job?.state {
        case "succeeded": return Look.accent
        case "failed", "cancelled": return Look.problem
        default: return .orange
        }
    }

    private func scores(_ start: Double, _ best: Double?) -> String {
        let from = start.formatted(.number.precision(.significantDigits(3)))
        guard let best, best != start else { return from }
        return "\(from) → \(best.formatted(.number.precision(.significantDigits(3))))"
    }
}

/// The pane's content, top to bottom. As `TranscriptRows`: no scroll view of its own.
public struct PaneRows: View {
    let model: ConversationModel

    public init(model: ConversationModel) {
        self.model = model
    }

    private var transcript: Transcript { model.transcript }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            now
            if !transcript.plan.isEmpty { plan }
            if !transcript.jobs.isEmpty { jobs }
            activity
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(Look.quiet)
    }

    private var now: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Chip(text: machine.0, colour: machine.1)
                if transcript.working { Chip(text: "working", colour: .orange) }
                Spacer()
                if let cost = transcript.cost {
                    Text("\(cost) so far").font(.caption).foregroundStyle(Look.quiet)
                }
                if transcript.contextSize > 0 {
                    Text("\(Int(Double(transcript.contextUsed) / Double(transcript.contextSize) * 100))% of context")
                        .font(.caption)
                        .foregroundStyle(Look.quiet)
                }
            }
            if let doing = transcript.doing {
                ToolRow(call: doing, compact: true)
            } else if !transcript.working {
                Text(transcript.closed ? "This conversation is closed." : "Nothing is under way.")
                    .font(.footnote)
                    .foregroundStyle(Look.quiet)
            }
        }
    }

    private var machine: (String, Color) {
        switch transcript.machine {
        case "awake": return ("machine awake", Look.accent)
        case "waking": return ("machine waking", .orange)
        default: return ("machine asleep", Look.quiet)
        }
    }

    private var plan: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading("Plan")
            ForEach(Array(transcript.plan.enumerated()), id: \.offset) { _, entry in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: entry.status == "completed" ? "checkmark.circle.fill" : entry.status == "in_progress" ? "circle.dotted" : "circle")
                        .font(.footnote)
                        .foregroundStyle(entry.status == "completed" ? Look.accent : Look.quiet)
                    Text(entry.text).font(.footnote)
                }
            }
        }
    }

    private var jobs: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Jobs")
            ForEach(transcript.jobs, id: \.self) { id in
                JobCard(id: id, job: model.jobs[id], line: model.lastLine[id])
            }
        }
    }

    private var activity: some View {
        let calls = transcript.toolCalls.reversed()
        return VStack(alignment: .leading, spacing: 6) {
            heading("Activity")
            if calls.isEmpty {
                Text("Nothing yet.").font(.footnote).foregroundStyle(Look.quiet)
            }
            ForEach(Array(calls.prefix(40)), id: \.id) { call in
                ToolRow(call: call, compact: true)
            }
        }
    }
}
