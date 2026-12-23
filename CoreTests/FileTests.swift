import Foundation
import Testing
@testable import Core

@Suite struct TextFileTests {
    @Test(arguments: [Data("olá\nmundo".utf8), Data("a\r\nb\r\n".utf8), Data("a\r\nb\n".utf8), Data([0xEF, 0xBB, 0xBF, 0x61]), Data([0xFF, 0xFE, 0x61, 0, 0x0A, 0]), Data([0x63, 0x61, 0x66, 0xE9]), Data()])
    func roundTripsExactly(_ data: Data) throws {
        let file = try #require(TextFile(data))
        #expect(file.data(for: file.text) == data)
    }

    @Test func keepsLineEndingsOfEditedText() throws {
        let file = try #require(TextFile(Data("a\r\nb".utf8)))
        #expect(file.text == "a\nb")
        #expect(file.data(for: "a\nx\nb") == Data("a\r\nx\r\nb".utf8))
    }

    @Test func refusesBinaryAndUnrepresentableText() throws {
        #expect(TextFile(Data([0x89, 0x50, 0, 1])) == nil)
        #expect(try #require(TextFile(Data([0xE9]))).data(for: "🚀") == nil)
    }
}

@Suite struct GitTests {
    @Test func parsesStatus() {
        let output = Data(" M src/a b.ts\0R  novo.ts\0velho.ts\0?? ação.txt\0UU c\0 D d\0A  e\0".utf8)
        #expect(Git.parseStatus(output) == ["src/a b.ts": .modified, "novo.ts": .renamed, "ação.txt": .untracked, "c": .conflict, "d": .deleted, "e": .added])
    }

    @Test func parsesDiff() {
        let files = FileDiff.parse("""
        diff --git a/x.ts b/x.ts
        index 1..2 100644
        --- a/x.ts
        +++ b/x.ts
        @@ -1,3 +1,3 @@ function
         um
        --- dois
        ++++ dois
         tres
        diff --git a/foto.png b/foto.png
        Binary files a/foto.png and b/foto.png differ
        diff --git a/velho b/velho
        --- a/velho
        +++ /dev/null
        @@ -1 +0,0 @@
        -fim
        \\ No newline at end of file
        """)
        #expect(files.map(\.path) == ["x.ts", "foto.png", "velho"])
        #expect(files[0].added == 1 && files[0].removed == 1)
        #expect(files[0].lines[2] == .init(kind: .removed, old: 2, new: nil, text: "-- dois"))
        #expect(files[0].lines[3] == .init(kind: .added, old: nil, new: 2, text: "+++ dois"))
        #expect(files[1].isBinary)
        #expect(files[2].removed == 1)
    }

    @Test func readsRealRepository() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        _ = Git.run(["init", "-q"], in: root.path)
        try Data("um\ndois\n".utf8).write(to: root.appending(path: "novo arquivo.txt"))
        let changes = FileDiff.changes(in: root.path)
        #expect(changes.map(\.path) == ["novo arquivo.txt"] && changes.first?.added == 2)
    }
}

@Suite struct MarkdownTests {
    @Test func buildsNativeBlocks() {
        let blocks = MarkdownBlock.parse("""
        # Título

        Texto **forte**.

        - [x] feito
        - [ ] falta
          1. dentro

        | a | b |
        |---|---|
        | 1 | 2 |

        ```ts
        const a = 1
        ```

        ---
        """)
        func plain(_ text: AttributedString) -> String { String(text.characters) }
        let summary = blocks.map { block -> String in
            switch block {
            case .heading(let level, let text): "h\(level) \(plain(text))"
            case .paragraph(let text): "p \(plain(text))"
            case .item(let depth, let marker, let text): "li\(depth) \(marker) \(plain(text))"
            case .quote(let text): "q \(plain(text))"
            case .code(let text): "code \(text)"
            case .table(let rows): "table \(rows.map { $0.map(plain) })"
            case .image(let source, let alt): "img \(source) \(alt)"
            case .rule: "hr"
            }
        }
        #expect(summary == ["h1 Título", "p Texto forte.", "li0 ☑ feito", "li0 ☐ falta", "li1 1. dentro", "table [[\"a\", \"b\"], [\"1\", \"2\"]]", "code const a = 1", "hr"])
    }

    @Test func neverRunsHTMLNorLoadsImages() {
        let blocks = MarkdownBlock.parse("<script>alert(1)</script>\n\n![logo](https://exemplo.com/a.png)\n\noi <b>x</b>")
        #expect(blocks.contains(.image(source: "https://exemplo.com/a.png", alt: "logo")))
        #expect(blocks.contains { if case .paragraph(let text) = $0 { String(text.characters).contains("<script>") } else { false } })
    }
}

@Suite struct OpenFileTests {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).txt")
    private func disk() throws -> String { try String(contentsOf: url, encoding: .utf8) }
    private func write(_ text: String) throws { try Data(text.utf8).write(to: url) }

    @Test func reloadsWhenClean() throws {
        try write("a")
        var file = try #require(OpenFile(url))
        try write("b")
        let reloaded = file.refresh()
        #expect(reloaded && file.text == "b" && !file.isDirty && file.conflict == nil)
    }

    @Test func neverOverwritesTheOtherSide() throws {
        try write("a")
        var file = try #require(OpenFile(url))
        file.text = "minha"
        try write("deles")
        let refused = try !file.save()
        #expect(refused)
        #expect(try disk() == "deles")
        #expect(file.text == "minha" && file.theirs == "deles" && file.isDirty)
        file.keepMine()
        #expect(file.isDirty)
        #expect(try disk() == "deles")
        let saved1 = try file.save()
        #expect(saved1)
        #expect(try disk() == "minha")
        #expect(!file.isDirty)
    }

    @Test func usesTheirs() throws {
        try write("a")
        var file = try #require(OpenFile(url))
        file.text = "minha"
        try write("deles")
        _ = file.refresh()
        #expect(file.text == "minha" && file.conflict != nil)
        file.useTheirs()
        #expect(file.text == "deles" && !file.isDirty && file.conflict == nil)
    }

    @Test func keepsLinkAndPermissionsAndSurvivesDeletion() throws {
        try write("a")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        let link = url.appendingPathExtension("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        var file = try #require(OpenFile(link))
        file.text = "b"
        let saved2 = try file.save()
        #expect(saved2)
        #expect(try disk() == "b")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == url.path)
        #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o755)
        try FileManager.default.removeItem(at: url)
        _ = file.refresh()
        #expect(file.isDirty && file.text == "b")
        let saved3 = try file.save()
        #expect(saved3)
        #expect(try disk() == "b")
    }

    @Test func commitsOnlyTheGivenPaths() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for arguments in [["init", "-q"], ["config", "user.name", "t"], ["config", "user.email", "t@t"], ["config", "commit.gpgsign", "false"]] { _ = Git.run(arguments, in: root.path) }
        for name in ["-a *.txt", "b.txt"] { try Data("x".utf8).write(to: root.appending(path: name)) }
        #expect(Git.commit(["-a *.txt"], message: "-m \"$HOME\"", in: root.path) == nil)
        #expect(Git.status(in: root.path) == ["b.txt": .untracked])
        #expect(String(decoding: Git.run(["log", "-1", "--format=%s"], in: root.path).output, as: UTF8.self) == "-m \"$HOME\"\n")
        #expect(Set(Git.files(in: root.path)) == ["b.txt", "-a *.txt"])
    }

    @Test func removesControlCharacters() {
        #expect(Destination.printable("a\u{1b}[201~\nb\u{7}\tc") == "a[201~\nb\tc")
    }
}
