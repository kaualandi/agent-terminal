import Foundation
import Testing
@testable import Core

@Suite struct ShellEventTests {
    @Test func decodesCommandWithSpecialCharacters() {
        let event = ShellEvent(body: "abc;start;cmd=echo %22a%3B b%22 100%25%0Als;cwd=/tmp/ação", token: "abc")
        #expect(event == .started(command: "echo \"a; b\" 100%\nls", directory: "/tmp/ação"))
    }

    @Test func rejectsForgedEvents() {
        #expect(ShellEvent(body: "errado;end;code=0", token: "abc") == nil)
        #expect(ShellEvent(body: ";end;code=0", token: "") == nil)
        #expect(ShellEvent(body: "abc", token: "abc") == nil)
        #expect(ShellEvent(body: "abc;end;code=x", token: "abc") == nil)
    }

    @Test func decodesExitCode() {
        #expect(ShellEvent(body: "abc;end;code=130", token: "abc") == .finished(exitCode: 130))
    }
}

@Suite struct AgentEventTests {
    @Test func decodesPermissionRequest() {
        let event = AgentEvent(body: #"{"v":1,"agent":"claude","event":"permission_request","session_id":"s","cwd":"/p","project":"p","summary":"Wants to run Bash: ls; pwd","tool_name":"Bash","tool_input":{"command":"ls; pwd"}}"#)
        #expect(event?.kind == .permissionRequested(summary: "Quer rodar ls; pwd", tool: "Bash"))
        #expect(event?.sessionID == "s")
    }

    @Test func countsPendingWorkOnStop() {
        let event = AgentEvent(body: #"{"event":"stop","response":"ok","background_task_count":2,"session_cron_count":1}"#)
        #expect(event?.kind == .stopped(response: "ok", pendingTasks: 3))
    }

    @Test(arguments: ["", "{", "[]", #"{"event":"desconhecido"}"#, #"{"event":3}"#])
    func rejectsInvalid(body: String) {
        #expect(AgentEvent(body: body) == nil)
    }

    /// O filtro dos hooks do Claude, com o jq do macOS, precisa falar a língua que o app lê.
    @Test(arguments: [
        (#"{"hook_event_name":"UserPromptSubmit","cwd":"/p","prompt":"oi"}"#, .promptSubmitted("")),
        (#"{"hook_event_name":"PostToolUse","cwd":"/p","tool_name":"Read","tool_response":{"content":"x"}}"#, .toolCompleted),
        (#"{"hook_event_name":"PermissionRequest","cwd":"/p","tool_name":"Bash","tool_input":{"command":"ls; pwd"}}"#, .permissionRequested(summary: "Quer rodar ls; pwd", tool: "Bash")),
        (#"{"hook_event_name":"Notification","cwd":"/p","notification_type":"idle_prompt","message":"Esperando"}"#, .waiting("Esperando")),
        (#"{"hook_event_name":"Stop","cwd":"/p","last_assistant_message":"Pronto.\nFim","background_tasks":[{}],"session_crons":[]}"#, .stopped(response: "Pronto.\nFim", pendingTasks: 1)),
        (#"{"hook_event_name":"StopFailure","cwd":"/p","error":"rate_limit"}"#, .failed("rate_limit")),
        (#"{"hook_event_name":"Interrupt","cwd":"/p","source":"user","reason":"stop"}"#, .interrupted),
        (#"{"hook_event_name":"SessionStart","cwd":"/p","source":"startup"}"#, nil),
    ] as [(String, AgentEvent.Kind?)])
    func readsClaudeHook(input: String, kind: AgentEvent.Kind?) throws {
        let process = Process(), stdin = Pipe(), stdout = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/jq")
        process.arguments = ["-c", "-f", URL(filePath: #filePath).appending(path: "../../App/Resources/shell/claude-events.jq").standardized.path]
        (process.standardInput, process.standardOutput) = (stdin, stdout)
        try process.run()
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        guard let kind else { #expect(output.isEmpty); return }
        let sequence = try #require(try JSONDecoder().decode([String: String].self, from: output)["terminalSequence"])
        let prefix = "\u{1b}]777;notify;\(AgentEvent.channel);"
        try #require(sequence.hasPrefix(prefix) && sequence.hasSuffix("\u{7}"))
        #expect(AgentEvent(body: String(sequence.dropFirst(prefix.count).dropLast()))?.kind == kind)
    }
}
