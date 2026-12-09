import Foundation

/// A made-up conversation, for looking at the app without a service: an agent that clones a parser, writes
/// an eval, sends a job in with the service's tools, and is at work on something when it is looked at.
public enum Demo {
    public static func events() -> [Event] {
        let json = #"""
        [{"seq": 1, "at": 1796800000, "kind": "said", "n": 1, "what": "prompt", "text": "Clone github.com/acme/parser, find the slowest path and write an eval for it. Then send it in with 4 agents for 3 rounds."},
         {"seq": 2, "at": 1796800002, "kind": "machine", "state": "awake", "again": false},
         {"seq": 3, "at": 1796800002, "kind": "turn", "state": "began", "n": 1},
         {"seq": 4, "at": 1796800003, "kind": "title", "title": "Speed up acme/parser"},
         {"seq": 5, "at": 1796800003, "kind": "text", "id": "m1", "text": "I'll clone the repository and profile the tokenizer first."},
         {"seq": 6, "at": 1796800004, "kind": "tool", "id": "t1", "name": "shell", "title": "Running", "what": "execute", "status": "completed", "exit_code": 0,
          "input": {"action": "run", "command": "git clone https://github.com/acme/parser && cd parser && ls"}, "output": "Cloning into 'parser'...\nREADME.md  bench/  parser/  pyproject.toml  tests/"},
         {"seq": 7, "at": 1796800009, "kind": "tool", "id": "t2", "name": "shell", "title": "Running", "what": "execute", "status": "completed", "exit_code": 0,
          "input": {"action": "run", "command": "python -m cProfile -s cumtime bench/large.py | head -20"}, "output": "  41.2s  tokenize()  parser/lexer.py:88"},
         {"seq": 8, "at": 1796800015, "kind": "text", "id": "m2", "text": "Tokenizing takes 41 of 47 seconds. I'll write an eval that times the large benchmark and prints tokens per second."},
         {"seq": 9, "at": 1796800016, "kind": "tool", "id": "t3", "name": "write_file", "title": "Writing", "what": "edit", "status": "completed",
          "input": {"path": "eval.py", "content": "..."}, "output": "wrote eval.py (412 bytes)"},
         {"seq": 10, "at": 1796800020, "kind": "plan", "entries": [{"text": "Clone and profile", "status": "completed"}, {"text": "Write the eval", "status": "completed"}, {"text": "Send the job in", "status": "completed"}, {"text": "Follow it and apply the patch", "status": "in_progress"}]},
         {"seq": 11, "at": 1796800021, "kind": "tool", "id": "m0", "name": "mcp_viridian_submit_job", "title": "submit_job", "what": "other", "status": "completed", "server": "viridian", "tool": "submit_job",
          "input": {"repo": "parser", "eval": "eval.py", "agents": 4, "rounds": 3}, "output": "{\"id\": \"job_d66b3f0a1c2e4f5a6b7\", \"state\": \"queued\"}"},
         {"seq": 12, "at": 1796800022, "kind": "text", "id": "m3", "text": "The job is in: 4 agents, 3 rounds. I'll check on it while I read the lexer."},
         {"seq": 13, "at": 1796800023, "kind": "context", "used": 18400, "size": 262144},
         {"seq": 14, "at": 1796800024, "kind": "tool", "id": "t4", "name": "shell", "title": "Running", "what": "execute", "status": "in_progress",
          "input": {"action": "run", "command": "python -m pytest tests/test_lexer.py -q"}, "output": "........................"},
         {"seq": 15, "at": 1796800025, "kind": "used", "u": 29574425, "prompt_tokens": 61200, "cached_prompt_tokens": 42800,
          "sampled_tokens": 2100, "machine_s": 600.0, "amount_micros": 61400}]
        """#
        return (try? JSONDecoder().decode([Event].self, from: Data(json.utf8))) ?? []
    }

    public static func jobs() -> [Job] {
        let json = #"""
        [{"id": "job_d66b3f0a1c2e4f5a6b7", "state": "running", "reason": null, "waiting": false,
          "spec": {"agents": 4, "rounds": 3}, "start_score": 21480.0, "best_score": 38950.0, "improved": true, "rounds_done": 1}]
        """#
        return (try? JSONDecoder().decode([Job].self, from: Data(json.utf8))) ?? []
    }

    public static let lines = ["job_d66b3f0a1c2e4f5a6b7": "round 2: 4 agents from 9c1e44d07a"]

    @MainActor public static func conversation() -> ConversationModel {
        ConversationModel(demo: events(), jobs: jobs(), lines: lines)
    }

    /// The app with made-up conversations: one at work, one that sleeps, one that is closed, one just begun.
    @MainActor public static func app(selecting selected: String? = nil) -> AppModel {
        let now = Date().timeIntervalSince1970
        func about(_ id: String, _ title: String, _ state: String, _ machine: String, ago: Double) -> Conversation {
            Conversation(
                id: id, title: title, state: state, machine: machine, said: 1, had: 1, events: 0,
                createdAt: now - ago - 600, updatedAt: now - ago)
        }
        let listed = [
            about("cnv_demo", "Speed up acme/parser", "open", "awake", ago: 40),
            about("cnv_two", "Why is the nightly eval flaky?", "open", "asleep", ago: 3 * 3600),
            about("cnv_three", "Shrink the Docker image", "closed", "asleep", ago: 26 * 3600),
            about("cnv_new", "", "open", "asleep", ago: 5),
        ]
        let working = ConversationModel(demo: events(), jobs: jobs(), lines: lines, about: listed[0])
        let fresh = ConversationModel(demo: [], about: listed[3])
        let made = AppModel(demo: listed, models: [working, fresh])
        made.opened = selected
        return made
    }
}
