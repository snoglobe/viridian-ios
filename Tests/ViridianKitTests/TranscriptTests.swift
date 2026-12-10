import Foundation
import Testing

@testable import ViridianKit

/// Events as the service sends them: JSON, decoded as the app decodes it.
func events(_ json: String) throws -> [Event] {
    try JSONDecoder().decode([Event].self, from: Data(json.utf8))
}

@Test func aTurnIsWhatWasSaidWhatTheAgentSaidAndEachThingItDid() throws {
    var transcript = Transcript()
    transcript.apply(try events("""
        [{"seq": 1, "at": 10, "kind": "said", "n": 1, "what": "prompt", "text": "Write a note."},
         {"seq": 2, "at": 11, "kind": "machine", "state": "awake", "again": false},
         {"seq": 3, "at": 11, "kind": "turn", "state": "began", "n": 1},
         {"seq": 4, "at": 12, "kind": "text", "id": "m1", "text": "I will write "},
         {"seq": 5, "at": 12, "kind": "text", "id": "m1", "text": "a note."},
         {"seq": 6, "at": 12, "kind": "tool", "id": "t1", "name": "shell", "title": "Running", "what": "execute",
          "status": "pending", "input": {"action": "run", "command": "wc -c note.txt"}},
         {"seq": 7, "at": 13, "kind": "tool", "id": "t1", "status": "in_progress", "output": "  21 note"}]
        """))
    #expect(transcript.working && transcript.machine == "awake" && transcript.seq == 7)
    #expect(transcript.items.map(\.id) == ["said-1", "message-m1", "tool-t1"])
    guard case .message(let message) = transcript.items[1], case .tool(let call) = transcript.items[2] else {
        Issue.record("the second thing is what the agent said, and the third what it did")
        return
    }
    // A message is one, however many pieces it came in. A tool call says what it is in one line.
    #expect(message.text == "I will write a note." && !message.isThought)
    #expect(call.headline == "wc -c note.txt" && call.isRunning && call.output == "  21 note")
    #expect(transcript.doing?.id == "t1")

    transcript.apply(try events("""
        [{"seq": 8, "at": 14, "kind": "tool", "id": "t1", "status": "completed", "output": "  21 note.txt", "exit_code": 0},
         {"seq": 9, "at": 14, "kind": "context", "used": 1200, "size": 100000},
         {"seq": 10, "at": 15, "kind": "turn", "state": "ended", "n": 1, "stop": "end_turn"},
         {"seq": 11, "at": 15, "kind": "had", "n": 1}]
        """))
    guard case .tool(let done) = transcript.items[2], case .said(let said) = transcript.items[0] else {
        Issue.record("the same three things, laid over")
        return
    }
    #expect(!transcript.working && transcript.doing == nil && transcript.items.count == 3)
    #expect(done.status == "completed" && done.exitCode == 0 && done.output == "  21 note.txt")
    #expect(done.name == "shell" && done.headline == "wc -c note.txt")
    #expect(said.had && said.text == "Write a note.")
    #expect(transcript.contextUsed == 1200 && transcript.contextSize == 100000)
}

@Test func whatWasReadBeforeChangesNothingWhenItIsReadAgain() throws {
    let first = try events("""
        [{"seq": 1, "at": 1, "kind": "said", "n": 1, "what": "prompt", "text": "Hello."},
         {"seq": 2, "at": 2, "kind": "text", "id": "m1", "text": "Hello "},
         {"seq": 3, "at": 2, "kind": "text", "id": "m1", "text": "back."}]
        """)
    var transcript = Transcript()
    transcript.apply(first)
    let once = transcript
    transcript.apply(first)
    transcript.apply(Array(first.suffix(1)))
    #expect(transcript == once)
}

@Test func aStopAFailureASleepAndAClosingAreSaidInSoManyWords() throws {
    var transcript = Transcript()
    transcript.apply(try events("""
        [{"seq": 1, "at": 1, "kind": "said", "n": 1, "what": "prompt", "text": "Do it."},
         {"seq": 2, "at": 1, "kind": "machine", "state": "awake", "again": true},
         {"seq": 3, "at": 2, "kind": "turn", "state": "began", "n": 1},
         {"seq": 4, "at": 2, "kind": "tool", "id": "t1", "name": "shell", "what": "execute", "status": "in_progress",
          "input": {"command": "sleep 600"}},
         {"seq": 5, "at": 3, "kind": "said", "n": 2, "what": "stop"},
         {"seq": 6, "at": 4, "kind": "turn", "state": "ended", "n": 1, "stop": "cancelled"},
         {"seq": 7, "at": 4, "kind": "had", "n": 2}]
        """))
    let notes = transcript.items.compactMap { item -> String? in
        if case .note(let note) = item { return note.text }
        return nil
    }
    // Only what its owner has to know is noted: not that the machine woke, and not that they pressed Stop.
    #expect(notes == ["Stopped"])
    // What was under way when the turn was stopped is not shown as still going.
    #expect(transcript.toolCalls.first?.status == "failed" && transcript.doing == nil)

    transcript.apply(try events("""
        [{"seq": 8, "at": 5, "kind": "said", "n": 3, "what": "prompt", "text": "Again."},
         {"seq": 9, "at": 5, "kind": "turn", "state": "began", "n": 3},
         {"seq": 10, "at": 6, "kind": "turn", "state": "ended", "n": 3, "stop": "error", "error": "the model did not answer"},
         {"seq": 11, "at": 7, "kind": "machine", "state": "lost", "why": "its machine was taken"},
         {"seq": 12, "at": 8, "kind": "machine", "state": "asleep"},
         {"seq": 13, "at": 9, "kind": "closed"}]
        """))
    let problems = transcript.items.compactMap { item -> String? in
        if case .note(let note) = item, note.isProblem { return note.text }
        return nil
    }
    #expect(problems == ["Error: the model did not answer", "Machine stopped unexpectedly. Send a message to restart it."])
    #expect(transcript.closed && !transcript.working && transcript.machine == "asleep")
}

@Test func aJobTheAgentSentInIsKnownByItsIDAndTheAgentsTitleIsTheConversations() throws {
    var transcript = Transcript()
    transcript.apply(try events("""
        [{"seq": 1, "at": 1, "kind": "tool", "id": "m0", "name": "mcp_viridian_submit_job", "title": "submit_job",
          "what": "other", "status": "pending", "server": "viridian", "tool": "submit_job",
          "input": {"repo": "/work/parser", "rounds": 3, "agents": 4}},
         {"seq": 2, "at": 2, "kind": "tool", "id": "m0", "status": "completed",
          "output": "{\\"server\\":\\"viridian\\",\\"result\\":{\\"content\\":[{\\"type\\":\\"text\\",\\"text\\":\\"{\\\\\\"id\\\\\\": \\\\\\"job_d66b3f0a1c2e4f5a6b7\\\\\\", \\\\\\"state\\\\\\": \\\\\\"queued\\\\\\"}\\"}]}}"},
         {"seq": 3, "at": 3, "kind": "tool", "id": "m1", "name": "mcp_viridian_job_status", "status": "completed",
          "server": "viridian", "tool": "job_status", "output": "job_d66b3f0a1c2e4f5a6b7 is running"},
         {"seq": 4, "at": 4, "kind": "title", "title": "Speed up the parser"},
         {"seq": 5, "at": 5, "kind": "title", "title": "A later title"},
         {"seq": 6, "at": 6, "kind": "plan", "entries": [{"text": "Clone", "status": "completed"}, {"text": "Send it in", "status": "pending"}]}]
        """))
    // Only what was sent in from here is followed, and once. Looking at a job is not sending it in.
    #expect(transcript.jobs == ["job_d66b3f0a1c2e4f5a6b7"])
    #expect(transcript.toolCalls.first?.headline == "viridian: submit_job")
    #expect(transcript.title == "Speed up the parser")
    #expect(transcript.plan.map(\.text) == ["Clone", "Send it in"])
}

@Test func aRefusalIsReadInTheServicesOwnWords() {
    let said = Data(#"{"error": {"code": "not_enabled", "message": "conversations are not switched on for this account"}}"#.utf8)
    let refusal = Client.refusal(403, said)
    #expect(refusal.code == "not_enabled" && refusal.message.hasPrefix("conversations are not") && !refusal.isSignedOut)
    #expect(Client.refusal(401, Data("nothing".utf8)).isSignedOut)
}

@Test func whatAConversationUsedIsAddedUpAndSaidAsMoney() throws {
    var transcript = Transcript()
    // Nothing said what it came to: nothing is shown, and that is not the same as nothing owed.
    transcript.apply(try events("""
        [{"seq": 1, "at": 10, "kind": "used", "u": 5, "prompt_tokens": 900, "cached_prompt_tokens": 0,
          "sampled_tokens": 40, "machine_s": 12.5}]
        """))
    #expect(transcript.cost == nil && transcript.machineSeconds == 12.5)
    transcript.apply(try events("""
        [{"seq": 2, "at": 11, "kind": "used", "u": 6, "prompt_tokens": 1988, "cached_prompt_tokens": 1200,
          "sampled_tokens": 77, "machine_s": 30, "amount_micros": 1250},
         {"seq": 3, "at": 12, "kind": "used", "u": 7, "prompt_tokens": 0, "cached_prompt_tokens": 0,
          "sampled_tokens": 0, "machine_s": 900, "amount_micros": 25000}]
        """))
    #expect(transcript.costMicros == 26250 && transcript.cost == "$0.0263" && transcript.machineSeconds == 942.5)
    transcript.apply(try events("""
        [{"seq": 4, "at": 13, "kind": "used", "u": 8, "machine_s": 1, "amount_micros": 2000000}]
        """))
    #expect(transcript.cost == "$2.03" && transcript.items.isEmpty)
    // Just under a dollar is a dollar, and not ten thousand ten-thousandths.
    transcript = Transcript()
    transcript.apply(try events(#"[{"seq": 1, "at": 1, "kind": "used", "u": 1, "amount_micros": 999960}]"#))
    #expect(transcript.cost == "$1.00")
}

@Test func whatWasSaidToAMachineThatCouldNotBeStartedIsSaidNotToHaveBeenDealtWith() throws {
    var transcript = Transcript()
    transcript.apply(try events("""
        [{"seq": 1, "at": 10, "kind": "said", "n": 1, "what": "prompt", "text": "Write a note."},
         {"seq": 2, "at": 11, "kind": "machine", "state": "lost", "why": "the harness opened no session"},
         {"seq": 3, "at": 12, "kind": "machine", "state": "asleep"},
         {"seq": 4, "at": 40, "kind": "machine", "state": "lost", "why": "the harness opened no session"},
         {"seq": 5, "at": 40, "kind": "had", "n": 1, "failed": true, "why": "the harness opened no session"},
         {"seq": 6, "at": 41, "kind": "machine", "state": "asleep"}]
        """))
    #expect(!transcript.working && transcript.machine == "asleep")
    guard case .said(let said) = transcript.items[0], case .note(let last) = transcript.items.last else {
        Issue.record("what was said comes first, and a note that it was not dealt with last")
        return
    }
    #expect(said.had && last.isProblem && last.text == "Couldn't start the machine. Send your message again.")
}

@Test func aSignInThatWaitsToBeLetInIsReadAsTheServiceBeginsIt() throws {
    let begun = try JSONDecoder().decode(Waiting.self, from: Data("""
        {"device_code": "dev_secret", "user_code": "ABCD-EFGH", "expires_in": 600, "interval": 2,
         "verification_uri": "https://api.viridianresear.ch/device",
         "verification_uri_complete": "https://api.viridianresear.ch/device?user_code=ABCD-EFGH"}
        """.utf8))
    #expect(begun.userCode == "ABCD-EFGH" && begun.deviceCode == "dev_secret" && begun.interval == 2)
    #expect(begun.page.absoluteString == "https://api.viridianresear.ch/device?user_code=ABCD-EFGH")
    // While nobody has let it in, the service refuses by a name the app goes on asking at.
    let pending = Client.refusal(400, Data(#"{"error": {"code": "authorization_pending", "message": "Ask again."}}"#.utf8))
    #expect(pending.code == "authorization_pending" && pending.status == 400)
}

@Test func aTurnTheServiceStoppedForWantOfCreditSaysSo() throws {
    var transcript = Transcript()
    transcript.apply(try events("""
        [{"seq": 1, "at": 10, "kind": "said", "n": 1, "what": "prompt", "text": "Work for a long while."},
         {"seq": 2, "at": 11, "kind": "machine", "state": "awake", "again": false},
         {"seq": 3, "at": 11, "kind": "turn", "state": "began", "n": 1},
         {"seq": 4, "at": 600, "kind": "used", "u": 9, "machine_s": 600, "during": true, "amount_micros": 25000},
         {"seq": 5, "at": 600, "kind": "said", "n": 2, "what": "stop", "why": "no_credit"},
         {"seq": 6, "at": 601, "kind": "turn", "state": "ended", "n": 1, "stop": "cancelled"},
         {"seq": 7, "at": 601, "kind": "had", "n": 2}]
        """))
    let notes = transcript.items.compactMap { item -> Transcript.Note? in
        if case .note(let note) = item { return note }
        return nil
    }
    #expect(!transcript.working && transcript.cost == "$0.0250")
    #expect(notes.contains { $0.isProblem && $0.text.hasPrefix("Out of credit.") })
}
