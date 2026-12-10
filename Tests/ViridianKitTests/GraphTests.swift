import CoreGraphics
import Foundation
import Testing

@testable import ViridianKit

/// A job's rounds as the service gives them, from JSON as it writes it.
private func rounds(_ json: String) throws -> JobRounds {
    try JSONDecoder().decode(JobRounds.self, from: Data(json.utf8))
}

private let two = #"""
{"job_id": "job_1", "maximize": true, "start_score": 10.0, "rounds": [
  {"round": 1, "baseline": 10.0, "promoted": true, "score": 14.0, "kept": 2, "agents": [
    {"agent": 1, "status": "finished", "changed": true, "diff_lines": 3, "eval_status": "ok", "score": 12.0},
    {"agent": 2, "status": "finished", "changed": true, "diff_lines": 5, "eval_status": "ok", "score": 14.0},
    {"agent": 3, "status": "finished", "changed": false, "diff_lines": null, "eval_status": "ok", "score": 10.0},
    {"agent": 4, "status": "finished", "changed": true, "diff_lines": 9, "eval_status": "failed", "score": null}]},
  {"round": 2, "baseline": 14.0, "promoted": false, "score": 14.0, "kept": null, "agents": [
    {"agent": 1, "status": "finished", "changed": true, "diff_lines": 1, "eval_status": "ok", "score": -400.0},
    {"agent": 2, "status": "finished", "changed": false, "diff_lines": null, "eval_status": "ok", "score": 14.0}]}]}
"""#

@Test func aJobsRoundsAreLaidOutWithBetterUpAndWhatWasKeptAsOneLine() throws {
    let job = try rounds(two)
    let plan = GraphPlan(start: 10, rounds: job.rounds, maximize: true, underWay: true)

    // A column for the code sent in, one for each round that is over, and one for the round under way.
    #expect(plan.rounds == [1, 2] && plan.columns == 3 && plan.underWay)
    // What was kept: from what the first round began with, up to what it promoted, and level from there.
    #expect(plan.levels.map(\.score) == [10, 14, 14] && plan.levels.map(\.column) == [0, 1, 2])
    // The lowest of it a third of the way up, with room under it; the best there is at the top.
    #expect(abs(plan.levels[0].y - 1.0 / 3) < 1e-9 && abs(plan.levels[1].y - 1) < 1e-9)

    let dots = Dictionary(uniqueKeysWithValues: plan.dots.map { ($0.id, $0) })
    #expect(plan.dots.count == 6)
    // Each agent's version at its score, in its round's column: half-way between the two for one half-way.
    #expect(dots["1-1"]?.x == 1 && abs((dots["1-1"]?.y ?? 0) - 2.0 / 3) < 1e-9)
    #expect(dots["1-2"]?.kept == true && dots["1-2"]?.y == plan.levels[1].y && dots["1-1"]?.kept == false)
    // One that changed nothing is where its round began.
    #expect(dots["1-3"]?.y == plan.levels[0].y && dots["1-3"]?.off == false)
    // One with no score, and one that scored far worse than is drawn, are at the floor, and marked.
    #expect(dots["1-4"]?.off == true && dots["1-4"]?.y == 0 && dots["1-4"]?.score == nil)
    #expect(dots["2-1"]?.off == true && dots["2-1"]?.y == 0 && dots["2-1"]?.score == -400)
    // Nothing was kept of a round that promoted nothing.
    #expect(plan.dots.filter(\.kept).map(\.id) == ["1-2"])
}

@Test func whereLowerIsBetterTheBetterScoreIsStillUp() throws {
    let job = try rounds(#"""
    {"job_id": "job_1", "maximize": false, "start_score": 8.0, "rounds": [
      {"round": 1, "baseline": 8.0, "promoted": true, "score": 6.0, "kept": 1, "agents": [
        {"agent": 1, "status": "finished", "changed": true, "eval_status": "ok", "score": 6.0},
        {"agent": 2, "status": "finished", "changed": true, "eval_status": "ok", "score": 9.0}]}]}
    """#)
    let plan = GraphPlan(start: 8, rounds: job.rounds, maximize: false, underWay: false)
    #expect(plan.levels[1].y > plan.levels[0].y)
    #expect(plan.dots[0].y == 1 && plan.dots[1].y < plan.levels[0].y && !plan.dots[1].off)
}

@Test func aJobWithNoRoundOverIsItsStartingScoreAndOneWithNoScoreIsNothing() {
    let measured = GraphPlan(start: 5, rounds: [], maximize: true, underWay: true)
    #expect(measured.levels.map(\.score) == [5] && measured.columns == 1 && measured.dots.isEmpty)
    let nothing = GraphPlan(start: nil, rounds: [], maximize: true, underWay: true)
    #expect(nothing.levels.isEmpty && nothing.columns == 0 && !nothing.underWay)
    // Drawn all the same, wherever it is asked to be.
    #expect(nothing.point(x: 0, y: 0.5, in: CGSize(width: 300, height: 200)).x == 150)
}

@Test func aTouchGoesToTheNearestDotAndToTheOneThatWasKeptWhereTheyLieOnOneAnother() throws {
    let job = try rounds(#"""
    {"job_id": "job_1", "maximize": true, "start_score": 10.0, "rounds": [
      {"round": 1, "baseline": 10.0, "promoted": true, "score": 14.0, "kept": 3, "agents": [
        {"agent": 1, "status": "finished", "changed": true, "eval_status": "ok", "score": 12.0},
        {"agent": 2, "status": "finished", "changed": true, "eval_status": "ok", "score": 14.0},
        {"agent": 3, "status": "finished", "changed": true, "eval_status": "ok", "score": 14.0}]}]}
    """#)
    let plan = GraphPlan(start: 10, rounds: job.rounds, maximize: true, underWay: false)
    let size = CGSize(width: 320, height: 220)
    let low = plan.point(of: plan.dots[0], in: size)
    // A finger is not a point: a touch beside a dot is that dot's.
    #expect(plan.nearest(to: CGPoint(x: low.x - 14, y: low.y + 10), in: size)?.id == "1-1")
    // Two dots at one score lie on one another: the touch is the kept one's, and the other is reached from there.
    #expect(plan.nearest(to: plan.point(of: plan.dots[1], in: size), in: size)?.id == "1-3")
    // Far from every dot, a touch is nobody's.
    #expect(plan.nearest(to: CGPoint(x: 40, y: 20), in: size) == nil)
    // In a drawing as wide as the plan needs, no two columns are nearer than the narrowest.
    #expect(plan.needed >= GraphPlan.inset.leading + GraphPlan.inset.trailing + GraphPlan.narrowest)
}

@Test func aPatchIsReadAsItsFilesAndTheirLines() {
    let text = """
    diff --git a/parser/lexer.py b/parser/lexer.py
    index 3f1c2aa..9b7d410 100644
    --- a/parser/lexer.py
    +++ b/parser/lexer.py
    @@ -1,4 +1,4 @@ class Lexer:
     def tokenize(self, text):
    -    position = 0
    +    scan = self.master.scanner(text).match
    +++ not a header: a line that was added, and begins with two plus signs
     
         return tokens
    \\ No newline at end of file
    diff --git a/new.py b/new.py
    new file mode 100644
    index 0000000..e69de29
    --- /dev/null
    +++ b/new.py
    @@ -0,0 +1 @@
    +x = 1
    diff --git a/logo.png b/logo.png
    index 11aa2bc..42dd0ef 100644
    Binary files a/logo.png and b/logo.png differ

    """
    let patch = Patch(text)
    #expect(patch.files.map(\.path) == ["parser/lexer.py", "new.py", "logo.png"])
    #expect(patch.added == 3 && patch.removed == 1)
    let first = patch.files[0]
    #expect((first.added, first.removed) == (2, 1))
    #expect(first.lines.map(\.kind) == [.hunk, .context, .removed, .added, .added, .context, .context, .note])
    // Nothing of what git says of a file before its first hunk is a line of it: the index, the two names.
    #expect(first.lines[0].text.hasPrefix("@@ -1,4") && first.lines[2].text == "-    position = 0")
    #expect(first.lines.last?.text == "No newline at end of file")
    #expect(patch.files[1].lines.map(\.text) == ["New file", "@@ -0,0 +1 @@", "+x = 1"])
    #expect(patch.files[2].lines.map(\.kind) == [.note] && patch.files[2].added == 0)
    // No two lines of a patch have one id: a list tells them apart by it.
    let ids = patch.files.flatMap(\.lines).map(\.id)
    #expect(Set(ids).count == ids.count)
    #expect(Patch("").files.isEmpty)
}

@Test func whatAnAgentWasAskedAndSaidIsReadAsAConversationsRows() throws {
    let json = #"""
    [{"role": "system", "text": "You change code."},
     {"role": "user", "text": "Make it score higher."},
     {"role": "assistant", "text": "", "thought": "The loop first.", "tools": [
        {"id": "c1", "name": "shell", "arguments": "{\"command\": \"ls\"}"},
        {"id": "c2", "name": "write_file", "arguments": "not json"}]},
     {"role": "tool", "tool_call_id": "c1", "text": "lexer.py", "cut": 120},
     {"role": "tool", "tool_call_id": "c2", "text": "wrote it"},
     {"role": "user", "text": "Go on."},
     {"role": "assistant", "text": "Done."},
     {"role": "tool", "tool_call_id": "nobody", "text": "stray"},
     {"role": "system", "text": "Context compacted"},
     {"role": "user", "text": "So far: the files were listed and the lexer was rewritten to scan with one pattern. What is left is to run the tests."}]
    """#
    let trace = Trace(try JSONDecoder().decode([AgentRead.Message].self, from: Data(json.utf8)))

    // What it was asked before the model first spoke is apart from what it did.
    #expect(trace.asked == ["You change code.", "Make it score higher."])
    #expect(trace.items.count == 8)
    guard case .message(let thought) = trace.items[0], case .tool(let listing) = trace.items[1],
          case .tool(let writing) = trace.items[2], case .note(let nudge) = trace.items[3],
          case .message(let done) = trace.items[4], case .note(let stray) = trace.items[5],
          case .note(let line) = trace.items[6], case .message(let summary) = trace.items[7]
    else {
        Issue.record("not the rows that were expected: \(trace.items)")
        return
    }
    #expect(thought.isThought && thought.text == "The loop first." && !done.isThought && done.text == "Done.")
    // A tool's answer is with its call, and says where it was cut short. The call's command is its headline.
    #expect(listing.headline == "ls" && listing.what == "execute" && listing.status == "completed")
    #expect(listing.output == "lexer.py\n… 120 more characters")
    // What a call was given that is not JSON is shown as it was written.
    #expect(writing.what == "edit" && writing.output == "wrote it" && writing.headline == "write_file not json")
    // The harness's words between the model's, and an answer to no call there is, are notes.
    #expect(nudge.text == "Go on." && stray.text == "stray")
    // Where the harness made a long conversation short, a line says so, and what it made of it is read as text.
    #expect(line.text == "Context compacted" && summary.isThought && summary.text.hasPrefix("So far:"))
    // Calls one after another are one group, as in a conversation.
    #expect(Block.of(trace.items).map(\.id) == ["message-t2", "tools-c2-0", "note-5", "message-m6", "note-7", "note-8", "message-h9"])
}

@Test func aJobSentInIsABlockOfItsConversationRightWhereItWasSentIn() {
    var transcript = Transcript()
    transcript.apply(Demo.events())
    let blocks = Block.of(transcript.items)
    let job = blocks.firstIndex { $0.id == "job-job_d66b3f0a1c2e4f5a6b7" }
    #expect(job != nil && blocks.filter { $0.id.hasPrefix("job-") }.count == 1)
    // After the group of things done that ends with its sending, and before what the agent said next.
    if let job {
        guard case .tools(let before) = blocks[job - 1], case .message(let after) = blocks[job + 1] else {
            Issue.record("the job is not between its sending and what was said next")
            return
        }
        #expect(before.last?.tool == "submit_job" && after.text.hasPrefix("The job is in"))
    }
}

@Test func scoresAreWrittenWithNoMoreDigitsThanTellThemApart() {
    #expect(scoreText(21480) == "21,480" && scoreText(0.74125) == "0.7412" && scoreText(2) == "2")
}
