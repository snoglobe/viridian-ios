import SwiftUI

// The app's screens, laid out as Apple's guidelines for iPhone and for iPhone Duo have it:
//
// - By size class, never by a width or a device. Where the width is compact (any iPhone, and a Duo's outer
//   display) there is one thing at a time: the conversations, then one of them, with its pane as a sheet.
//   Where it is regular (a Duo opened) there is one more level beside it, as Mail has its messages beside
//   the one that is open: the conversations beside the conversation, and its pane beside that.
// - With the system's own containers: a navigation split view, an inspector, lists, toolbars. They collapse
//   and expand between the two displays, make room for the fold, and put their buttons in the strip at the
//   side where a Duo has them there. Nothing here says where a bar is.
// - Controls float over what is read, in glass; what is read lies on the system's fills. Each toolbar item
//   has a title and a symbol, and what is seldom wanted is the system's overflow's to hold.

/// What is typed, and the button that says it: or, while the agent works, the one that stops it. One box of
/// glass that floats over the conversation, which scrolls under it. Nothing else is in it: how the
/// conversation stands is under its title and in its pane.
struct Composer: View {
    @Bindable var model: ConversationModel
    @FocusState private var typing: Bool

    private var empty: Bool { model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(model.canSay ? "Message" : "Conversation closed", text: $model.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...8)
                .focused($typing)
                .disabled(!model.canSay)
                .padding(.vertical, 8)
            if model.transcript.working && empty {
                Button {
                    Task { await model.stop() }
                } label: {
                    glyph("stop.fill", on: .red, ink: .white)
                }
                .accessibilityLabel("Stop")
            } else {
                let ready = model.canSay && !model.sending && !empty
                Button {
                    let words = model.draft
                    Task { await model.say(words) }
                } label: {
                    // Its own colours, said outright: grey with nothing to send, the accent with something.
                    glyph("arrow.up", on: ready ? Look.accent : Color.gray.opacity(0.3), ink: ready ? .white : .secondary)
                }
                .disabled(!ready)
                .accessibilityLabel("Send")
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
        .contentShape(.rect(cornerRadius: 24))
        .onTapGesture { typing = true }
    }

    private func glyph(_ name: String, on ground: Color, ink: Color) -> some View {
        Image(systemName: name)
            .font(.body.weight(.semibold))
            .foregroundStyle(ink)
            .frame(width: 34, height: 34)
            .background(ground, in: .circle)
            // As large to a finger as any button, though it is drawn smaller.
            .frame(width: 44, height: 40)
            .contentShape(.rect)
    }
}

/// The conversation: what was said and done, with the newest in view, and the composer floating over its end.
struct ChatColumn: View {
    @Bindable var model: ConversationModel

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                TranscriptRows(model: model)
                    // A column of text is kept to a width that reads well, in the middle of what room there is.
                    .frame(maxWidth: Look.readable)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal)
                    .padding(.vertical, 12)
                Color.clear.frame(height: 1).id("end")
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.transcript.seq) {
                withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo("end", anchor: .bottom) }
            }
        }
        .overlay {
            if model.transcript.items.isEmpty && !model.transcript.working {
                ContentUnavailableView(
                    "New Conversation", systemImage: "bubble.left.and.text.bubble.right",
                    description: Text("Send a message to get started."))
            }
        }
        // Not a bar of its own colour under the controls: they float, and the conversation shows through.
        .safeAreaBar(edge: .bottom) {
            Composer(model: model)
                .frame(maxWidth: Look.readable)
                .frame(maxWidth: .infinity)
                .padding(.horizontal)
                .padding(.bottom, 8)
        }
    }
}

/// The pane: now, the plan, the jobs, what it used, what it did. A list of the system's own, grouped, in a
/// navigation stack of its own: its title and the button that puts it away are in the system's bar, which
/// lines them up with the list and leaves no band of nothing over them.
struct PaneList: View {
    let model: ConversationModel
    let open: (AgentPick) -> Void
    /// Whether it is a sheet over the conversation, and not a column beside it.
    let over: Bool
    let fold: () -> Void

    var body: some View {
        NavigationStack {
            List {
                PaneSections(model: model, open: open)
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .navigationTitle("Progress")
            .toolbar {
                if over {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark", action: fold)
                    }
                } else {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Hide Progress", systemImage: "sidebar.trailing", action: fold)
                    }
                }
            }
        }
    }
}

/// A conversation on screen, in a navigation stack of its own, with its pane as an inspector: beside it
/// where the width is regular, a sheet over it where it is compact. The system says which, and makes room
/// for a fold.
///
/// The inspector is on the stack and not in it. In it, the conversation's bar runs on over the pane and the
/// pane begins under a band of nothing; on it, the pane has the whole height and a bar of its own.
public struct ConversationScreen: View {
    @Bindable var model: ConversationModel
    let close: () -> Void
    @Environment(\.horizontalSizeClass) private var width
    /// Whether the pane is shown beside the conversation, where there is room: it is, until its owner folds
    /// it away, and as they left it the next time.
    @AppStorage("pane.shown") private var paneBeside = true
    /// Whether the pane is shown as a sheet, where there is none: it is not, until its owner asks for it.
    @State private var paneOver = false

    public init(model: ConversationModel, close: @escaping () -> Void = {}) {
        self.model = model
        self.close = close
    }

    private var beside: Bool { width == .regular }

    /// How the conversation stands, in a few words: under its title.
    private var standing: String {
        let transcript = model.transcript
        if transcript.closed || !model.canSay { return "Closed" }
        switch transcript.machine {
        case "awake": return transcript.working ? "Working" : "Awake"
        case "waking": return "Waking"
        default: return "Asleep"
        }
    }

    private var paneShown: Binding<Bool> {
        Binding(
            get: { beside ? paneBeside : paneOver },
            set: { shown in
                if beside { paneBeside = shown } else { paneOver = shown }
            })
    }

    private var reading: Binding<Bool> {
        Binding(get: { model.reading != nil }, set: { shown in if !shown { model.reading = nil } })
    }

    /// A dot chosen in the pane. Where the pane is a sheet itself it goes first: one sheet at a time, and
    /// whoever closes the agent's is back at the conversation.
    private func read(_ pick: AgentPick) {
        guard !beside, paneOver else {
            model.reading = pick
            return
        }
        paneOver = false
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            model.reading = pick
        }
    }

    public var body: some View {
        NavigationStack {
            ChatColumn(model: model)
                .navigationTitle(model.title)
                .navigationSubtitle(standing)
                // Large, and in line with the buttons beside it: read at a glance, and no room given up for it.
                .toolbarTitleDisplayMode(.inlineLarge)
                .toolbar {
                    // What brings the pane back, while it is away: shown, the pane has its own button to go.
                    if !paneShown.wrappedValue {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Progress", systemImage: "sidebar.trailing") {
                                withAnimation { paneShown.wrappedValue = true }
                            }
                        }
                    }
                    // Seldom wanted: the system's own overflow holds it.
                    ToolbarItem(placement: .secondaryAction) {
                        Button("Close Conversation", systemImage: "xmark.circle", role: .destructive, action: close)
                            .disabled(!model.canSay)
                    }
                }
        }
        .inspector(isPresented: paneShown) {
            PaneList(model: model, open: read, over: !beside) {
                withAnimation { paneShown.wrappedValue = false }
            }
            .inspectorColumnWidth(min: 240, ideal: 300, max: 400)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            // One background at every height: left to the system, a sheet is see-through half-way up
            // and solid at the top, and changes from one to the other at a stroke.
            .presentationBackground(Look.grouped)
        }
        // One agent of a job, read: what it changed, and what it did.
        .sheet(isPresented: reading) {
            AgentSheet(model: model)
        }
        // Closed to the outer display, a pane that was beside the conversation is not thrown over it.
        .onChange(of: width) { paneOver = false }
        .onAppear { model.follow() }
        .onDisappear { model.stopFollowing() }
    }
}

/// One conversation in the list: what it is called, and how it stands.
struct ConversationRow: View {
    let title: String
    let conversation: Conversation
    /// Whether its agent is at work just now, as far as the app knows: it does of one it has open.
    let working: Bool

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).lineLimit(2)
                HStack(spacing: 6) {
                    if working {
                        Working()
                        Text("Working").foregroundStyle(.orange)
                    } else {
                        Text(state)
                    }
                    Text("·")
                    Text(Date(timeIntervalSince1970: conversation.updatedAt).formatted(.relative(presentation: .named)))
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        } icon: {
            Image(systemName: symbol.name).foregroundStyle(symbol.style)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var state: String {
        if !conversation.isOpen { return "Closed" }
        switch conversation.machine {
        case "awake": return "Awake"
        case "waking": return "Waking"
        default: return "Asleep"
        }
    }

    /// Said as colours of their own: a list tints its rows' symbols, and how a conversation stands is not a tint.
    private var symbol: (name: String, style: AnyShapeStyle) {
        if !conversation.isOpen { return ("lock", AnyShapeStyle(Color.gray.opacity(0.6))) }
        switch conversation.machine {
        case "awake": return ("circle.fill", AnyShapeStyle(Look.accent))
        case "waking": return ("circle.dotted", AnyShapeStyle(Color.orange))
        default: return ("moon.fill", AnyShapeStyle(Color.gray))
        }
    }
}

/// The conversations, the one that is open, and its pane: three side by side where there is room, each of
/// the two at the sides folded away or brought back by its owner; one after the other where there is not.
/// A split view of the system's own.
public struct Conversations: View {
    @Bindable var app: AppModel
    /// Whether the conversations are shown beside the one that is open: as their owner left it, kept between launches.
    @AppStorage("conversations.shown") private var listShown = true
    private let fixed: NavigationSplitViewVisibility?

    public init(app: AppModel, showing columns: NavigationSplitViewVisibility? = nil) {
        self.app = app
        self.fixed = columns
    }

    private var columns: Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { fixed ?? (listShown ? .all : .detailOnly) },
            set: { listShown = $0 != .detailOnly })
    }

    public var body: some View {
        NavigationSplitView(columnVisibility: columns) {
            ConversationsList(app: app)
                #if os(iOS)
                .navigationSplitViewColumnWidth(min: 220, ideal: 270, max: 340)
                #endif
        } detail: {
            if let conversation = app.conversations.first(where: { $0.id == app.opened }) {
                // A conversation brings its own navigation stack, with its pane beside that.
                ConversationScreen(model: app.model(for: conversation)) {
                    Task { await app.close(conversation) }
                }
                // Another conversation is another screen, with its own pane and its own place.
                .id(conversation.id)
            } else {
                NavigationStack {
                    ContentUnavailableView {
                        Label("No Conversation Selected", systemImage: "bubble.left.and.text.bubble.right")
                    } description: {
                        Text("Choose a conversation or start a new one.")
                    } actions: {
                        Button("New Conversation") { app.beginAndOpen() }.buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        // Beside the conversation, and not over it: the conversations stay in view while one is open, until
        // their owner folds them away with the system's own button, which brings them back too.
        .navigationSplitViewStyle(.balanced)
        .task { await app.refresh() }
    }
}

/// The conversations, as a list: the leading pane of the split view, and the whole screen where one thing
/// is shown at a time. By how each stands: those with a machine awake, those that sleep, those that are
/// closed, each group folded away or not, and all of it searched.
public struct ConversationsList: View {
    @Bindable var app: AppModel
    @State private var sought = ""
    @AppStorage("list.awake") private var awakeShown = true
    @AppStorage("list.asleep") private var asleepShown = true
    @AppStorage("list.closed") private var closedShown = false

    public init(app: AppModel) {
        self.app = app
    }

    private func those(_ wanted: (Conversation) -> Bool) -> [Conversation] {
        app.conversations.filter { conversation in
            wanted(conversation) && (sought.isEmpty || app.title(of: conversation).localizedCaseInsensitiveContains(sought))
        }
    }

    public var body: some View {
        List(selection: $app.opened) {
            if let problem = app.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            group("Awake", those { $0.isOpen && $0.machine != "asleep" }, $awakeShown)
            group("Asleep", those { $0.isOpen && $0.machine == "asleep" }, $asleepShown)
            group("Closed", those { !$0.isOpen }, $closedShown)
        }
        .listStyle(.sidebar)
        .searchable(text: $sought, prompt: "Search Conversations")
        .overlay {
            if app.conversations.isEmpty && !app.loading {
                ContentUnavailableView {
                    Label("No Conversations", systemImage: "bubble.left.and.text.bubble.right")
                } description: {
                    Text("Start a new conversation to begin.")
                } actions: {
                    Button("New Conversation") { app.beginAndOpen() }.buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("Conversations")
        .refreshable { await app.refresh() }
        // What acts on the list stays with the list, over its own pane.
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Conversation", systemImage: "square.and.pencil") { app.beginAndOpen() }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    app.signOut()
                }
            }
        }
    }

    /// A group of conversations that stand alike, under what they are and how many: folded away or not.
    @ViewBuilder
    private func group(_ name: String, _ conversations: [Conversation], _ shown: Binding<Bool>) -> some View {
        if !conversations.isEmpty {
            Section(isExpanded: shown) {
                ForEach(conversations) { conversation in
                    ConversationRow(
                        title: app.title(of: conversation), conversation: conversation,
                        working: app.isWorking(conversation)
                    )
                    .tag(conversation.id)
                    .swipeActions {
                        if conversation.isOpen {
                            Button("Close", systemImage: "xmark.circle", role: .destructive) {
                                Task { await app.close(conversation) }
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text(name)
                    Spacer()
                    Text(conversations.count, format: .number).monospacedDigit()
                }
            }
        }
    }
}

/// Signing in: as on the website, with a code that is mailed, or with a key of an account's.
public struct SignIn: View {
    @Bindable var app: AppModel
    @State private var email = ""
    @State private var code = ""
    @State private var key = ""
    @State private var mailed = false
    @State private var busy = false
    @State private var orgs: [Org] = []
    @State private var token = ""
    @State private var waiting: Waiting?
    @Environment(\.openURL) private var openURL

    public init(app: AppModel) {
        self.app = app
    }

    public var body: some View {
        NavigationStack {
            Form {
                if let problem = app.problem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                if !orgs.isEmpty {
                    Section("Choose Account") {
                        ForEach(orgs) { org in
                            Button(org.name) {
                                app.signIn(Credentials(service: Client.defaultService, token: token, org: org.name, email: email))
                            }
                        }
                    }
                } else {
                    Section {
                        if let waiting {
                            LabeledContent("Code", value: waiting.userCode)
                            Link("Open Page Again", destination: waiting.page)
                            Button("Cancel", role: .cancel) { self.waiting = nil }
                        } else {
                            Button("Sign In on the Web") { Task { await website() } }
                                .disabled(busy)
                        }
                    } footer: {
                        Text(
                            waiting == nil
                                ? "Sign in with Google, GitHub or email in your browser, then approve this device."
                                : "Approve this device on the page that opened. Check that the code matches.")
                    }
                    Section("Email Code") {
                        TextField("you@example.com", text: $email)
                            .textContentType(.emailAddress)
                            #if os(iOS)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                        if mailed {
                            TextField("Code", text: $code)
                                .textContentType(.oneTimeCode)
                                .autocorrectionDisabled()
                            Button("Sign In") { Task { await finish() } }.disabled(busy || code.count < 8)
                        } else {
                            Button("Email Me a Code") { Task { await mail() } }.disabled(busy || !email.contains("@"))
                        }
                    }
                    Section("API Key") {
                        SecureField("vk_…", text: $key).autocorrectionDisabled()
                        Button("Sign In") {
                            app.signIn(Credentials(service: Client.defaultService, token: key.trimmingCharacters(in: .whitespacesAndNewlines)))
                        }
                        .disabled(!key.hasPrefix("vk_"))
                    }
                }
            }
            .formStyle(.grouped)
            // A form is not stretched across a wide display: it keeps to a width that reads well.
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .background(Look.grouped)
            .navigationTitle("Viridian")
        }
    }

    private func mail() async {
        busy = true
        defer { busy = false }
        do {
            try await Client().mailCode(to: email)
            mailed = true
            app.problem = nil
        } catch {
            app.problem = error.localizedDescription
        }
    }

    private func finish() async {
        busy = true
        defer { busy = false }
        do {
            let signedIn = try await Client().signIn(email: email, code: code, device: SignIn.device)
            try await entered(token: signedIn.token, as: signedIn.user)
        } catch {
            app.problem = error.localizedDescription
        }
    }

    /// Signed in: into the one account its user has, or asked which of several.
    private func entered(token: String, as user: User) async throws {
        self.token = token
        email = user.email
        let me = try await Client(credentials: Credentials(service: Client.defaultService, token: token)).me()
        if me.orgs.count == 1, let only = me.orgs.first {
            app.signIn(Credentials(service: Client.defaultService, token: token, org: only.name, email: user.email))
        } else if me.orgs.isEmpty {
            app.problem = "No account found for this email. Create one on the website first."
        } else {
            orgs = me.orgs
        }
    }

    /// Asks to be let in, opens the page where its user does that, and asks until they have: for as long
    /// as the asking lasts, and as long as this is still the asking that is shown.
    private func website() async {
        busy = true
        do {
            let begun = try await Client().deviceStart(label: SignIn.device)
            waiting = begun
            busy = false
            app.problem = nil
            openURL(begun.page)
            let until = Date().addingTimeInterval(begun.expiresIn)
            while waiting == begun, Date() < until {
                try await Task.sleep(for: .seconds(max(1, begun.interval)))
                if let signedIn = try await Client().deviceToken(begun) {
                    waiting = nil
                    try await entered(token: signedIn.token, as: signedIn.user)
                    return
                }
            }
            if waiting == begun {
                waiting = nil
                app.problem = "Sign-in timed out. Try again."
            }
        } catch {
            busy = false
            waiting = nil
            app.problem = error.localizedDescription
        }
    }

    static let device = "Viridian for iPhone"
}

/// The app: signing in, or the conversations.
public struct Root: View {
    @Bindable var app: AppModel
    private let columns: NavigationSplitViewVisibility?

    public init(app: AppModel, showing columns: NavigationSplitViewVisibility? = nil) {
        self.app = app
        self.columns = columns
    }

    public var body: some View {
        Group {
            if app.isSignedIn {
                Conversations(app: app, showing: columns)
            } else {
                SignIn(app: app)
            }
        }
        .tint(Look.accent)
    }
}
