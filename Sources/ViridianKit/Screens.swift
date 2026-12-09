import SwiftUI

/// What is typed, and the button that says it: or, while the agent works, the one that stops it.
struct Composer: View {
    @Bindable var model: ConversationModel
    @FocusState private var typing: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(model.canSay ? "Say something" : "Closed", text: $model.draft, axis: .vertical)
                .lineLimit(1...6)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Look.card, in: RoundedRectangle(cornerRadius: 20))
                .focused($typing)
                .disabled(!model.canSay)
            if model.transcript.working && model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    Task { await model.stop() }
                } label: {
                    Image(systemName: "stop.circle.fill").font(.system(size: 32))
                }
                .tint(Look.problem)
                .accessibilityLabel("Stop")
            } else {
                Button {
                    let words = model.draft
                    Task { await model.say(words) }
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
                }
                .tint(Look.accent)
                .disabled(!model.canSay || model.sending || model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

/// The conversation: what was said and done, with the newest in view, and the composer under it.
struct ChatColumn: View {
    @Bindable var model: ConversationModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    TranscriptRows(transcript: model.transcript)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                    Color.clear.frame(height: 1).id("end")
                }
                .defaultScrollAnchor(.bottom)
                .onChange(of: model.transcript.seq) {
                    withAnimation(.easeOut(duration: 0.15)) { reader.scrollTo("end", anchor: .bottom) }
                }
            }
            Composer(model: model)
        }
    }
}

struct PaneColumn: View {
    let model: ConversationModel

    var body: some View {
        ScrollView {
            PaneRows(model: model)
                .padding(14)
        }
        .background(Look.page)
    }
}

/// The strip above the composer on a narrow screen: what is going on, in one line. Tapped, the pane.
public struct PaneStrip: View {
    let model: ConversationModel
    let open: () -> Void

    public init(model: ConversationModel, open: @escaping () -> Void) {
        self.model = model
        self.open = open
    }

    public var body: some View {
        let transcript = model.transcript
        Button(action: open) {
            HStack(spacing: 8) {
                if transcript.working {
                    Turning()
                } else {
                    Image(systemName: "circle.fill").font(.system(size: 7))
                        .foregroundStyle(transcript.machine == "awake" ? Look.accent : Look.quiet)
                }
                Text(line(transcript))
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if !transcript.jobs.isEmpty {
                    Chip(text: "\(transcript.jobs.count) job\(transcript.jobs.count == 1 ? "" : "s")", colour: .orange)
                }
                Image(systemName: "chevron.up").font(.caption2).foregroundStyle(Look.quiet)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Look.card)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Progress")
    }

    private func line(_ transcript: Transcript) -> String {
        if let doing = transcript.doing { return doing.headline }
        if transcript.working { return "thinking" }
        if transcript.closed { return "closed" }
        return transcript.machine == "awake" ? "idle" : "machine \(transcript.machine)"
    }
}

/// A conversation on screen. Wide: the conversation and its pane side by side. Narrow: the conversation,
/// with what is going on in a strip above the composer, and the pane as a sheet over it.
public struct ConversationScreen: View {
    @Bindable var model: ConversationModel
    @State private var paneShown = false

    public init(model: ConversationModel) {
        self.model = model
    }

    public var body: some View {
        GeometryReader { size in
            if Width.isWide(size.size.width) {
                HStack(spacing: 0) {
                    ChatColumn(model: model)
                        .frame(width: size.size.width * 0.56)
                    Divider()
                    PaneColumn(model: model)
                }
            } else {
                VStack(spacing: 0) {
                    ScrollViewReader { reader in
                        ScrollView {
                            TranscriptRows(transcript: model.transcript)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                            Color.clear.frame(height: 1).id("end")
                        }
                        .defaultScrollAnchor(.bottom)
                        .onChange(of: model.transcript.seq) {
                            withAnimation(.easeOut(duration: 0.15)) { reader.scrollTo("end", anchor: .bottom) }
                        }
                    }
                    PaneStrip(model: model) { paneShown = true }
                    Composer(model: model)
                }
                .sheet(isPresented: $paneShown) {
                    NavigationStack {
                        PaneColumn(model: model)
                            .navigationTitle("Progress")
                            #if os(iOS)
                            .navigationBarTitleDisplayMode(.inline)
                            #endif
                    }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            }
        }
        .navigationTitle(model.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear { model.follow() }
        .onDisappear { model.stopFollowing() }
    }
}

/// The list of conversations, and from there each one.
public struct ConversationList: View {
    @Bindable var app: AppModel
    @State private var path: [Conversation] = []

    public init(app: AppModel) {
        self.app = app
    }

    public var body: some View {
        NavigationStack(path: $path) {
            List {
                if let problem = app.problem {
                    Text(problem).font(.footnote).foregroundStyle(Look.problem)
                }
                ForEach(app.conversations) { conversation in
                    NavigationLink(value: conversation) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(conversation.title.isEmpty ? "New conversation" : conversation.title)
                                .font(.body.weight(.medium))
                                .lineLimit(1)
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(conversation.machine == "awake" ? Look.accent : Look.quiet.opacity(0.4))
                                    .frame(width: 7, height: 7)
                                Text(conversation.isOpen ? conversation.machine : "closed")
                                Text("·")
                                Text(Date(timeIntervalSince1970: conversation.updatedAt), style: .relative)
                            }
                            .font(.caption)
                            .foregroundStyle(Look.quiet)
                        }
                    }
                    .swipeActions {
                        if conversation.isOpen {
                            Button("Close", role: .destructive) { Task { await app.close(conversation) } }
                        }
                    }
                }
            }
            .overlay {
                if app.conversations.isEmpty && !app.loading {
                    ContentUnavailableView(
                        "No conversations yet", systemImage: "bubble.left.and.text.bubble.right",
                        description: Text("Each one gets a machine of its own, with the Viridian tools in it."))
                }
            }
            .navigationTitle("Conversations")
            .navigationDestination(for: Conversation.self) { conversation in
                ConversationScreen(model: app.model(for: conversation))
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { if let made = await app.begin() { path = [made] } }
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("New conversation")
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Sign out") { app.signOut() }.font(.footnote)
                }
            }
            .refreshable { await app.refresh() }
            .task { await app.refresh() }
        }
        .tint(Look.accent)
    }
}

/// Signing in: with a code that is mailed, or with a key of an org's.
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
                    Text(problem).font(.footnote).foregroundStyle(Look.problem)
                }
                if !orgs.isEmpty {
                    Section("Which account") {
                        ForEach(orgs) { org in
                            Button(org.name) {
                                app.signIn(Credentials(service: Client.defaultService, token: token, org: org.name, email: email))
                            }
                        }
                    }
                } else {
                    Section {
                        if let waiting {
                            Text("Let this phone in on the page that opened. It shows the code \(waiting.userCode).")
                                .font(.footnote)
                            Link("Open the page again", destination: waiting.page)
                            Button("Cancel", role: .cancel) { self.waiting = nil }
                        } else {
                            Button("Sign in as on the website") { Task { await website() } }.disabled(busy)
                        }
                    } header: {
                        Text("With Google, GitHub or email")
                    } footer: {
                        Text("Opens the website, where you sign in as you do there and let this phone in.")
                    }
                    Section("With a code by mail") {
                        TextField("you@example.com", text: $email)
                            .textContentType(.emailAddress)
                            #if os(iOS)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                        if mailed {
                            TextField("The code that was mailed", text: $code)
                                .textContentType(.oneTimeCode)
                                .autocorrectionDisabled()
                            Button("Sign in") { Task { await finish() } }.disabled(busy || code.count < 8)
                        } else {
                            Button("Mail me a code") { Task { await mail() } }.disabled(busy || !email.contains("@"))
                        }
                    }
                    Section("Or with a key") {
                        SecureField("vk_…", text: $key).autocorrectionDisabled()
                        Button("Use this key") {
                            app.signIn(Credentials(service: Client.defaultService, token: key.trimmingCharacters(in: .whitespacesAndNewlines)))
                        }
                        .disabled(!key.hasPrefix("vk_"))
                    }
                }
            }
            .navigationTitle("Viridian")
        }
        .tint(Look.accent)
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

    public init(app: AppModel) {
        self.app = app
    }

    public var body: some View {
        if app.isSignedIn {
            ConversationList(app: app)
        } else {
            SignIn(app: app)
        }
    }
}
