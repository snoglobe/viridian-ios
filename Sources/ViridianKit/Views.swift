import SwiftUI

// What a conversation is made of on screen: the rows of what was said and done, and the rows of the pane
// that says what is going on. All of it is content, so none of it is glass: glass is for what floats over
// content (the composer, the bars), and the system's own lists and fills are for what is read.

enum Look {
    /// The app's one colour of its own, used sparingly: what its owner said, and what went well.
    static let accent = Color(red: 0.13, green: 0.55, blue: 0.36)
    /// The widest a column of text is let be: lines that are longer are hard to read.
    static let readable: CGFloat = 720

    /// What a grouped pane lies on.
    static var grouped: Color {
        #if os(iOS)
        Color(uiColor: .systemGroupedBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    // What a sheet lies on, said outright so that it is the same at every height: a step up from what is
    // behind it, as the system's own sheets are, in dark as in light.

    /// A sheet of things to read.
    static var sheet: Color {
        #if os(iOS)
        Color(
            uiColor: UIColor(dynamicProvider: { traits in
                traits.userInterfaceStyle == .dark ? UIColor.secondarySystemBackground : UIColor.systemBackground
            }))
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    /// A sheet with a grouped list in it, and the list's rows on it.
    static var sheetGrouped: Color {
        #if os(iOS)
        Color(uiColor: .secondarySystemBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    static var sheetRow: Color {
        #if os(iOS)
        Color(uiColor: .tertiarySystemBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }
}

private struct DrawnStillKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the views are being drawn once, into a picture: nothing that only shows by moving is used.
    public var drawnStill: Bool {
        get { self[DrawnStillKey.self] }
        set { self[DrawnStillKey.self] = newValue }
    }
}

/// Something is going on. The system's own indicator; in a picture, an arc, since that one cannot be drawn still.
struct Working: View {
    @Environment(\.drawnStill) private var still

    var body: some View {
        if still {
            Circle()
                .trim(from: 0.1, to: 0.8)
                .stroke(.secondary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .frame(width: 14, height: 14)
        } else {
            ProgressView().controlSize(.small)
        }
    }
}

// The conversation.

struct SaidRow: View {
    let said: Transcript.Said

    var body: some View {
        Text(said.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .foregroundStyle(.white)
            .background(Look.accent.opacity(said.had ? 1 : 0.6), in: .rect(cornerRadius: 20))
            .textSelection(.enabled)
            // What was said keeps to the trailing side, and leaves room on the other to say whose it is.
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 48)
            .accessibilityLabel("You said: \(said.text)")
    }
}

struct MessageRow: View {
    let message: Transcript.Message

    /// What the agent wrote, with the emphasis and code it marked: as it wrote it where that cannot be read.
    private var marked: AttributedString {
        let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let inline = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: inline)) ?? AttributedString(text)
    }

    var body: some View {
        Text(marked)
            .font(message.isThought ? .callout : .body)
            .italic(message.isThought)
            .foregroundStyle(message.isThought ? .secondary : .primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
    }
}

/// One thing the agent did: what it was, how it went, and, opened, what came of it.
struct ToolRow: View {
    let call: Transcript.ToolCall
    @State private var opened = false

    private var symbol: String {
        switch call.what {
        case "edit": return "pencil"
        case "execute": return "terminal"
        case "read": return "doc.text"
        case "search": return "magnifyingglass"
        default: return call.server == nil ? "wrench.and.screwdriver" : "point.3.connected.trianglepath.dotted"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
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
                    .foregroundStyle(.secondary)
                    .lineLimit(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 30)
                    .textSelection(.enabled)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(.rect)
        .onTapGesture { withAnimation(.snappy(duration: 0.2)) { opened.toggle() } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(call.title.isEmpty ? call.name : call.title): \(call.headline)")
        .accessibilityHint(call.output.isEmpty ? "" : "Shows output")
    }

    @ViewBuilder private var status: some View {
        if call.isRunning {
            Working()
        } else if call.failed {
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        } else {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Look.accent)
        }
    }
}

/// Things the agent did one after another, as one group: they belong together, and read as a list.
struct ToolGroup: View {
    let calls: [Transcript.ToolCall]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(calls.enumerated()), id: \.element.id) { at, call in
                if at > 0 { Divider().padding(.leading, 42) }
                ToolRow(call: call)
            }
        }
        // The system's fill: right in light and in dark, and over whatever is behind it.
        .background(.fill.tertiary, in: .rect(cornerRadius: 16))
    }
}

struct NoteRow: View {
    let note: Transcript.Note

    var body: some View {
        Text(note.text)
            .font(.footnote)
            .foregroundStyle(note.isProblem ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 2)
    }
}

/// A conversation's items as they are laid out: things done one after another are one block.
enum Block: Identifiable {
    case said(Transcript.Said)
    case message(Transcript.Message)
    case tools([Transcript.ToolCall])
    case note(Transcript.Note)
    /// A job the agent sent in, where it did: shown as its graph.
    case job(String)

    var id: String {
        switch self {
        case .said(let said): return "said-\(said.n)"
        case .message(let message): return "message-\(message.id)"
        case .tools(let calls): return "tools-\(calls.first?.id ?? "")"
        case .note(let note): return "note-\(note.seq)"
        case .job(let job): return "job-\(job)"
        }
    }

    static func of(_ items: [Transcript.Item]) -> [Block] {
        var blocks: [Block] = []
        for item in items {
            switch item {
            case .said(let said): blocks.append(.said(said))
            case .message(let message): blocks.append(.message(message))
            case .note(let note): blocks.append(.note(note))
            case .tool(let call):
                if case .tools(let before) = blocks.last {
                    blocks[blocks.count - 1] = .tools(before + [call])
                } else {
                    blocks.append(.tools([call]))
                }
                // A job that was sent in is shown where it was, as soon as the service has said which it is.
                if call.server == "viridian", call.tool == "submit_job", call.status == "completed",
                   let job = Transcript.jobID(in: call.output), !blocks.contains(where: { $0.id == "job-\(job)" }) {
                    blocks.append(.job(job))
                }
            }
        }
        return blocks
    }
}

/// Blocks as rows, oldest first. A job among them is drawn by whoever knows of the conversation's jobs.
struct BlockRows<JobView: View>: View {
    let blocks: [Block]
    @ViewBuilder let job: (String) -> JobView

    var body: some View {
        ForEach(blocks) { block in
            switch block {
            case .said(let said): SaidRow(said: said)
            case .message(let message): MessageRow(message: message)
            case .tools(let calls): ToolGroup(calls: calls)
            case .note(let note): NoteRow(note: note)
            case .job(let id): job(id)
            }
        }
    }
}

extension BlockRows where JobView == EmptyView {
    /// Rows of something that has no jobs in it: what an agent of a job did.
    init(blocks: [Block]) {
        self.init(blocks: blocks) { _ in EmptyView() }
    }
}

/// Everything said and done in a conversation, oldest first. Not a scroll view itself: whoever shows it scrolls it.
public struct TranscriptRows: View {
    let model: ConversationModel

    public init(model: ConversationModel) {
        self.model = model
    }

    private var transcript: Transcript { model.transcript }

    public var body: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            BlockRows(blocks: Block.of(transcript.items)) { id in
                // A job is shown as its graph where the agent sent it in, without anybody asking for it.
                JobCard(id: id, job: model.jobs[id], rounds: model.rounds[id], chosen: model.reading) { pick in
                    model.reading = pick
                }
                .padding(14)
                .background(.fill.tertiary, in: .rect(cornerRadius: 16))
            }
            if transcript.working && transcript.doing == nil {
                HStack(spacing: 8) {
                    Working()
                    Text("Thinking").font(.subheadline).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// The pane: what is going on, without reading the conversation.

/// The pane, as the sections of a list: now, the plan, the jobs, what it has used, what it did.
public struct PaneSections: View {
    let model: ConversationModel
    /// What a dot of a job's graph does when it is chosen here.
    let open: (AgentPick) -> Void
    /// What its rows lie on, where that is said: in a sheet. Else the list's own.
    let rows: Color?

    public init(model: ConversationModel, open: ((AgentPick) -> Void)? = nil, rows: Color? = nil) {
        self.model = model
        self.open = open ?? { pick in model.reading = pick }
        self.rows = rows
    }

    private var transcript: Transcript { model.transcript }

    public var body: some View {
        Section("Now") {
            LabeledContent {
                Text(machine.word).foregroundStyle(machine.colour)
            } label: {
                Label("Machine", systemImage: "desktopcomputer")
            }
            if let doing = transcript.doing {
                Label {
                    Text(doing.headline)
                        .font(.system(.footnote, design: .monospaced))
                        .lineLimit(2)
                        .truncationMode(.middle)
                } icon: {
                    Working()
                }
            } else if transcript.working {
                Label { Text("Thinking") } icon: { Working() }
            } else {
                Label(transcript.closed ? "Closed" : "Idle", systemImage: transcript.closed ? "lock" : "pause.circle")
                    .foregroundStyle(.secondary)
            }
        }
        .listRowBackground(rows)
        if !transcript.plan.isEmpty {
            Section("Plan") {
                ForEach(Array(transcript.plan.enumerated()), id: \.offset) { _, entry in
                    Label {
                        Text(entry.text).foregroundStyle(entry.status == "completed" ? .secondary : .primary)
                    } icon: {
                        Image(systemName: entry.status == "completed" ? "checkmark.circle.fill" : entry.status == "in_progress" ? "circle.dotted" : "circle")
                            .foregroundStyle(entry.status == "completed" ? Look.accent : Color.gray)
                    }
                }
            }
            .listRowBackground(rows)
        }
        if !transcript.jobs.isEmpty {
            Section("Jobs") {
                ForEach(transcript.jobs, id: \.self) { id in
                    JobCard(
                        id: id, job: model.jobs[id], rounds: model.rounds[id], chosen: model.reading, height: 170,
                        open: open
                    )
                    .padding(.vertical, 4)
                }
            }
            .listRowBackground(rows)
        }
        Section("Usage") {
            LabeledContent("Cost", value: transcript.cost ?? "$0.00")
            LabeledContent("Machine time", value: Self.time(transcript.machineSeconds))
            if transcript.contextSize > 0 {
                LabeledContent("Context") {
                    Text(Double(transcript.contextUsed) / Double(transcript.contextSize), format: .percent.precision(.fractionLength(0)))
                }
            }
        }
        .listRowBackground(rows)
        Section("Activity") {
            let calls = Array(transcript.toolCalls.reversed().prefix(40))
            if calls.isEmpty {
                Text("No activity yet").foregroundStyle(.secondary)
            }
            ForEach(calls, id: \.id) { call in
                Label {
                    Text(call.headline)
                        .font(.system(.footnote, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                } icon: {
                    if call.isRunning {
                        Working()
                    } else {
                        Image(systemName: call.failed ? "xmark.circle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(call.failed ? AnyShapeStyle(.red) : AnyShapeStyle(Look.accent))
                    }
                }
            }
        }
        .listRowBackground(rows)
    }

    private var machine: (word: String, colour: Color) {
        switch transcript.machine {
        case "awake": return ("Awake", Look.accent)
        case "waking": return ("Waking", .orange)
        default: return ("Asleep", .secondary)
        }
    }

    /// How long, as a person says it: seconds under a minute, then minutes, then hours and minutes.
    static func time(_ seconds: Double) -> String {
        guard seconds >= 1 else { return "0 min" }
        let style = Duration.UnitsFormatStyle(allowedUnits: seconds < 60 ? [.seconds] : seconds < 3600 ? [.minutes] : [.hours, .minutes], width: .abbreviated)
        return Duration.seconds(seconds.rounded()).formatted(style)
    }
}
