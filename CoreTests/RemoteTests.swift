import Foundation
import Testing
@testable import Core

@Suite struct RemoteTests {
    @Test(arguments: [
        ("ssh vps-producao", "vps-producao"), ("ssh deploy@10.0.0.2", "10.0.0.2"), ("ssh -p 2222 -i chave vps", "vps"), ("ssh -p2222 vps", "vps"),
        ("ssh vps -p 22", "vps"), ("ssh -tt -o Compression=yes vps", "vps"), ("ssh -vF conf vps", "vps"), ("ssh ssh://eu@vps:22", "vps"),
        // Sem shell do outro lado, não há o que ativar.
        ("ssh vps uptime", nil), ("ssh -N -L 80:a:80 vps", nil), ("ssh -T vps", nil), ("ssh", nil),
    ] as [(String, String?)]) func findsTheServer(_ line: String, _ host: String?) {
        #expect(RemoteShell.connection(arguments: line.components(separatedBy: " "))?.host == host)
    }

    @Test func payloadFitsTheTerminalLine() {
        let payload = RemoteShell.payload(String(repeating: "eco 'á' ", count: 2000))
        #expect(payload.split(separator: "\n").allSatisfy { $0.utf8.count <= 64 })
        #expect(payload.hasSuffix("\n.\n") && payload.filter { $0 == "." }.count == 1)
    }

    /// Se a conexão cair no meio do envio, o shell local recebe só texto codificado.
    @Test func submissionNeverCarriesThePlainCommand() {
        #expect(RemoteShell.bash.submission(of: "rm -rf x") == "\u{1b}[9002~%72%6D%20%2D%72%66%20%78;\r")
        #expect(!ShellEvent.submission(of: "ls").hasPrefix("\u{1b}[9002~"))
    }

    @Test func completesServerFolders() {
        let completer = Completer(specs: [:])
        func complete(_ text: String) -> [String] {
            completer.completions(for: text, names: [], directory: "/", history: History(), remote: { $0 == "/var/" ? ["log/", "www/", "nota.txt"] : [] }).map(\.result)
        }
        #expect(completer.completions(for: "cd /var/", names: [], directory: "/", history: History(), remote: { _ in ["log/", "nota"] }).map(\.name) == ["log"])
        #expect(complete("cat /var/n") == ["cat /var/nota.txt "])
        // Nada do disco deste Mac aparece como se fosse do servidor.
        #expect(complete("ls /et") == [])
    }

    @Test func readsServerEvents() {
        #expect(ShellEvent(body: "t;files;dir=/var/;list=log/%0Aa%3Bb", token: "t") == .files(["log/", "a;b"], in: "/var/"))
        #expect(ShellEvent(body: "t;history;list=ls%0Agit st", token: "t") == .history(["ls", "git st"]))
        #expect(ShellEvent(body: "outro;ready", token: "t") == nil)
    }
}
