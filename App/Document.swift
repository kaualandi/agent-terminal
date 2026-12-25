import Core
import SwiftUI

/// Um arquivo aberto no visualizador.
@MainActor @Observable
final class Document: Identifiable {
    enum Content { case text(OpenFile), excerpt(String, isWhole: Bool), other }

    let url: URL
    private(set) var content = Content.other
    private(set) var isDirty = false
    private(set) var hasConflict = false
    private(set) var comparison: [FileDiff]?
    var isEditing: Bool
    @ObservationIgnored weak var viewer: ViewerFocusView?
    var error: String?
    @ObservationIgnored let editor = Editor()
    @ObservationIgnored private var excerptLength = 1_048_576
    private static let editableSize = 5 * 1_048_576

    var name: String { url.lastPathComponent }
    var isMarkdown: Bool { ["md", "markdown"].contains(url.pathExtension.lowercased()) }
    var text: String { if case .text(let file) = content { file.text } else { "" } }

    init(_ url: URL) {
        self.url = url
        isEditing = !["md", "markdown"].contains(url.pathExtension.lowercased())
        load()
        editor.onChange = { [weak self] in self?.edited($0) }
    }

    private func load() {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if size > Self.editableSize {
            readExcerpt()
        } else if let file = OpenFile(url) {
            content = .text(file)
            editor.show(file.text, language: url.pathExtension.lowercased())
        } else { content = .other }
    }

    /// Arquivo grande: só o começo, sem edição.
    private func readExcerpt() {
        guard let handle = try? FileHandle(forReadingFrom: url), let data = try? handle.read(upToCount: excerptLength) else { content = .other; return }
        guard !data.prefix(8192).contains(0) else { content = .other; return }
        content = .excerpt(String(decoding: data, as: UTF8.self), isWhole: data.count < excerptLength)
    }

    func readMore() { excerptLength *= 2; readExcerpt() }

    private func edited(_ text: String) {
        update { $0.text = text }
    }

    @discardableResult
    private func update<T>(_ change: (inout OpenFile) throws -> T) rethrows -> T? {
        guard case .text(var file) = content else { return nil }
        // Libera a cópia guardada no enum, para a mudança não duplicar o arquivo na memória.
        content = .other
        defer {
            content = .text(file)
            if isDirty != file.isDirty { isDirty = file.isDirty }
            if hasConflict != (file.conflict != nil) { hasConflict = file.conflict != nil }
            if !hasConflict { comparison = nil }
        }
        return try change(&file)
    }

    func refresh() {
        guard case .text = content else { return }
        if update({ $0.refresh() }) == true { editor.show(text, language: nil) }
    }

    func save() {
        do { _ = try update { try $0.save() } } catch { self.error = error.localizedDescription }
    }

    func keepMine() { update { $0.keepMine() } }

    func useTheirs() {
        update { $0.useTheirs() }
        editor.show(text, language: nil)
    }

    func toggleComparison() {
        guard comparison == nil, case .text(let file) = content, let theirs = file.theirs else { comparison = nil; return }
        comparison = FileDiff.between(file.text, theirs, name: name)
    }
}
