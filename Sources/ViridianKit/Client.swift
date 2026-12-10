import Foundation

/// What the service said when it refused, in its own words.
public struct ServiceError: Error, Equatable, LocalizedError, Sendable {
    public var status: Int
    public var code: String
    public var message: String

    public var errorDescription: String? { message }

    /// The sign-in or key no longer lets anybody in: whoever holds it has to sign in again.
    public var isSignedOut: Bool { status == 401 }
}

public struct Org: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var role: String?
}

public struct User: Codable, Hashable, Sendable {
    public var id: String
    public var email: String
    public var name: String?
}

/// A sign-in that waits to be let in, as the service begins one (`POST /v1/auth/device/start`).
public struct Waiting: Codable, Equatable, Sendable {
    /// What the app asks with, and shows nobody.
    public var deviceCode: String
    /// What its user sees here and on the page, to know it is this phone they let in.
    public var userCode: String
    /// The page where they let it in, with the code filled in.
    public var page: URL
    /// Seconds between two askings, and how many seconds it can be let in for.
    public var interval: Double
    public var expiresIn: Double

    enum CodingKeys: String, CodingKey {
        case interval
        case deviceCode = "device_code"
        case userCode = "user_code"
        case page = "verification_uri_complete"
        case expiresIn = "expires_in"
    }
}

/// A job of the service's, as much of it as the pane shows.
public struct Job: Codable, Hashable, Identifiable, Sendable {
    public struct Spec: Codable, Hashable, Sendable {
        public var agents: Int?
        public var rounds: Int?
        public var model: String?
    }

    public var id: String
    public var state: String
    public var reason: String?
    public var waiting: Bool
    public var spec: Spec
    public var startScore: Double?
    public var bestScore: Double?
    public var improved: Bool
    public var roundsDone: Int

    enum CodingKeys: String, CodingKey {
        case id, state, reason, waiting, spec, improved
        case startScore = "start_score"
        case bestScore = "best_score"
        case roundsDone = "rounds_done"
    }

    public var isOver: Bool { state != "queued" && state != "running" }
}

public struct JobLine: Codable, Hashable, Sendable {
    public var n: Int
    public var message: String
}

/// A job's rounds as a graph is drawn of them: the score each began from, each agent's score, and whose
/// change was kept (`GET /v1/jobs/{id}/rounds`).
public struct JobRounds: Codable, Hashable, Sendable {
    public struct Agent: Codable, Hashable, Identifiable, Sendable {
        /// Its number in its round, from 1.
        public var agent: Int
        /// How it ended: `finished`, `budget_exhausted`, `harness_stopped`, `infra_error`.
        public var status: String
        public var changed: Bool
        public var diffLines: Int?
        /// How its eval went: `ok`, `failed`, `infra_error`. Nil where none was run.
        public var evalStatus: String?
        /// What its change scored. Nil where it has no score: its eval failed, or the platform did.
        public var score: Double?
        public var durationS: Double?
        public var calls: Int?

        public var id: Int { agent }

        enum CodingKeys: String, CodingKey {
            case agent, status, changed, score, calls
            case diffLines = "diff_lines"
            case evalStatus = "eval_status"
            case durationS = "duration_s"
        }
    }

    public struct Round: Codable, Hashable, Identifiable, Sendable {
        /// Its number, from 1.
        public var round: Int
        /// The score it began from.
        public var baseline: Double
        /// Whether an agent's change was kept, and the score the next round began from.
        public var promoted: Bool
        public var score: Double
        /// The agent whose change was kept, from 1.
        public var kept: Int?
        /// Nil for a round from before its agents were kept to be drawn.
        public var agents: [Agent]?

        public var id: Int { round }
    }

    public var jobId: String
    /// Which way is better: a higher score, or a lower one.
    public var maximize: Bool
    public var startScore: Double?
    public var rounds: [Round]

    enum CodingKeys: String, CodingKey {
        case maximize, rounds
        case jobId = "job_id"
        case startScore = "start_score"
    }
}

/// One agent of one round, as a person reads it: how it ended, what it changed, and a page of what it was
/// asked and said (`GET /v1/jobs/{id}/rounds/{round}/agents/{agent}`).
public struct AgentRead: Codable, Hashable, Sendable {
    public struct Tool: Codable, Hashable, Sendable {
        public var id: String
        public var name: String
        /// What it was called with, as the model wrote it: JSON, mostly.
        public var arguments: String
    }

    public struct Message: Codable, Hashable, Sendable {
        /// `system`, `user`, `assistant`, `tool`.
        public var role: String
        public var text: String
        public var thought: String?
        public var tools: [Tool]?
        /// Of a tool's answer: the call it answers.
        public var toolCallId: String?
        /// How many characters of it were left out, where it was long.
        public var cut: Int?

        enum CodingKeys: String, CodingKey {
            case role, text, thought, tools, cut
            case toolCallId = "tool_call_id"
        }
    }

    public var round: Int
    public var agent: Int
    public var maximize: Bool
    public var baseline: Double?
    public var kept: Bool
    public var status: String
    public var stopped: String?
    public var ranOut: String?
    public var changed: Bool
    public var diffLines: Int?
    public var evalStatus: String?
    public var score: Double?
    public var durationS: Double?
    /// What it changed, as a patch. Nil where it changed nothing, or none was kept.
    public var diff: String?
    public var diffCut: Bool
    /// Nil where nothing it said was kept.
    public var messages: [Message]?
    public var messagesTotal: Int
    /// How many messages to ask after for the page that follows. Nil on the last.
    public var next: Int?

    enum CodingKeys: String, CodingKey {
        case round, agent, maximize, baseline, kept, status, stopped, changed, score, diff, messages, next
        case ranOut = "ran_out"
        case diffLines = "diff_lines"
        case evalStatus = "eval_status"
        case durationS = "duration_s"
        case diffCut = "diff_cut"
        case messagesTotal = "messages_total"
    }
}

/// Who the app is to the service: a key of an org's, or somebody's sign-in with the org they act in.
public struct Credentials: Codable, Equatable, Sendable {
    public var service: URL
    public var token: String
    /// The org a sign-in acts in. A key is its org's, and names none.
    public var org: String?
    public var email: String?

    public init(service: URL, token: String, org: String? = nil, email: String? = nil) {
        self.service = service
        self.token = token
        self.org = org
        self.email = email
    }

    public var isKey: Bool { token.hasPrefix("vk_") }
}

/// The service over HTTP, as the app asks it. Each call is one request; nothing is kept here but who asks.
public struct Client: Sendable {
    public static let defaultService = URL(string: "https://api.viridianresear.ch")!

    public var credentials: Credentials?
    public var service: URL
    private let session: URLSession

    public init(service: URL = Client.defaultService, credentials: Credentials? = nil, session: URLSession? = nil) {
        self.service = credentials?.service ?? service
        self.credentials = credentials
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            // A question for a conversation's next events is held by the service for half a minute at most.
            configuration.timeoutIntervalForRequest = 75
            configuration.waitsForConnectivity = true
            self.session = URLSession(configuration: configuration)
        }
    }

    // What every request goes through.

    func request(_ method: String, _ path: String, query: [String: String] = [:], body: [String: JSONValue]? = nil)
        async throws -> Data
    {
        var parts = URLComponents(url: service.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty {
            parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        var request = URLRequest(url: parts.url!)
        request.httpMethod = method
        if let credentials {
            request.setValue("Bearer \(credentials.token)", forHTTPHeaderField: "Authorization")
            if let org = credentials.org, !credentials.isKey {
                request.setValue(org, forHTTPHeaderField: "Viridian-Org")
            }
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        } else if method != "GET" {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data("{}".utf8)
        }
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Self.refusal(status, data) }
        return data
    }

    static func refusal(_ status: Int, _ data: Data) -> ServiceError {
        struct Said: Decodable {
            struct Inner: Decodable {
                var code: String?
                var message: String?
            }
            var error: Inner
        }
        if let said = try? JSONDecoder().decode(Said.self, from: data) {
            return ServiceError(
                status: status, code: said.error.code ?? "error", message: said.error.message ?? "The service refused.")
        }
        return ServiceError(status: status, code: "error", message: "The service answered \(status).")
    }

    func decoded<Answer: Decodable>(_ type: Answer.Type, _ data: Data) throws -> Answer {
        try JSONDecoder().decode(type, from: data)
    }

    // Signing in with a code that is mailed.

    public func mailCode(to email: String) async throws {
        _ = try await request("POST", "v1/auth/email/start", body: ["email": .string(email)])
    }

    /// The sign-in a mailed code gives, and the orgs its user belongs to.
    public func signIn(email: String, code: String, device: String) async throws -> (token: String, user: User) {
        struct Answer: Decodable {
            var token: String
            var user: User
        }
        let body: [String: JSONValue] = [
            "email": .string(email), "code": .string(code), "kind": .string("cli"), "label": .string(device),
        ]
        let answer = try decoded(Answer.self, try await request("POST", "v1/auth/email/verify", body: body))
        return (answer.token, answer.user)
    }

    // Signing in where its user is signed in already: on the website, with whatever they sign in with there.

    /// The app's asking to be let in, once it has begun: its own code to ask with, the code its user is
    /// shown, the page where they let it in, and how often and how long to ask.
    public func deviceStart(label: String) async throws -> Waiting {
        try decoded(Waiting.self, try await request("POST", "v1/auth/device/start", body: ["label": .string(label)]))
    }

    /// The sign-in, once its user has let the app in. Nil while nobody has yet.
    public func deviceToken(_ waiting: Waiting) async throws -> (token: String, user: User)? {
        struct Answer: Decodable {
            var token: String
            var user: User
        }
        do {
            let body: [String: JSONValue] = ["device_code": .string(waiting.deviceCode)]
            let answer = try decoded(Answer.self, try await request("POST", "v1/auth/device/token", body: body))
            return (answer.token, answer.user)
        } catch let refused as ServiceError where refused.code == "authorization_pending" {
            return nil
        }
    }

    public func me() async throws -> (user: User, orgs: [Org]) {
        struct Answer: Decodable {
            var user: User
            var orgs: [Org]
        }
        let answer = try decoded(Answer.self, try await request("GET", "v1/me"))
        return (answer.user, answer.orgs)
    }

    // Conversations.

    public func conversations() async throws -> [Conversation] {
        struct Answer: Decodable { var conversations: [Conversation] }
        return try decoded(Answer.self, try await request("GET", "v1/conversations")).conversations
    }

    public func begin(title: String = "") async throws -> Conversation {
        struct Answer: Decodable { var conversation: Conversation }
        let body: [String: JSONValue] = title.isEmpty ? [:] : ["title": .string(title)]
        return try decoded(Answer.self, try await request("POST", "v1/conversations", body: body)).conversation
    }

    public func say(_ text: String, to conversation: String) async throws {
        _ = try await request("POST", "v1/conversations/\(conversation)/say", body: ["text": .string(text)])
    }

    public func stop(_ conversation: String) async throws {
        _ = try await request("POST", "v1/conversations/\(conversation)/stop")
    }

    public func close(_ conversation: String) async throws {
        _ = try await request("DELETE", "v1/conversations/\(conversation)")
    }

    /// A conversation's events after place `after`, waited for up to `wait` seconds, and how it stands.
    public func events(of conversation: String, after: Int, wait: Double) async throws
        -> (events: [Event], conversation: Conversation)
    {
        struct Answer: Decodable {
            var events: [Event]
            var conversation: Conversation
        }
        let query = ["after": String(after), "wait": String(Int(wait))]
        let data = try await request("GET", "v1/conversations/\(conversation)/events", query: query)
        let answer = try decoded(Answer.self, data)
        return (answer.events, answer.conversation)
    }

    // Jobs, for the pane.

    public func job(_ id: String) async throws -> Job {
        struct Answer: Decodable { var job: Job }
        return try decoded(Answer.self, try await request("GET", "v1/jobs/\(id)")).job
    }

    public func lines(of job: String, after: Int) async throws -> [JobLine] {
        struct Answer: Decodable { var events: [JobLine] }
        let data = try await request("GET", "v1/jobs/\(job)/events", query: ["after": String(after)])
        return try decoded(Answer.self, data).events
    }

    public func rounds(of job: String) async throws -> JobRounds {
        try decoded(JobRounds.self, try await request("GET", "v1/jobs/\(job)/rounds"))
    }

    /// One agent of one round, with the messages after the first `after` of what it was asked and said.
    public func agent(_ agent: Int, round: Int, of job: String, after: Int = 0) async throws -> AgentRead {
        let path = "v1/jobs/\(job)/rounds/\(round)/agents/\(agent)"
        return try decoded(AgentRead.self, try await request("GET", path, query: ["after": String(after)]))
    }
}
