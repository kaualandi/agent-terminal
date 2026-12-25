import AppKit
import Observation
import SwiftUI

/// O editor de texto nativo de um arquivo. Vive no documento, para manter cursor, rolagem e desfazer ao trocar de aba.
@MainActor @Observable
final class Editor: NSObject, NSTextViewDelegate {
    struct Selection: Equatable { let lines: ClosedRange<Int>; let y: CGFloat }
    private(set) var selection: Selection?
    @ObservationIgnored let scrollView = NSScrollView()
    @ObservationIgnored let textView: NSTextView
    @ObservationIgnored var onChange: (String) -> Void = { _ in }
    @ObservationIgnored private var language = ""

    override init() {
        // TextKit 1, que tem a régua de números de linha e atributos temporários para as cores.
        textView = NSTextView(usingTextLayoutManager: false)
        super.init()
        textView.delegate = self
        textView.allowsUndo = true
        textView.isRichText = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.font = .code(13)
        textView.textColor = .labelColor
        textView.backgroundColor = NSColor(Color.terminal)
        textView.textContainerInset = NSSize(width: 6, height: 10)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.autoresizingMask = .width
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.setAccessibilityLabel("Conteúdo do arquivo")
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.verticalRulerView = LineNumbers(textView, in: scrollView)
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(moved), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
    }

    /// Ligado quando a pessoa abre o arquivo, e gasto na primeira vez em que ele aparece.
    fileprivate(set) var wantsFocus = false

    func focus() {
        if let window = textView.window { window.makeFirstResponder(textView) } else { wantsFocus = true }
    }

    func takeFocusRequest() -> Bool {
        defer { wantsFocus = false }
        return wantsFocus
    }

    var isFocused: Bool {
        guard let responder = scrollView.window?.firstResponder as? NSView else { return false }
        return responder.isDescendant(of: scrollView)
    }

    /// Troca o conteúdo por uma versão vinda do disco, sem perder a posição.
    func show(_ text: String, language: String?) {
        if let language { self.language = language }
        guard textView.string != text else { return }
        let (selected, position) = (textView.selectedRange(), scrollView.contentView.bounds.origin)
        textView.string = text
        textView.undoManager?.removeAllActions(withTarget: textView.textStorage!)
        textView.setSelectedRange(NSRange(location: min(selected.location, (text as NSString).length), length: 0))
        scrollView.contentView.scroll(to: position)
        moved()
    }

    func find() {
        let item = NSMenuItem()
        item.tag = NSTextFinder.Action.showFindInterface.rawValue
        textView.performTextFinderAction(item)
    }

    var selectedText: String { (textView.string as NSString).substring(with: textView.selectedRange()) }

    func textDidChange(_ notification: Notification) {
        onChange(textView.string)
        moved()
    }

    func textViewDidChangeSelection(_ notification: Notification) { updateSelection() }

    @objc fileprivate func moved() {
        scrollView.verticalRulerView?.needsDisplay = true
        colorize()
        updateSelection()
    }

    private func updateSelection() {
        let range = textView.selectedRange()
        guard range.length > 0, let layout = textView.layoutManager, let container = textView.textContainer else {
            if selection != nil { selection = nil }
            return
        }
        let text = textView.string as NSString
        let first = text.lineCount(before: range.location) + 1
        // Uma seleção que termina no começo da linha seguinte não inclui essa linha.
        let last = max(first, text.lineCount(before: max(range.location, NSMaxRange(range) - 1)) + 1)
        let end = NSRange(location: max(range.location, NSMaxRange(range) - 1), length: 1)
        let box = layout.boundingRect(forGlyphRange: layout.glyphRange(forCharacterRange: end, actualCharacterRange: nil), in: container)
        let y = box.maxY + textView.textContainerOrigin.y - scrollView.contentView.bounds.minY
        selection = Selection(lines: first...last, y: y)
    }

    // MARK: Cores

    private static let hashComments: Set = ["sh", "zsh", "bash", "py", "rb", "yml", "yaml", "toml", "env", "conf", "tf", "r", "pl"]
    private static let plain: Set = ["md", "markdown", "txt", "log", "csv", ""]
    private static let words = """
    abstract as async await break case catch class const continue def default defer del do elif else enum export extends extension false fi final finally fn for from func function guard if implements import in init interface is lambda let match mut nil None null package pass private protocol public raise readonly return self static struct super switch then this throw throws true True False try type typeof undefined use val var void while with yield
    """.split(whereSeparator: \.isWhitespace).joined(separator: "|")
    private static let slash = pattern(#"//[^\n]*|/\*[\s\S]*?\*/"#), hash = pattern(#"(?<![^\s])#[^\n]*"#)

    private static func pattern(_ comment: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: #"("(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`)|("# + comment + #")|\b(\d[\w.]*)\b|\b("# + words + #")\b"#)
    }

    /// ponytail: colore só o que está visível, com uma expressão para todas as linguagens. Um comentário longo que
    /// começa fora da tela fica sem cor; se incomodar, guardar o estado por linha.
    private func colorize() {
        guard !Self.plain.contains(language), let layout = textView.layoutManager, let container = textView.textContainer else { return }
        let text = textView.string as NSString
        let visible = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let range = text.lineRange(for: layout.characterRange(forGlyphRange: visible, actualGlyphRange: nil))
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        let colors: [NSColor] = [.systemGreen, .secondaryLabelColor, .systemOrange, .systemPurple]
        (Self.hashComments.contains(language) ? Self.hash : Self.slash).enumerateMatches(in: text as String, range: range) { match, _, _ in
            guard let match, let group = (1...4).first(where: { match.range(at: $0).location != NSNotFound }) else { return }
            layout.addTemporaryAttribute(.foregroundColor, value: colors[group - 1], forCharacterRange: match.range)
        }
    }
}

private extension NSString {
    func lineCount(before location: Int) -> Int {
        var count = 0, position = 0
        while position < location {
            let found = range(of: "\n", range: NSRange(location: position, length: location - position))
            if found.location == NSNotFound { break }
            count += 1
            position = NSMaxRange(found)
        }
        return count
    }
}

private final class LineNumbers: NSRulerView {
    init(_ textView: NSTextView, in scrollView: NSScrollView) {
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 44
    }

    required init(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        guard let textView = clientView as? NSTextView, let layout = textView.layoutManager, let container = textView.textContainer else { return }
        let text = textView.string as NSString
        let top = convert(NSPoint.zero, from: textView).y + textView.textContainerOrigin.y
        let characters = layout.characterRange(forGlyphRange: layout.glyphRange(forBoundingRect: textView.visibleRect, in: container), actualGlyphRange: nil)
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.code(11), .foregroundColor: NSColor(Color.faint)]
        var line = text.lineCount(before: characters.location) + 1
        var position = text.lineRange(for: NSRange(location: characters.location, length: 0)).location
        func draw(_ box: NSRect) {
            let label = "\(line)" as NSString, size = label.size(withAttributes: attributes)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: top + box.minY + (box.height - size.height) / 2), withAttributes: attributes)
        }
        while position < max(NSMaxRange(characters), 1), position < text.length {
            draw(layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: position), effectiveRange: nil))
            position = NSMaxRange(text.lineRange(for: NSRange(location: position, length: 0)))
            line += 1
        }
        if position >= text.length, layout.extraLineFragmentTextContainer != nil { draw(layout.extraLineFragmentRect) }
    }
}

struct EditorHost: NSViewRepresentable {
    let editor: Editor

    /// O teclado só pode ir para o editor depois que ele está em uma janela.
    final class Container: NSView {
        weak var editor: Editor?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [self] in
                guard let window, let editor else { return }
                // O SwiftUI recria a view ao abrir o app ou trocar de sessão. Nesses casos o teclado é do terminal.
                if editor.wantsFocus { editor.wantsFocus = false; window.makeFirstResponder(editor.textView) }
                editor.moved()
            }
        }
    }

    func makeNSView(context: Context) -> Container {
        let container = Container()
        container.editor = editor
        editor.scrollView.frame = container.bounds
        editor.scrollView.autoresizingMask = [.width, .height]
        container.addSubview(editor.scrollView)
        return container
    }

    func updateNSView(_ container: Container, context: Context) {
        let font = NSFont.code(13)
        if editor.textView.font != font { editor.textView.font = font }
    }
}
