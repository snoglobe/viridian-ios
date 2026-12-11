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
                .font(Look.text)
                .lineLimit(Self.lines)
                .focused($typing)
                .disabled(!model.canSay)
                .padding(.vertical, 8)
                #if os(macOS)
                // Return says it, as in every Mac app that has a message to send; Option-Return is a new line.
                .onSubmit {
                    guard model.canSay, !model.sending, !empty else { return }
                    let words = model.draft
                    Task { await model.say(words) }
                }
                #endif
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
        .modifier(Boxed())
        .contentShape(.rect(cornerRadius: Boxed.corner))
        .onTapGesture { typing = true }
    }

    /// How many lines the box has room for: on a Mac two at the least, where one is a slot across a window.
    private static var lines: ClosedRange<Int> {
        #if os(macOS)
        2...12
        #else
        1...8
        #endif
    }

    /// What the box is made of. On an iPhone glass, which floats over the conversation. On a Mac a raised
    /// field: the fill the conversation's own groups have, and a line round it. Glass there came out darker
    /// than the window, a slot and not a field.
    private struct Boxed: ViewModifier {
        #if os(macOS)
        static let corner: CGFloat = 16
        #else
        static let corner: CGFloat = 24
        #endif

        func body(content: Content) -> some View {
            #if os(macOS)
            content
                .background(.fill.tertiary, in: .rect(cornerRadius: Self.corner))
                .overlay { RoundedRectangle(cornerRadius: Self.corner).strokeBorder(.separator) }
            #else
            content.glassEffect(.regular.interactive(), in: .rect(cornerRadius: Self.corner))
            #endif
        }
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
            // A long conversation opens at its end and stays there as it grows; a short one begins at the
            // top, under its title, and does not hang at the bottom of an empty window.
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .defaultScrollAnchor(.top, for: .alignment)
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
                // An iPhone leaves room under it of its own; a Mac's window does not, and it sat on the edge.
                #if os(macOS)
                .padding(.bottom, 16)
                #else
                .padding(.bottom, 8)
                #endif
        }
    }
}

/// The pane beside the conversation: now, the plan, the jobs, what it used, what it did. A list of the
/// system's own, grouped, and nothing else: no bar, no title and no button of its own. What an inspector's
/// content says of a title or a toolbar goes to the bar of whatever it is on, and not to one of its own.
struct PaneColumn: View {
    let model: ConversationModel
    let open: (AgentPick) -> Void

    var body: some View {
        #if os(macOS)
        // On a Mac, rounded groups of the app's own on the window's ground (`PaneGroup`), scrolled.
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PaneSections(model: model, open: open)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        #else
        List {
            PaneSections(model: model, open: open)
        }
        .listStyle(.insetGrouped)
        #endif
    }
}

/// The pane over the conversation, where there is no room beside it: a sheet of its own, with its title and
/// the button that closes it in its own bar, on one background at every height.
struct PaneSheet: View {
    let model: ConversationModel
    let open: (AgentPick) -> Void
    let close: () -> Void

    var body: some View {
        NavigationStack {
            List {
                PaneSections(model: model, open: open, rows: Look.sheetRow)
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .scrollContentBackground(.hidden)
            .navigationTitle("Progress")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark", action: close)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        // Said outright, and the rows' with it: left to the system, a sheet is see-through half-way up and
        // solid at the top, and changes from one to the other at a stroke.
        .presentationBackground(Look.sheetGrouped)
    }
}

/// A conversation on screen, in a navigation stack of its own. Its pane is not here: it is beside the whole
/// of the navigation, or a sheet over it, and whoever has both shows it. What is here is the one button
/// that shows it and puts it away.
public struct ConversationScreen: View {
    @Bindable var model: ConversationModel
    /// Whether the pane is shown, wherever it is.
    @Binding var pane: Bool
    let close: () -> Void
    @Environment(\.horizontalSizeClass) private var width

    public init(model: ConversationModel, pane: Binding<Bool> = .constant(false), close: @escaping () -> Void = {}) {
        self.model = model
        self._pane = pane
        self.close = close
    }

    /// How the conversation stands, in a word: under its title.
    private var standing: String {
        let transcript = model.transcript
        if transcript.closed || !model.canSay { return "Closed" }
        switch transcript.machine {
        case "awake": return transcript.working ? "Working" : "Awake"
        case "waking": return "Waking"
        default: return "Asleep"
        }
    }

    private var reading: Binding<Bool> {
        Binding(get: { model.reading != nil }, set: { shown in if !shown { model.reading = nil } })
    }

    public var body: some View {
        NavigationStack {
            ChatColumn(model: model)
                .navigationTitle(model.title)
                .navigationSubtitle(standing)
                // Large, and in line with the buttons beside it: read at a glance, and no room given up for it.
                .toolbarTitleDisplayMode(.inlineLarge)
                .toolbar {
                    // The one button for the pane, always here: it shows it and puts it away. A column at
                    // the side where there is room for one, and a sheet where there is not, each by its own sign.
                    ToolbarItem(placement: .primaryAction) {
                        Button("Progress", systemImage: width == .regular ? "sidebar.trailing" : "info.circle") {
                            withAnimation { pane.toggle() }
                        }
                    }
                    // Seldom wanted: the system's own overflow holds it. A Mac has no overflow, and puts
                    // what is second in the middle of its bar: there it is in the menus, and on the
                    // conversation's row.
                    #if !os(macOS)
                    ToolbarItem(placement: .secondaryAction) {
                        Button("Close Conversation", systemImage: "xmark.circle", role: .destructive, action: close)
                            .disabled(!model.canSay)
                    }
                    #endif
                }
        }
        // One agent of a job, read: what it changed, and what it did.
        .sheet(isPresented: reading) {
            AgentSheet(model: model)
        }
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
    /// Whether the pane is shown beside the conversation, where there is room: it is, until its owner puts
    /// it away, and as they left it the next time.
    @AppStorage("pane.shown") private var paneBeside = true
    /// Whether the pane is shown as a sheet, where there is none: it is not, until its owner asks for it.
    @State private var paneOver = false
    @Environment(\.horizontalSizeClass) private var width
    private let fixed: NavigationSplitViewVisibility?
    private let fixedPane: Bool?

    /// - Parameters:
    ///   - columns: which columns are shown, where that is not their owner's to say: for a drawing.
    ///   - pane: whether the pane is shown beside the conversation, likewise.
    public init(app: AppModel, showing columns: NavigationSplitViewVisibility? = nil, pane: Bool? = nil) {
        self.app = app
        self.fixed = columns
        self.fixedPane = pane
    }

    private var columns: Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { fixed ?? (listShown ? .all : .detailOnly) },
            set: { listShown = $0 != .detailOnly })
    }

    private var beside: Bool { width == .regular }

    /// The conversation that is open, if one is.
    private var open: ConversationModel? {
        app.conversations.first { $0.id == app.opened }.map { app.model(for: $0) }
    }

    /// Whether the pane is shown, wherever it is: what the conversation's one button for it turns.
    private var pane: Binding<Bool> {
        Binding(
            get: { beside ? paneBeside : paneOver },
            set: { shown in
                if beside { paneBeside = shown } else { paneOver = shown }
            })
    }

    /// A dot chosen in the pane. Where the pane is a sheet it goes first: one sheet at a time, and whoever
    /// closes the agent's is back at the conversation.
    private func read(_ pick: AgentPick, in model: ConversationModel) {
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
        NavigationSplitView(columnVisibility: columns) {
            ConversationsList(app: app)
                #if os(iOS)
                .navigationSplitViewColumnWidth(min: 220, ideal: 270, max: 340)
                #endif
        } detail: {
            if let conversation = app.conversations.first(where: { $0.id == app.opened }) {
                // A conversation brings its own navigation stack.
                ConversationScreen(model: app.model(for: conversation), pane: pane) {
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
        // The pane, on the whole of the navigation and in none of it: a column of the full height, under no
        // bar. In a navigation stack or a split view's column it lies under that one's bar, and begins
        // lower as the bar grows.
        .inspector(
            isPresented: Binding(
                get: { beside && (fixedPane ?? paneBeside) && open != nil },
                // Only its owner puts it away: not the display being closed, which hides it for a while.
                set: { shown in if beside { paneBeside = shown } })
        ) {
            if let open {
                PaneColumn(model: open) { read($0, in: open) }
                    .inspectorColumnWidth(min: 240, ideal: 300, max: 400)
            }
        }
        // Where there is no room beside it, a sheet of its own.
        .sheet(isPresented: Binding(get: { !beside && paneOver && open != nil }, set: { paneOver = $0 })) {
            if let open {
                PaneSheet(model: open) {
                    read($0, in: open)
                } close: {
                    paneOver = false
                }
            }
        }
        // Closed to the outer display, a pane that was beside the conversation is not thrown over it.
        .onChange(of: width) { paneOver = false }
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
        // On a Mac in the sidebar itself: left to the system it is in the window's bar, at the far end,
        // which is over the pane.
        #if os(macOS)
        .searchable(text: $sought, placement: .sidebar, prompt: "Search")
        #else
        .searchable(text: $sought, prompt: "Search Conversations")
        #endif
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
            #if !os(macOS)
            ToolbarItem(placement: .secondaryAction) {
                Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    app.signOut()
                }
            }
            #endif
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
                    .contextMenu {
                        if conversation.isOpen {
                            Button("Close Conversation", systemImage: "xmark.circle", role: .destructive) {
                                Task { await app.close(conversation) }
                            }
                        }
                    }
                }
            } header: {
                // How many, right after what they are: at the far end it hangs past the rows on a Mac.
                HStack(spacing: 6) {
                    Text(name)
                    Text(conversations.count, format: .number).monospacedDigit().foregroundStyle(.tertiary)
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

    /// What the website calls this sign-in, where its user lets it in.
    #if os(macOS)
    static let device = "Viridian for Mac"
    #else
    static let device = "Viridian for iPhone"
    #endif
}

/// The app: signing in, or the conversations.
public struct Root: View {
    @Bindable var app: AppModel
    private let columns: NavigationSplitViewVisibility?
    private let pane: Bool?

    public init(app: AppModel, showing columns: NavigationSplitViewVisibility? = nil, pane: Bool? = nil) {
        self.app = app
        self.columns = columns
        self.pane = pane
    }

    public var body: some View {
        Group {
            if app.isSignedIn {
                Conversations(app: app, showing: columns, pane: pane)
            } else {
                SignIn(app: app)
            }
        }
        .tint(Look.accent)
    }
}
