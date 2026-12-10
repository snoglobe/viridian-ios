import Accessibility
import SwiftUI

// A job as a graph, and one of its agents as what it changed and what it did.
//
// The graph is the kind the service's own picture of a job is (rounds across, a line to each agent's
// version, the kept line through them), drawn as the rest of the app is: in the system's colours and the
// app's one accent, on the same fill as the things an agent did. Its dots are small, so the whole of it
// takes a touch and gives it to the nearest; what a dot is told by is not its colour alone (the one that
// was kept is larger, the one with no score is hollow); and each dot is an element of its own to
// VoiceOver, which is told the scores and never the colours.

/// What VoiceOver plays and says of the graph: the kept line as one series, the agents' scores as another.
struct GraphAudio: AXChartDescriptorRepresentable {
    let plan: GraphPlan
    let summary: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let names = ["Start"] + plan.rounds.map { "Round \($0)" }
        let scores = plan.levels.map(\.score) + plan.dots.compactMap(\.score)
        let low = scores.min() ?? 0
        let high = max(scores.max() ?? 1, low + 1e-9)
        let across = AXCategoricalDataAxisDescriptor(title: "Round", categoryOrder: names)
        let up = AXNumericDataAxisDescriptor(title: "Score", range: low...high, gridlinePositions: []) { scoreText($0) }
        let kept = AXDataSeriesDescriptor(
            name: "Kept", isContinuous: true,
            dataPoints: plan.levels.map { AXDataPoint(x: names[min($0.column, names.count - 1)], y: $0.score) })
        let agents = AXDataSeriesDescriptor(
            name: "Agents", isContinuous: false,
            dataPoints: plan.dots.compactMap { dot in
                dot.score.map { AXDataPoint(x: "Round \(dot.round)", y: $0, additionalValues: [], label: "Agent \(dot.agent)") }
            })
        return AXChartDescriptor(
            title: "Scores by round", summary: summary, xAxis: across, yAxis: up, additionalAxes: [], series: [kept, agents])
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {}
}

/// The graph itself: nothing but the drawing, and the touch.
struct JobGraph: View {
    let plan: GraphPlan
    /// The dot whose agent is being read, if one is: it is ringed.
    let chosen: String?
    let summary: String
    let pick: (GraphPlan.Dot) -> Void

    var body: some View {
        GeometryReader { room in
            // A job with more rounds than fit is drawn as wide as it needs, and scrolled: its newest round in view.
            let size = CGSize(width: max(room.size.width, plan.needed), height: room.size.height)
            ScrollView(.horizontal) {
                Canvas { context, size in
                    Self.draw(plan, chosen: chosen, in: &context, size: size)
                }
                .frame(width: size.width, height: size.height)
                .contentShape(.rect)
                .gesture(
                    SpatialTapGesture().onEnded { touch in
                        if let dot = plan.nearest(to: touch.location, in: size) { pick(dot) }
                    }
                )
                .accessibilityLabel("Scores by round")
                .accessibilityValue(summary)
                .accessibilityChildren {
                    ForEach(plan.dots) { dot in
                        Button(Self.said(dot, in: plan)) { pick(dot) }
                            .accessibilityHint("Shows this agent's diff and trace")
                    }
                }
                .accessibilityChartDescriptor(GraphAudio(plan: plan, summary: summary))
            }
            .defaultScrollAnchor(.trailing)
            .scrollIndicators(.hidden)
            // Still, where all of it fits: only a job with more rounds than fit is moved.
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// A dot as it is said aloud: where it is, what it scored, what its round began from, and whether it was kept.
    static func said(_ dot: GraphPlan.Dot, in plan: GraphPlan) -> String {
        let column = plan.rounds.firstIndex(of: dot.round) ?? 0
        let from = plan.levels.indices.contains(column) ? plan.levels[column].score : nil
        var words = "Round \(dot.round), agent \(dot.agent): "
        words += dot.score.map { "score \(scoreText($0))" } ?? "no score"
        if let from { words += ", baseline \(scoreText(from))" }
        if dot.kept { words += ", kept" }
        return words
    }

    static func draw(_ plan: GraphPlan, chosen: String?, in context: inout GraphicsContext, size: CGSize) {
        // The system's own inks, which are right in light and in dark, and the app's one accent for what was kept.
        let ink = Color.primary
        let faint = Color.secondary
        let kept = Look.accent
        let inset = GraphPlan.inset
        let foot = size.height - inset.bottom
        let wide = plan.columns == 0 ? size.width : (size.width - inset.leading - inset.trailing) / CGFloat(plan.columns)
        func line(_ from: CGPoint, _ to: CGPoint) -> Path {
            var path = Path()
            path.move(to: from)
            path.addLine(to: to)
            return path
        }
        func ring(_ at: CGPoint, _ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2))
        }

        // A rule for each round, and its name under it. Not said aloud: the dots say where they are.
        for column in 0...plan.columns {
            let x = plan.point(x: Double(column), y: 0, in: size).x
            context.stroke(
                line(CGPoint(x: x, y: inset.top - 10), CGPoint(x: x, y: foot + 6)), with: .color(faint.opacity(0.25)), lineWidth: 1)
            let number = column == 0 ? nil : (column <= plan.rounds.count ? plan.rounds[column - 1] : (plan.rounds.last ?? 0) + 1)
            let name = number.map { wide >= 76 ? "Round \($0)" : "\($0)" } ?? "Start"
            // The first and the last keep to their side of their rule, so neither is cut by the edge.
            let side: (anchor: UnitPoint, by: CGFloat) =
                column == 0 ? (.leading, -12) : (column == plan.columns ? (.trailing, 12) : (.center, 0))
            context.draw(
                Text(name).font(.caption2.weight(.medium)).foregroundStyle(faint),
                at: CGPoint(x: x + side.by, y: foot + 19), anchor: side.anchor)
        }
        guard !plan.levels.isEmpty else {
            context.draw(
                Text("Measuring baseline").font(.footnote).foregroundStyle(faint),
                at: CGPoint(x: size.width / 2, y: (inset.top + foot) / 2))
            return
        }

        // From what each round began with: a level line to where its agents ended, and a line to each of them.
        for column in plan.rounds.indices.map({ $0 + 1 }) {
            let began = plan.levels[column - 1]
            let from = plan.point(x: Double(column - 1), y: began.y, in: size)
            let level = plan.point(x: Double(column), y: began.y, in: size)
            context.stroke(line(from, level), with: .color(faint.opacity(0.6)), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 6]))
            for dot in plan.dots where dot.round == plan.rounds[column - 1] {
                let style = dot.off
                    ? StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1, 5])
                    : StrokeStyle(lineWidth: 1.5, lineCap: .round)
                context.stroke(line(from, plan.point(of: dot, in: size)), with: .color(faint.opacity(dot.off ? 0.6 : 0.9)), style: style)
            }
        }
        // The round under way: its level line, and a ring where its agents will be.
        if plan.underWay, let began = plan.levels.last {
            let from = plan.point(x: Double(plan.rounds.count), y: began.y, in: size)
            let to = plan.point(x: Double(plan.columns), y: began.y, in: size)
            context.stroke(line(from, to), with: .color(faint.opacity(0.6)), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 6]))
            context.stroke(ring(to, 5.5), with: .color(faint), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
        }

        // What was kept, round by round: the one thick line.
        var through = Path()
        for (at, level) in plan.levels.enumerated() {
            let point = plan.point(x: Double(level.column), y: level.y, in: size)
            if at == 0 { through.move(to: point) } else { through.addLine(to: point) }
        }
        context.stroke(through, with: .color(kept), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        if let first = plan.levels.first {
            // Where it began, even before there is a line.
            context.fill(ring(plan.point(x: 0, y: first.y, in: size), 5), with: .color(kept))
        }

        // The agents' versions, each at its score: the ones that were kept last, over the others.
        for dot in plan.dots.sorted(by: { !$0.kept && $1.kept }) {
            let at = plan.point(of: dot, in: size)
            if dot.off {
                // No score, or one below what is drawn: hollow, at the floor.
                context.stroke(ring(at, 4), with: .color(faint), lineWidth: 1.5)
            } else if dot.kept {
                context.fill(ring(at, 7), with: .color(kept))
            } else {
                context.fill(ring(at, 4), with: .color(ink))
            }
            if dot.id == chosen {
                context.stroke(ring(at, 11), with: .color(kept), lineWidth: 2)
            }
        }
    }
}

/// A job the agent sent in: what it has come to in a line, and its rounds as a graph.
struct JobCard: View {
    let id: String
    let job: Job?
    let rounds: JobRounds?
    /// The agent that is being read, if one of this job's is.
    let chosen: AgentPick?
    /// How high the graph is drawn: lower in the pane than in a conversation.
    var height: CGFloat = 200
    let open: (AgentPick) -> Void

    private var plan: GraphPlan {
        GraphPlan(
            start: job?.startScore, rounds: rounds?.rounds ?? [], maximize: rounds?.maximize ?? true,
            underWay: job.map { !$0.isOver && $0.startScore != nil } ?? false)
    }

    private var asked: Int { max(job?.spec.rounds ?? 1, 1) }

    static func coloured(_ words: String, _ colour: Color) -> AttributedString {
        var said = AttributedString(words)
        said.foregroundColor = colour
        return said
    }

    private var state: String {
        guard let job else { return "starting" }
        if job.waiting && job.state != "succeeded" { return "waiting" }
        return job.state
    }

    private var colour: Color {
        switch job?.state {
        case "succeeded": return Look.accent
        case "failed", "cancelled": return .red
        default: return .orange
        }
    }

    /// What the job has come to, without reading the graph: the score it began from and the best so far.
    private var headline: String {
        guard let start = rounds?.rounds.first?.baseline ?? job?.startScore else { return "No score yet" }
        let best = rounds?.rounds.last?.score ?? job?.bestScore ?? start
        return best == start ? scoreText(start) : "\(scoreText(start)) → \(scoreText(best))"
    }

    private var standing: String {
        guard let job else { return "Queued" }
        var words = job.isOver
            ? (job.roundsDone == 1 ? "1 round" : "\(job.roundsDone) rounds")
            : "Round \(min(job.roundsDone + 1, asked)) of \(asked)"
        if let agents = job.spec.agents { words += " · \(agents) agents" }
        if rounds?.maximize == false { words += " · lower is better" }
        return words
    }

    private var summary: String {
        "\(headline). \(standing). \(state.capitalized)."
    }

    var body: some View {
        let plan = self.plan
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label {
                    Text("Job \(String(id.suffix(6)))")
                } icon: {
                    Image(systemName: "square.stack.3d.up").foregroundStyle(Color.gray)
                }
                .font(.subheadline.weight(.medium))
                Spacer()
                // Its colour as part of the words themselves: a Mac's form gives a row's words its own.
                Text(Self.coloured(state.capitalized, colour))
                    .font(.footnote.weight(.medium))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                Text(standing)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            JobGraph(
                plan: plan, chosen: chosen.flatMap { $0.job == id ? "\($0.round)-\($0.agent)" : nil }, summary: summary
            ) { dot in
                open(AgentPick(job: id, round: dot.round, agent: dot.agent))
            }
            .frame(height: height)
        }
    }
}

// One agent, read.

/// What a patch's lines look like: what was added and removed is told by its sign as well as its colour.
struct PatchRows: View {
    let patch: Patch

    var body: some View {
        ForEach(patch.files) { file in
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(file.path)
                        .font(.system(.footnote, design: .monospaced).weight(.semibold))
                        .lineLimit(2)
                        .truncationMode(.head)
                    Spacer(minLength: 4)
                    Text("+\(file.added)").foregroundStyle(.green)
                    Text("−\(file.removed)").foregroundStyle(.red)
                }
                .font(.system(.footnote, design: .monospaced))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(file.path): \(file.added) lines added, \(file.removed) removed")
                Divider()
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(file.lines) { line in
                        Text(line.text.isEmpty ? " " : line.text)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(line.kind == .hunk || line.kind == .note ? .secondary : .primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, line.kind == .hunk ? 6 : 1.5)
                            // Square, from edge to edge: lines that were added one after another are one block.
                            .background { Rectangle().fill(Self.tint(line.kind)) }
                    }
                }
                .padding(.bottom, 6)
            }
            .background(.fill.tertiary, in: .rect(cornerRadius: 14))
            .clipShape(.rect(cornerRadius: 14))
        }
    }

    static func tint(_ kind: Patch.Kind) -> Color {
        switch kind {
        case .added: return .green.opacity(0.16)
        case .removed: return .red.opacity(0.16)
        default: return .clear
        }
    }
}

/// One agent of one round: how it ended, and then what it changed or what it did, whichever is asked for.
struct AgentPage: View {
    let reading: AgentReading
    /// The round it is of, for going to the round's other agents.
    let round: JobRounds.Round?
    let choose: (Int) -> Void
    /// Which of the two is shown: `diff`, what it changed, or `trace`, what it did.
    @State private var showing: String

    init(reading: AgentReading, round: JobRounds.Round?, showing: String = "diff", choose: @escaping (Int) -> Void) {
        self.reading = reading
        self.round = round
        self.choose = choose
        _showing = State(initialValue: showing)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if let agents = round?.agents, agents.count > 1 {
                    others(agents)
                }
                if let about = reading.about {
                    summary(about)
                    Picker("Show", selection: $showing) {
                        Text("Diff").tag("diff")
                        Text("Trace").tag("trace")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    if showing == "diff" {
                        diff(about)
                    } else {
                        trace(about)
                    }
                } else if let problem = reading.problem {
                    ContentUnavailableView {
                        Label("Couldn't Load", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(problem)
                    } actions: {
                        Button("Try Again") { Task { await reading.load() } }
                    }
                } else {
                    HStack(spacing: 8) {
                        Working()
                        Text("Loading").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                }
            }
            .frame(maxWidth: Look.readable)
            .frame(maxWidth: .infinity)
            .padding()
        }
        .task(id: reading.pick) { await reading.load() }
    }

    /// The round's agents, to go from one to the next without going back to the graph: dots that lie on one
    /// another there are each reached here.
    private func others(_ agents: [JobRounds.Agent]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(agents) { agent in
                    let here = agent.agent == reading.pick.agent
                    Button {
                        choose(agent.agent)
                    } label: {
                        HStack(spacing: 5) {
                            if round?.promoted == true, round?.kept == agent.agent {
                                Image(systemName: "checkmark.circle.fill")
                            }
                            Text("Agent \(agent.agent)")
                            Text(agent.score.map(scoreText) ?? "–").monospacedDigit().opacity(0.75)
                        }
                        .font(.footnote.weight(here ? .semibold : .regular))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(here ? Look.accent : .secondary)
                    .accessibilityLabel(
                        "Agent \(agent.agent), \(agent.score.map { "score \(scoreText($0))" } ?? "no score")"
                            + (round?.kept == agent.agent ? ", kept" : ""))
                    .accessibilityAddTraits(here ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func summary(_ about: AgentRead) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(about.score.map(scoreText) ?? "No score")
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                if about.kept {
                    Label("Kept", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Look.accent)
                }
            }
            Text(Self.against(about)).font(.subheadline)
            Text(Self.ended(about)).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func diff(_ about: AgentRead) -> some View {
        if let text = about.diff, !text.isEmpty {
            let patch = Patch(text)
            Text("\(patch.files.count == 1 ? "1 file" : "\(patch.files.count) files") changed: \(patch.added) added, \(patch.removed) removed")
                .font(.footnote)
                .foregroundStyle(.secondary)
            PatchRows(patch: patch)
            if about.diffCut {
                Text("Diff truncated.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } else if about.changed {
            ContentUnavailableView(
                "Diff Unavailable", systemImage: "doc.questionmark",
                description: Text("The diff for this agent wasn't saved."))
        } else {
            ContentUnavailableView(
                "No Changes", systemImage: "equal.circle",
                description: Text("This agent didn't change the code."))
        }
    }

    @ViewBuilder private func trace(_ about: AgentRead) -> some View {
        if about.messages == nil {
            ContentUnavailableView(
                "Trace Unavailable", systemImage: "text.bubble",
                description: Text("Transcripts aren't saved for this job."))
        } else {
            let trace = Trace(reading.messages)
            if !trace.asked.isEmpty {
                DisclosureGroup("Prompt") {
                    ForEach(Array(trace.asked.enumerated()), id: \.offset) { _, words in
                        Text(words)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(.top, 6)
                    }
                }
                .font(.subheadline.weight(.medium))
            }
            BlockRows(blocks: Block.of(trace.items))
            if reading.hasMore {
                // Reached by scrolling to it, and then the page after is asked for.
                HStack(spacing: 8) {
                    Working()
                    Text("Loading").font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .task { await reading.more() }
            }
        }
    }

    /// Its score against what its round began from, in numbers.
    static func against(_ about: AgentRead) -> String {
        guard let baseline = about.baseline else { return "" }
        guard let score = about.score, score != baseline else { return "Baseline \(scoreText(baseline))" }
        var change = "\(score > baseline ? "+" : "−")\(scoreText(abs(score - baseline)))"
        if baseline != 0 {
            let part = abs(score - baseline) / abs(baseline)
            change += " (\(part.formatted(.percent.precision(.significantDigits(1...3)))))"
        }
        let better = (score > baseline) == about.maximize
        return "\(change) vs baseline \(scoreText(baseline)) · \(better ? "better" : "worse")"
    }

    /// How it ended, and how long it took.
    static func ended(_ about: AgentRead) -> String {
        var words: String
        switch about.status {
        case "finished": words = "Finished"
        case "budget_exhausted":
            switch about.ranOut {
            case "context": words = "Out of context"
            case "credit": words = "Out of credit"
            case "time": words = "Time limit reached"
            case "turns": words = "Turn limit reached"
            case "tokens": words = "Token limit reached"
            default: words = "Limit reached"
            }
        case "harness_stopped": words = "Stopped by harness" + (about.stopped.map { ": \($0)" } ?? "")
        default: words = "Platform error"
        }
        if about.evalStatus == "failed" { words += " · eval failed" }
        if let seconds = about.durationS, seconds >= 1 { words += " · \(PaneSections.time(seconds))" }
        return words
    }
}

/// The sheet an agent is read in. It rests half-way up with the conversation still in reach behind it, so
/// another dot can be tapped without closing it; pulled up, it is the whole screen for reading a long change.
public struct AgentSheet: View {
    @Bindable var model: ConversationModel
    let showing: String

    /// - Parameter showing: which of the two it opens on: `diff` or `trace`.
    public init(model: ConversationModel, showing: String = "diff") {
        self.model = model
        self.showing = showing
    }

    public var body: some View {
        NavigationStack {
            if let pick = model.reading {
                AgentPage(
                    reading: model.reading(of: pick),
                    round: model.rounds[pick.job]?.rounds.first { $0.round == pick.round },
                    showing: showing
                ) { agent in
                    model.reading = AgentPick(job: pick.job, round: pick.round, agent: agent)
                }
                .navigationTitle("Agent \(pick.agent)")
                .navigationSubtitle("Round \(pick.round) · Job \(String(pick.job.suffix(6)))")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { model.reading = nil }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        // One background at every height, as the pane's sheet has: none that changes as it is pulled up.
        .presentationBackground(Look.sheet)
    }
}
