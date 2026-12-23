import Foundation

/// Markdown em blocos nativos. HTML vira texto comum e imagem remota vira só o endereço: nada é executado nem baixado.
public enum MarkdownBlock: Equatable, Sendable {
    case heading(Int, AttributedString)
    case paragraph(AttributedString)
    case item(depth: Int, marker: String, AttributedString)
    case quote(AttributedString)
    case code(String)
    case table([[AttributedString]])
    case image(source: String, alt: String)
    case rule

    public static func parse(_ text: String) -> [MarkdownBlock] {
        guard let document = try? AttributedString(markdown: text, options: .init(allowsExtendedAttributes: false, interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)) else {
            return [.paragraph(AttributedString(text))]
        }
        var blocks: [MarkdownBlock] = []
        var table: (id: Int, rows: [Int: [Int: AttributedString]])?
        func closeTable() {
            guard let open = table else { return }
            let columns = (open.rows.values.flatMap(\.keys).max() ?? 0) + 1
            blocks.append(.table(open.rows.sorted { $0.key < $1.key }.map { row in (0..<columns).map { row.value[$0] ?? AttributedString() } }))
            table = nil
        }
        for (intent, range) in document.runs[\.presentationIntent] {
            var content = AttributedString(document[range])
            content.presentationIntent = nil
            let parts = intent?.components ?? []
            var heading: Int?, code = false, quote = false, rule = false, row: Int?, column: Int?, tableID: Int?, items: [(Int, Bool)] = [], pending: Int?
            // Do mais interno para o mais externo.
            for part in parts {
                switch part.kind {
                case .header(let level): heading = level
                case .codeBlock: code = true
                case .blockQuote: quote = true
                case .thematicBreak: rule = true
                case .tableHeaderRow: row = -1
                case .tableRow(let index): row = index
                case .tableCell(let index): column = index
                case .table: tableID = part.identity
                case .listItem(let ordinal): pending = ordinal
                case .orderedList: if let ordinal = pending { items.append((ordinal, true)); pending = nil }
                case .unorderedList: if let ordinal = pending { items.append((ordinal, false)); pending = nil }
                default: break
                }
            }
            if let tableID, let row, let column {
                if table?.id != tableID { closeTable(); table = (tableID, [:]) }
                table!.rows[row, default: [:]][column] = content
                continue
            }
            closeTable()
            if rule { blocks.append(.rule); continue }
            if code { blocks.append(.code(String(content.characters).trimmingCharacters(in: .newlines))); continue }
            for (url, imageRange) in content.runs[\.imageURL] {
                if let url { blocks.append(.image(source: url.relativeString, alt: String(content[imageRange].characters))) }
            }
            for imageRange in content.runs[\.imageURL].filter({ $0.0 != nil }).map(\.1).reversed() { content.removeSubrange(imageRange) }
            guard content.characters.contains(where: { !$0.isWhitespace }) else { continue }
            if let heading { blocks.append(.heading(heading, content)) }
            else if let item = items.first {
                var marker = item.1 ? "\(item.0)." : "•"
                let plain = String(content.characters.prefix(4)).lowercased()
                if plain == "[ ] " || plain == "[x] " {
                    marker = plain == "[ ] " ? "☐" : "☑"
                    content.removeSubrange(content.startIndex..<content.index(content.startIndex, offsetByCharacters: 4))
                }
                blocks.append(.item(depth: items.count - 1, marker: marker, content))
            }
            else if quote { blocks.append(.quote(content)) }
            else { blocks.append(.paragraph(content)) }
        }
        closeTable()
        return blocks
    }
}
