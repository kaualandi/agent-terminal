import Foundation
import Testing
@testable import Core

@Suite struct DestinationTests {
    static let names: Set = ["git", "make", "find", "ls", "cd", "echo", "docker", "gs", "npm", "FOO", "test", "claude"]

    private func destination(_ text: String) -> Destination { Destination(for: text, names: Self.names, directory: "/") }

    @Test(arguments: [
        "git checkout main", "ls", "gs", "gs -sb", "FOO=1 npm test", "docker ps | grep web", "./script/check", "/bin/ls -la", "~/bin/x y", "..", "bin/ls agora",
        "ls; cd x", "ls;cd x", "ls&&cd x",
        // Erros de digitação: uma palavra só, ou texto com sintaxe de shell.
        "gti", "sl", "gti commit --amend", "ehco oi > saida.txt", "gti add . && gti push", "kubectl get pods | wc", "foo -x bar",
        // Ambíguos: a primeira palavra existe, então o indicador mostra Comando e ⌘I troca.
        "make o botão azul", "find the bug in the login", "test o fluxo de pagamento",
        "", "   ",
    ]) func command(_ text: String) { #expect(destination(text) == .command) }

    @Test(arguments: [
        "corrige o erro 500 no webhook de pagamento", "por que o teste falha?", "explica esse código", "crie um botão azul", "Adiciona testes para o carrinho",
        "fix the login bug", "why is the build failing?", "refactor this function to use async", "add a dark mode toggle",
        "troca \"foo\" por 'bar'", "o preço é $10, corrige `total`", "corrige e/ou remove o cache", "gti status", "corrige; depois testa",
        "corrige isso:\n- um\n- dois",
    ]) func agent(_ text: String) { #expect(destination(text) == .agent) }

    @Test func unknownShellNeverGuesses() {
        #expect(Destination(for: "corrige o erro", names: [], directory: "/") == .command)
    }

    /// O zsh de verdade precisa devolver o texto igual.
    @Test(arguments: ["simples", "aspas \"duplas\" e 'simples'", "$HOME `id` $(id) \\ !! %s", "linha 1\nlinha 2\n", "''", "-p perigo", "ção 🚀; rm -rf x"])
    func quotesExactly(_ text: String) throws {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = ["-f", "-c", "claude() { [[ $1 == -- ]] && shift; print -rn -- \"$1\"; }; " + Destination.agentCommand(text)]
        process.standardOutput = pipe
        try process.run()
        #expect(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self) == text)
    }
}

@Suite struct HistoryTests {
    @Test func readsZshFormats() {
        let text = ": 1700000000:3;git status\nls -la\n: 1700000001:0;echo a\\\nb\n"
        let entries = History.zsh(Data(text.utf8))
        #expect(entries.map(\.command) == ["git status", "ls -la", "echo a\nb"])
        #expect(entries[0].date == Date(timeIntervalSince1970: 1_700_000_000))
        // "ã" é C3 A3: o zsh grava A3 como 83 83.
        #expect(History.zsh(Data([0x6e, 0xc3, 0x83, 0x83, 0x6f])).first?.command == "não")
    }

    @Test func suggestsMostRecentPreferringFolder() {
        let history = History([
            .init(command: "git checkout fix/a", date: .init(timeIntervalSince1970: 1), directory: "/a"),
            .init(command: "git checkout main", date: .init(timeIntervalSince1970: 2), directory: "/b"),
        ])
        #expect(history.suggestion(for: "git che", in: "/a") == "git checkout fix/a")
        #expect(history.suggestion(for: "git che", in: "/c") == "git checkout main")
        #expect(history.suggestion(for: "", in: "/a") == nil)
        #expect(history.search("MAIN").map(\.command) == ["git checkout main"])
    }
}

@Suite struct CompletionTests {
    let completer = Completer(specs: ["git": CommandSpec(subcommands: ["checkout": "Trocar", "cherry-pick": "Aplicar"], options: ["commit": ["--amend": "Refaz"]])])

    private func names(_ text: String, in directory: String = "/", history: History = History()) -> [String] {
        completer.completions(for: text, names: ["git", "gitk", "ls"], directory: directory, history: history).map(\.name)
    }

    @Test func completesByPosition() {
        #expect(names("gi") == ["git", "gitk"])
        #expect(names("git che") == ["checkout", "cherry-pick"])
        #expect(names("ls && git che") == ["checkout", "cherry-pick"])
        #expect(names("git commit --a") == ["--amend"])
        #expect(names("foo --v", history: History([.init(command: "foo --verbose=1 x", date: .now)])) == ["--verbose"])
        #expect(names("git ") == [])
        #expect(names("git che", history: History([.init(command: "git cherry-pick a", date: .now)])) == ["cherry-pick", "checkout"])
    }

    @Test func completesFilesAndBranches() throws {
        let base = FileManager.default.temporaryDirectory.appending(path: "\(UUID())")
        try FileManager.default.createDirectory(at: base.appending(path: "Minha pasta"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: base.appending(path: ".git/refs/heads/fix"), withIntermediateDirectories: true)
        try Data().write(to: base.appending(path: ".git/refs/heads/fix/webhook"))
        try Data("abc refs/heads/feat/x\n".utf8).write(to: base.appending(path: ".git/packed-refs"))
        try Data("ref: refs/heads/main".utf8).write(to: base.appending(path: ".git/HEAD"))
        try Data().write(to: base.appending(path: "minuta.txt"))
        func complete(_ text: String) -> [String] {
            completer.completions(for: text, names: [], directory: base.path, history: History()).map(\.result)
        }
        #expect(complete("cd mi") == ["cd Minha\\ pasta/"])
        #expect(complete("cat min") == ["cat Minha\\ pasta/", "cat minuta.txt "])
        #expect(complete("git checkout f") == ["git checkout feat/x ", "git checkout fix/webhook "])
        #expect(complete("cat Minha\\ pa") == ["cat Minha\\ pasta/"])
    }
}

@Suite struct TypingSpeedTests {
    /// Cada tecla percorre o histórico inteiro, então 10 mil comandos precisam caber em um quadro.
    @Test func suggestsWithinAFrame() {
        let history = History((0..<10_000).map { HistoryEntry(command: "echo -c 'comando número \($0)' --opção", date: Date(timeIntervalSince1970: Double($0))) })
        let completer = Completer(specs: ["echo": CommandSpec(subcommands: ["x": ""], options: nil)])
        let elapsed = ContinuousClock().measure {
            for _ in 0..<20 {
                _ = history.suggestion(for: "echo -c 'comando número z", in: "/")
                _ = completer.completions(for: "echo x", names: [], directory: "/", history: history)
            }
        }
        #expect(elapsed / 20 < .milliseconds(50), "\(elapsed / 20) por tecla, sem otimização")
    }
}
