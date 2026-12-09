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
/// glass that floats over the conversation, which scrolls under it.
struct Composer: View {
    @Bindable var model: ConversationModel
    @FocusState private var typing: Bool

    private var empty: Bool { model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// What sending will do, where that is not plain: said small, under what is typed.
    private var hint: String {
        if !model.canSay { return "" }
        if model.transcript.working { return "Working" }
        return model.transcript.machine == "asleep" ? "Its machine wakes when you send" : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(model.canSay ? "Message" : "This conversation is closed", text: $model.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...8)
                .focused($typing)
                .disabled(!model.canSay)
            HStack(spacing: 8) {
                if model.transcript.working { Working() }
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Group {
                    if model.transcript.working && empty {
                        Button("Stop", systemImage: "stop.fill") {
                            Task { await model.stop() }
                        }
                        .tint(.red)
                    } else {
                        Button("Send", systemImage: "arrow.up") {
                            let words = model.draft
                            Task { await model.say(words) }
                        }
                        .disabled(!model.canSay || model.sending || empty)
                    }
                }
                .labelStyle(.iconOnly)
                .fontWeight(.semibold)
                // On the glass, and not glass itself: one layer of it is enough.
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 26))
        .contentShape(.rect(cornerRadius: 26))
        .onTapGesture { typing = true }
    }
}

/// Where the pane is not beside the conversation: what is going on, in one line, over the composer. Tapped, the pane.
struct PaneStrip: View {
    let model: ConversationModel
    let open: () -> Void

    var body: some View {
        let transcript = model.transcript
        Button(action: open) {
            HStack(spacing: 8) {
                if transcript.working {
                    Working()
                } else {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(transcript.machine == "awake" ? AnyShapeStyle(Look.accent) : AnyShapeStyle(.tertiary))
                }
                Text(line(transcript))
                    .font(.footnote)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                if !transcript.jobs.isEmpty {
                    Text(transcript.jobs.count == 1 ? "1 job" : "\(transcript.jobs.count) jobs")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.orange)
                }
                Image(systemName: "chevron.up").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .accessibilityLabel("Progress: \(line(transcript))")
        .accessibilityHint("Shows what is going on")
    }

    private func line(_ transcript: Transcript) -> String {
        if let doing = transcript.doing { return doing.headline }
        if transcript.working { return "Thinking" }
        if transcript.closed { return "Closed" }
        switch transcript.machine {
        case "awake": return "Machine awake"
        case "waking": return "Machine waking"
        default: return "Machine asleep"
        }
    }
}

/// The conversation: what was said and done, with the newest in view, and the composer floating over its end.
struct ChatColumn: View {
    @Bindable var model: ConversationModel
    /// Whether the pane is somewhere else than beside this: then a strip over the composer says what it would.
    let showsStrip: Bool
    let openPane: () -> Void

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                TranscriptRows(transcript: model.transcript)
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
                    "Say What You Want Done", systemImage: "bubble.left.and.text.bubble.right",
                    description: Text("This conversation has a machine of its own, with the Viridian tools in it. It wakes when you say something."))
            }
        }
        // Not a bar of its own colour under the controls: they float, and the conversation shows through.
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 8) {
                if showsStrip { PaneStrip(model: model, open: openPane) }
                Composer(model: model)
            }
            .frame(maxWidth: Look.readable)
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }
}

/// The pane: now, the plan, the jobs, what it used, what it did. A list of the system's own, grouped, under
/// a line that says what it is and folds it away.
struct PaneList: View {
    let model: ConversationModel
    let fold: () -> Void

    var body: some View {
        List {
            PaneSections(model: model)
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Text("Progress").font(.headline)
                Spacer()
                // Where the pane is, and not only among the buttons at the side: what folds it is on it.
                Button("Hide Progress", systemImage: "sidebar.trailing", action: fold)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }
}

/// A conversation on screen, with its pane as an inspector: beside it where the width is regular, a sheet
/// over it where it is compact. The system says which, and makes room for a fold.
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
        case "awake": return transcript.working ? "Machine awake · Working" : "Machine awake"
        case "waking": return "Machine waking"
        default: return "Machine asleep"
        }
    }

    private var paneShown: Binding<Bool> {
        Binding(
            get: { beside ? paneBeside : paneOver },
            set: { shown in
                if beside { paneBeside = shown } else { paneOver = shown }
            })
    }

    public var body: some View {
        ChatColumn(model: model, showsStrip: !beside || !paneBeside) { paneShown.wrappedValue = true }
            .navigationTitle(model.title)
            .navigationSubtitle(standing)
            // Large, and in line with the buttons beside it: read at a glance, and no room given up for it.
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Progress", systemImage: "sidebar.trailing") {
                        withAnimation { paneShown.wrappedValue.toggle() }
                    }
                }
                // Seldom wanted: the system's own overflow holds it.
                ToolbarItem(placement: .secondaryAction) {
                    Button("Close Conversation", systemImage: "xmark.circle", role: .destructive, action: close)
                        .disabled(!model.canSay)
                }
            }
            .inspector(isPresented: paneShown) {
                PaneList(model: model) {
                    withAnimation { paneShown.wrappedValue = false }
                }
                .inspectorColumnWidth(min: 240, ideal: 300, max: 400)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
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
            NavigationStack {
                if let conversation = app.conversations.first(where: { $0.id == app.opened }) {
                    ConversationScreen(model: app.model(for: conversation)) {
                        Task { await app.close(conversation) }
                    }
                    // Another conversation is another screen, with its own pane and its own place.
                    .id(conversation.id)
                } else {
                    ContentUnavailableView {
                        Label("No Conversation Selected", systemImage: "bubble.left.and.text.bubble.right")
                    } description: {
                        Text("Choose a conversation, or start a new one.")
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
                    Text("Each one has a machine of its own, with the Viridian tools in it.")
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
                    Section("Which Account") {
                        ForEach(orgs) { org in
                            Button(org.name) {
                                app.signIn(Credentials(service: Client.defaultService, token: token, org: org.name, email: email))
                            }
                        }
                    }
                } else {
                    Section {
                        if let waiting {
                            LabeledContent("This phone's code", value: waiting.userCode)
                            Link("Open the Page Again", destination: waiting.page)
                            Button("Cancel", role: .cancel) { self.waiting = nil }
                        } else {
                            Button("Continue on the Website") { Task { await website() } }
                                .disabled(busy)
                        }
                    } footer: {
                        Text(
                            waiting == nil
                                ? "Sign in there as you always do, with Google, GitHub or email, and let this phone in."
                                : "Let this phone in on the page that opened. It shows the same code.")
                    }
                    Section("With a Code by Email") {
                        TextField("you@example.com", text: $email)
                            .textContentType(.emailAddress)
                            #if os(iOS)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                        if mailed {
                            TextField("The code in the email", text: $code)
                                .textContentType(.oneTimeCode)
                                .autocorrectionDisabled()
                            Button("Sign In") { Task { await finish() } }.disabled(busy || code.count < 8)
                        } else {
                            Button("Email Me a Code") { Task { await mail() } }.disabled(busy || !email.contains("@"))
                        }
                    }
                    Section("With a Key") {
                        SecureField("vk_…", text: $key).autocorrectionDisabled()
                        Button("Use This Key") {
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
            app.problem = "This address belongs to no account yet. Make one on the website first."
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
                app.problem = "Nobody let this phone in in time. Start again."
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
