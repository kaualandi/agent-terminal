import Core
import SwiftUI
import Terminal
import UniformTypeIdentifiers

/// Barra sob o terminal quando um agente está aberto. Anexos e voz só entram no campo dele com "Inserir".
struct AgentBar: View {
    @Environment(AppModel.self) private var model
    let pane: Pane
    let glass: Namespace.ID

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let error = pane.attachmentError { Label(error, image: "error").font(.subheadline).foregroundStyle(.muted) }
            if let dictation = pane.dictation { voice(dictation) }
            if !pane.attachments.isEmpty { attachments }
            HStack(spacing: 12) {
                // Congelado, não há campo do agente para receber anexo nem voz.
                if pane.frozen == nil {
                    Menu("Anexar", image: .attachFile) {
                        Button("Escolher arquivo…", image: .draft) { pane.chooseAttachment() }
                        Button("Capturar tela", image: .screenshotMonitor) { pane.captureScreen() }
                        Button("Colar da área de transferência", image: .contentPaste) { pane.attachPasteboard() }
                    }
                    .menuIndicator(.hidden).fixedSize().help("Anexar")
                    Button("Ditar", image: .mic) { pane.startDictation() }.disabled(pane.dictation != nil).help("Ditar")
                }
                if let remote = pane.remote { ServerSeal(remote: remote) }
                Label(pane.kind, image: pane.symbol).labelStyle(.titleAndIcon).foregroundStyle(.muted).lineLimit(1).fixedSize()
                    .matchedGeometryEffect(id: "kind", in: glass, properties: .position, anchor: .leading)
                Spacer()
                StatusLabel(status: pane.status)
                Button("Arquivos", image: .folder) { model.files.showsTree.toggle() }.help("Arquivos do projeto")
                Button("Alterações", image: .difference) { model.files.panel = .changes }.help("Alterações do projeto")
                    .matchedGeometryEffect(id: "action", in: glass, properties: .position)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }

    private var attachments: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(pane.attachments, id: \.self) { url in
                        HStack(spacing: 6) {
                            if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true, let image = NSImage(contentsOf: url) {
                                Image(nsImage: image).resizable().scaledToFill().frame(width: 28, height: 28).clipShape(.rect(cornerRadius: 5))
                            } else { Image(FileIcon.symbol(url)).frame(width: 28, height: 28) }
                            Text(url.lastPathComponent).lineLimit(1)
                            Button("Remover \(url.lastPathComponent)", image: .close) { pane.attachments.removeAll { $0 == url } }
                                .labelStyle(.iconOnly).buttonStyle(.borderless).font(.system(size: 9, weight: .bold))
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.quaternary, in: .rect(cornerRadius: 10))
                    }
                }
            }
            .scrollIndicators(.hidden)
            Button("Inserir") { if pane.insert(files: pane.attachments) { pane.attachments = [] } }.buttonStyle(.borderedProminent)
        }
    }

    private func voice(_ dictation: Dictation) -> some View {
        HStack(spacing: 12) {
            if let error = dictation.error {
                Text(error).foregroundStyle(.muted)
            } else {
                HStack(spacing: 2) {
                    ForEach(Array(dictation.levels.enumerated()), id: \.offset) { Capsule().fill(.tint).frame(width: 2, height: 3 + CGFloat($1) * 22) }
                }
                .frame(height: 26).accessibilityHidden(true)
                Text(dictation.text.isEmpty ? "Ouvindo…" : dictation.text).foregroundStyle(dictation.text.isEmpty ? .secondary : .primary).lineLimit(4)
            }
            Spacer()
            Button("Cancelar") { pane.endDictation(insert: false) }
            Button("Inserir") { pane.endDictation(insert: true) }.buttonStyle(.borderedProminent).disabled(dictation.text.isEmpty)
        }
    }
}

extension Pane {
    /// Escreve no campo de quem está no painel: a entrada do app ou o agente. Nunca envia.
    @discardableResult
    func insert(_ text: String, forAgent: Bool = false) -> Bool {
        let text = Destination.printable(text)
        if showsEntry { entry.insert(text, forAgent: forAgent); return true }
        guard agent != nil else { return false }
        terminal.paste(text)
        terminal.window?.makeFirstResponder(terminal)
        return true
    }

    func insert(files: [URL]) -> Bool { insert(files.map(\.path.shellEscaped).joined(separator: " ") + " ") }

    func chooseAttachment() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(filePath: directory)
        if panel.runModal() == .OK { attach(panel.urls) }
    }

    func attach(_ urls: [URL]) {
        attachmentError = nil
        attachments += urls.filter { !attachments.contains($0) }
    }

    func attachPasteboard() {
        let pasteboard = NSPasteboard.general
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty { attach(urls); return }
        guard let image = NSImage(pasteboard: pasteboard), let data = image.tiffRepresentation.flatMap(NSBitmapImageRep.init)?.representation(using: .png, properties: [:]) else {
            attachmentError = "A área de transferência não tem imagem nem arquivo."
            return
        }
        let file = Self.newAttachment("colado")
        do { try data.write(to: file); attach([file]) } catch { attachmentError = error.localizedDescription }
    }

    /// Usa a captura do próprio macOS, com a pessoa escolhendo a área.
    func captureScreen() {
        let file = Self.newAttachment("captura"), process = Process()
        process.executableURL = URL(filePath: "/usr/sbin/screencapture")
        process.arguments = ["-i", file.path]
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor in if FileManager.default.fileExists(atPath: file.path) { self?.attach([file]) } }
        }
        do { try process.run() } catch { attachmentError = error.localizedDescription }
    }

    /// Na pasta temporária, que o macOS limpa sozinho.
    private static func newAttachment(_ name: String) -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "anexos")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return folder.appending(path: "\(name)-\(Date.now.formatted(.verbatim("\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)", timeZone: .current, calendar: .current))).png")
    }

    func startDictation() {
        let dictation = Dictation()
        self.dictation = dictation
        Task { await dictation.start() }
    }

    func endDictation(insert accepted: Bool) {
        guard let dictation else { return }
        dictation.stop()
        self.dictation = nil
        if accepted { insert(dictation.text) }
    }
}
