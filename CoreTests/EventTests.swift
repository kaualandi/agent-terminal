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
        #expect(event?.kind == .permissionRequested(summary: "Wants to run Bash: ls; pwd", tool: "Bash"))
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
}
