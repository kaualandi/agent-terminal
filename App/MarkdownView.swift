import Core
import SwiftUI

/// Markdown desenhado só com texto nativo. Sem HTML, sem scripts e sem rede.
struct MarkdownView: View {
    @Environment(AppModel.self) private var model
    let text: String
    let base: URL

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(Array(MarkdownBlock.parse(text).enumerated()), id: \.offset) { block($1) }
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction(handler: open))
    }

    @ViewBuilder private func block(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(text).font(.system(size: [24, 19, 16, 14, 13, 13][min(level, 6) - 1], weight: .semibold)).padding(.top, level < 3 ? 8 : 4).accessibilityAddTraits(.isHeader)
        case .paragraph(let text): Text(text).lineSpacing(4)
        case .item(let depth, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text(marker).foregroundStyle(.secondary); Text(text).lineSpacing(3) }.padding(.leading, CGFloat(depth) * 18)
        case .quote(let text):
            Text(text).foregroundStyle(.secondary).padding(.leading, 12).overlay(alignment: .leading) { Capsule().fill(.quaternary).frame(width: 3) }
        case .code(let code):
            ScrollView(.horizontal) { Text(code).font(.custom("Fira Code", size: 12)).lineSpacing(3).padding(12) }
                .frame(maxWidth: .infinity, alignment: .leading).background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        case .table(let rows):
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    GridRow { ForEach(Array(row.enumerated()), id: \.offset) { Text($1).fontWeight(index == 0 ? .semibold : .regular) } }
                    if index < rows.count - 1 { Divider() }
                }
            }
        case .image(let source, let alt):
            if let url = local(source), let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: min(image.size.width, 480), alignment: .leading).accessibilityLabel(alt)
            } else {
                Label("Imagem não carregada: \(source)", systemImage: "photo").font(.subheadline).foregroundStyle(.secondary)
            }
        case .rule: Divider()
        }
    }

    /// Só caminho relativo e dentro do projeto. Um endereço absoluto ou de rede nunca é lido.
    private func local(_ source: String) -> URL? {
        guard !source.hasPrefix("/"), URL(string: source)?.scheme == nil else { return nil }
        let path = source.removingPercentEncoding ?? source
        let url = base.deletingLastPathComponent().appending(path: path.prefix { $0 != "#" }).resolvingSymlinksInPath()
        let root = URL(filePath: model.files.root).resolvingSymlinksInPath().path
        return url.path.hasPrefix(root + "/") && FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func open(_ url: URL) -> OpenURLAction.Result {
        if ["http", "https", "mailto"].contains(url.scheme) { return .systemAction }
        if let file = local(url.relativeString) { model.files.open(file) }
        return .handled
    }
}
