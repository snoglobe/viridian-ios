import Foundation
import Observation
import Security

/// Where the app keeps who it is to the service: the system's keychain, and nowhere else.
public enum Keychain {
    private static let service = "ch.viridianresear.app"
    private static let account = "credentials"

    public static func load() -> Credentials? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var found: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(Credentials.self, from: data)
    }

    public static func save(_ credentials: Credentials?) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        guard let credentials, let data = try? JSONEncoder().encode(credentials) else { return }
        var added = query
        added[kSecValueData as String] = data
        added[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(added as CFDictionary, nil)
    }
}

/// The app as a whole: who is signed in, and their conversations.
@MainActor
@Observable
public final class AppModel {
    public private(set) var credentials: Credentials?
    public private(set) var conversations: [Conversation] = []
    public private(set) var loading = false
    /// What went wrong last, in the service's own words, until something goes right.
    public var problem: String?
    /// The conversation that is open, if one is: by its id.
    public var opened: Conversation.ID?
    /// Whether what is signed in with is kept between launches. Off for looking at the app with made-up data.
    private let remembers: Bool
    /// Whether the conversations are made up: then no service is asked anything.
    private let madeUp: Bool
    private var open: [String: ConversationModel] = [:]

    public init(credentials: Credentials? = nil, remembers: Bool = true) {
        self.remembers = remembers
        self.madeUp = false
        self.credentials = credentials ?? (remembers ? Keychain.load() : nil)
    }

    /// For looking at the app with made-up data: signed in as nobody, with these conversations, each as its
    /// model has it, and no service asked anything.
    public init(demo conversations: [Conversation], models: [ConversationModel]) {
        self.remembers = false
        self.madeUp = true
        self.credentials = Credentials(service: Client.defaultService, token: "made-up")
        self.conversations = conversations
        self.open = Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
    }

    /// Whether a conversation's agent is at work just now, as far as the app knows: it does of one it has open.
    public func isWorking(_ conversation: Conversation) -> Bool {
        open[conversation.id]?.transcript.working ?? false
    }

    /// What a conversation is called now: as its agent has named it since, where it is open here.
    public func title(of conversation: Conversation) -> String {
        if let model = open[conversation.id] { return model.title }
        return conversation.title.isEmpty ? "New Conversation" : conversation.title
    }

    public var client: Client { Client(credentials: credentials) }
    public var isSignedIn: Bool { credentials != nil }

    public func signIn(_ credentials: Credentials) {
        self.credentials = credentials
        if remembers { Keychain.save(credentials) }
        problem = nil
    }

    public func signOut() {
        credentials = nil
        conversations = []
        opened = nil
        open.values.forEach { $0.stopFollowing() }
        open = [:]
        if remembers { Keychain.save(nil) }
    }

    /// The conversation's own model: one for each, kept for as long as the app runs.
    public func model(for conversation: Conversation) -> ConversationModel {
        if let found = open[conversation.id] { return found }
        let made = ConversationModel(conversation: conversation, client: client) { [weak self] refusal in
            self?.refused(refusal)
        }
        open[conversation.id] = made
        return made
    }

    func refused(_ error: Error) {
        if let refusal = error as? ServiceError, refusal.isSignedOut {
            signOut()
            problem = "You were signed out. Sign in again."
        } else if !(error is CancellationError), (error as? URLError)?.code != .cancelled {
            problem = error.localizedDescription
        }
    }

    public func refresh() async {
        guard isSignedIn, !madeUp else { return }
        loading = true
        defer { loading = false }
        do {
            conversations = try await client.conversations()
            problem = nil
        } catch {
            refused(error)
        }
    }

    /// Begin a conversation, with what is said first if anything is.
    public func begin(saying first: String = "") async -> Conversation? {
        guard !madeUp else { return nil }
        do {
            let made = try await client.begin()
            conversations.insert(made, at: 0)
            if !first.isEmpty { await model(for: made).say(first) }
            return made
        } catch {
            refused(error)
            return nil
        }
    }

    /// Begin a conversation and open it: what the buttons that say "New Conversation" do.
    public func beginAndOpen() {
        Task {
            if let made = await begin() { opened = made.id }
        }
    }

    public func close(_ conversation: Conversation) async {
        guard !madeUp else { return }
        do {
            try await client.close(conversation.id)
            open[conversation.id]?.stopFollowing()
            await refresh()
        } catch {
            refused(error)
        }
    }
}

/// One agent of one round of a job, as it is read: how it ended and what it changed, and what it was asked
/// and said, which comes a page at a time.
@MainActor
@Observable
public final class AgentReading: Identifiable {
    public let pick: AgentPick
    public private(set) var about: AgentRead?
    public private(set) var messages: [AgentRead.Message] = []
    /// Why there is nothing to read, where the service said so.
    public private(set) var problem: String?
    private var next: Int?
    private var asking = false
    private let client: Client?

    init(pick: AgentPick, client: Client) {
        self.pick = pick
        self.client = client
    }

    /// Made up: all of it is there, and no service is asked.
    init(pick: AgentPick, madeUp: AgentRead) {
        self.pick = pick
        self.client = nil
        self.about = madeUp
        self.messages = madeUp.messages ?? []
    }

    public nonisolated var id: String { pick.id }

    /// Whether there is more of what it said than has been read.
    public var hasMore: Bool { about != nil && next != nil }

    /// Read it, once: asked again, it is there already.
    public func load() async {
        guard about == nil, !asking, let client else { return }
        asking = true
        defer { asking = false }
        do {
            let read = try await client.agent(pick.agent, round: pick.round, of: pick.job)
            about = read
            messages = read.messages ?? []
            next = read.next
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }

    /// The page after what has been read.
    public func more() async {
        guard let after = next, !asking, let client else { return }
        asking = true
        defer { asking = false }
        do {
            let read = try await client.agent(pick.agent, round: pick.round, of: pick.job, after: after)
            messages += read.messages ?? []
            next = read.next
        } catch {
            // Left as it is: scrolled to again, it is asked for again.
        }
    }
}

/// One conversation as the app has it open: what its events come to, and the jobs it sent in.
@MainActor
@Observable
public final class ConversationModel: Identifiable {
    public let id: String
    public private(set) var conversation: Conversation
    public private(set) var transcript = Transcript()
    public private(set) var jobs: [String: Job] = [:]
    public private(set) var lastLine: [String: String] = [:]
    /// Each job's rounds as its graph is drawn of them.
    public private(set) var rounds: [String: JobRounds] = [:]
    /// The dot of a job's graph that was chosen, while its agent is read.
    public var reading: AgentPick?
    private var readings: [String: AgentReading] = [:]
    /// The jobs that are over and whose rounds have been asked for since: they are not asked for again.
    private var settled: Set<String> = []
    /// What was said and is on its way to the service.
    public private(set) var sending = false
    public var draft = ""

    private let client: Client
    private let refused: (Error) -> Void
    /// Whether it is made up: then no service is asked anything.
    private var madeUp = false
    private var following: Task<Void, Never>?
    private var watching: Task<Void, Never>?

    public init(conversation: Conversation, client: Client, refused: @escaping (Error) -> Void = { _ in }) {
        self.id = conversation.id
        self.conversation = conversation
        self.client = client
        self.refused = refused
    }

    /// For looking at the app with made-up data: a conversation that is what these events come to.
    public convenience init(
        demo events: [Event], jobs: [Job] = [], lines: [String: String] = [:], about: Conversation? = nil,
        rounds: [JobRounds] = [], agents: [AgentPick: AgentRead] = [:]
    ) {
        let about = about ?? Conversation(
            id: "cnv_demo", title: "", state: "open", machine: "awake", said: 0, had: 0, events: events.count,
            createdAt: 0, updatedAt: 0)
        self.init(conversation: about, client: Client())
        self.madeUp = true
        transcript.apply(events)
        self.jobs = Dictionary(uniqueKeysWithValues: jobs.map { ($0.id, $0) })
        self.lastLine = lines
        self.rounds = Dictionary(uniqueKeysWithValues: rounds.map { ($0.jobId, $0) })
        for (pick, read) in agents {
            readings[pick.id] = AgentReading(pick: pick, madeUp: read)
        }
    }

    /// One agent of one of its jobs, to be read. The same one each time it is asked for, so what was read
    /// of it is not asked of the service again.
    public func reading(of pick: AgentPick) -> AgentReading {
        if let have = readings[pick.id] { return have }
        let made = AgentReading(pick: pick, client: client)
        readings[pick.id] = made
        return made
    }

    public var title: String {
        if !transcript.title.isEmpty { return transcript.title }
        return conversation.title.isEmpty ? "New Conversation" : conversation.title
    }

    public var canSay: Bool { conversation.isOpen && !transcript.closed }

    /// Read the conversation's events for as long as it is on screen: asked for, held by the service until
    /// there are more, applied, asked for again.
    public func follow() {
        guard following == nil, !madeUp else { return }
        following = Task { [weak self] in
            var wait = 1.0
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    let read = try await self.client.events(of: self.id, after: self.transcript.seq, wait: 25)
                    self.transcript.apply(read.events)
                    self.conversation = read.conversation
                    self.watchJobs()
                    wait = 1.0
                    if !read.conversation.isOpen && read.events.isEmpty {
                        // Closed, and all of it read: nothing more will come.
                        return
                    }
                } catch {
                    if Task.isCancelled { return }
                    self.refused(error)
                    try? await Task.sleep(for: .seconds(wait))
                    wait = min(wait * 2, 20)
                }
            }
        }
    }

    public func stopFollowing() {
        following?.cancel()
        following = nil
        watching?.cancel()
        watching = nil
    }

    public func say(_ text: String) async {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, !sending else { return }
        sending = true
        defer { sending = false }
        do {
            try await client.say(words, to: id)
            if draft == text { draft = "" }
            follow()
        } catch {
            refused(error)
        }
    }

    public func stop() async {
        do {
            try await client.stop(id)
        } catch {
            refused(error)
        }
    }

    /// Ask after the jobs the agent sent in from here, every few seconds, for as long as one is not over.
    private func watchJobs() {
        guard watching == nil, !transcript.jobs.isEmpty else { return }
        watching = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                var anyOpen = false
                for job in self.transcript.jobs {
                    if self.settled.contains(job) { continue }
                    let wasOver = self.jobs[job]?.isOver == true
                    if !wasOver {
                        if let now = try? await self.client.job(job) {
                            self.jobs[job] = now
                            anyOpen = anyOpen || !now.isOver
                        }
                        if let lines = try? await self.client.lines(of: job, after: 0), let last = lines.last {
                            self.lastLine[job] = last.message
                        }
                    }
                    guard let now = self.jobs[job] else { continue }
                    // Its rounds, for its graph: asked for when a round has ended since, and once more
                    // when the job is over. The service has a round's agents by the time it says the
                    // round is over, so nothing is asked for twice to get them.
                    if now.isOver || self.rounds[job]?.rounds.count != now.roundsDone {
                        if let rounds = try? await self.client.rounds(of: job) { self.rounds[job] = rounds }
                    }
                    if now.isOver { self.settled.insert(job) }
                }
                if !anyOpen {
                    self.watching = nil
                    return
                }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }
}
