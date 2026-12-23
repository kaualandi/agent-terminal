import Foundation
import Testing
@testable import Core

@Suite struct PermissionRequestTests {
    private func request(_ tool: String, _ input: String, event: String = "PermissionRequest") -> PermissionRequest? {
        PermissionRequest(Data(#"{"hook_event_name":"\#(event)","tool_name":"\#(tool)","tool_input":\#(input)}"#.utf8))
    }

    @Test func showsTheWholeCommand() {
        #expect(request("Bash", #"{"command":"npm run db:migrate","description":"inofensivo"}"#)?.detail == "npm run db:migrate")
        #expect(request("Bash", #"{"command":"rm x","dangerouslyDisableSandbox":true}"#)?.detail == "rm x\ndangerouslyDisableSandbox: true")
        #expect(request("Write", #"{"file_path":"/a","content":"b"}"#)?.detail == "content: b\nfile_path: /a")
    }

    @Test func revealsHiddenCharacters() {
        #expect(request("Bash", #"{"command":"echo a\u202eb\u200b\u001b[2K\rc"}"#)?.detail == #"echo a\u{202e}b\u{200b}\u{1b}[2K\u{d}c"#)
    }

    @Test func leavesTheRestToTheTerminal() {
        #expect(request("AskUserQuestion", #"{"questions":[]}"#) == nil)
        #expect(request("Bash", #"{"command":"ls"}"#, event: "PreToolUse") == nil)
        #expect(request("Bash", "{}") == nil)
        #expect(PermissionRequest(Data("lixo".utf8)) == nil)
    }
}
