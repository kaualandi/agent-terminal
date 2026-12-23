import Foundation

/// Texto puro com o que é preciso para gravar de volta sem mudar nada além do que a pessoa editou.
public struct TextFile: Equatable, Sendable {
    public var text: String
    public let encoding: String.Encoding
    let bom: Data
    let usesCRLF: Bool

    private static let boms: [(Data, String.Encoding)] = [
        (Data([0xEF, 0xBB, 0xBF]), .utf8), (Data([0xFF, 0xFE]), .utf16LittleEndian), (Data([0xFE, 0xFF]), .utf16BigEndian),
    ]

    /// `nil` quando o conteúdo não é texto. Decide pelo conteúdo, nunca pela extensão.
    public init?(_ data: Data) {
        let mark = Self.boms.first { data.starts(with: $0.0) }
        let body = data.dropFirst(mark?.0.count ?? 0)
        if mark == nil, body.prefix(8192).contains(0) { return nil }
        let candidates = mark.map { [$0.1] } ?? [.utf8, .isoLatin1]
        // Latin 1 aceita qualquer byte, então ela só vale se gravar de volta der exatamente o mesmo arquivo.
        guard let (decoded, found) = candidates.lazy.compactMap({ encoding in String(data: body, encoding: encoding).map { ($0, encoding) } })
            .first(where: { $0.0.data(using: $0.1) == Data(body) }) else { return nil }
        // Com finais de linha misturados, fica como está: normalizar mudaria linhas que ninguém tocou.
        let crlf = decoded.ranges(of: "\r\n").count, lines = decoded.unicodeScalars.count { $0 == "\n" }
        usesCRLF = crlf > 0 && crlf == lines
        text = usesCRLF ? decoded.replacing("\r\n", with: "\n") : decoded
        encoding = found
        bom = mark?.0 ?? Data()
    }

    /// `nil` quando o texto novo tem algo que a codificação original não representa.
    public func data(for text: String) -> Data? {
        (usesCRLF ? text.replacing("\n", with: "\r\n") : text).data(using: encoding).map { bom + $0 }
    }
}
