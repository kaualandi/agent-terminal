import Core
import SwiftUI

/// Preferências de aparência. As demais ficam com quem as usa: ilha, cafeína e servidores.
@MainActor @Observable
final class Preferences {
    static let shared = Preferences()
    var ligatures = UserDefaults.standard.object(forKey: "ligatures") as? Bool ?? true {
        didSet { UserDefaults.standard.set(ligatures, forKey: "ligatures"); onChange() }
    }
    @ObservationIgnored var onChange: () -> Void = {}
}

extension NSFont {
    /// Fonte de código do app, com ou sem ligaduras.
    @MainActor static func code(_ size: CGFloat) -> NSFont {
        let font = NSFont(name: "Fira Code", size: size)!
        guard !Preferences.shared.ligatures else { return font }
        let off = [(kContextualAlternatesType, kContextualAlternatesOffSelector), (kLigaturesType, kCommonLigaturesOffSelector)]
        let features = off.map { [NSFontDescriptor.FeatureKey.typeIdentifier: $0.0, .selectorIdentifier: $0.1] }
        return NSFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: features]), size: size) ?? font
    }
}

extension Font {
    @MainActor static func code(_ size: CGFloat) -> Font { Font(NSFont.code(size)) }
}

/// Janela de ajustes, em ⌘,.
struct SettingsView: View {
    let model: AppModel
    @State private var servers = Remote.always.sorted()

    var body: some View {
        @Bindable var island = model.island
        @Bindable var caffeine = model.caffeine
        @Bindable var preferences = Preferences.shared
        @Bindable var app = model
        @Bindable var capsLight = model.capsLight
        Form {
            Section("Agentes") {
                Toggle(isOn: $island.isEnabled) {
                    Text("Ilha no topo da tela")
                    Text("Mostra quem precisa de você e permite responder sem trocar de app. Desligada, o app usa as notificações do macOS.")
                }
                Picker(selection: $caffeine.mode) {
                    ForEach(Caffeine.Mode.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Text("Modo cafeína")
                    Text(caffeine.mode.explanation)
                }
                Picker(selection: $app.freezeAfter) {
                    ForEach([15, 30, 60, 0], id: \.self) { Text($0 == 0 ? "Nunca" : $0 == 60 ? "Depois de 1 h" : "Depois de \($0) min").tag($0) }
                } label: {
                    Text("Congelar Claude ocioso")
                    Text("Encerra o Claude parado há esse tempo, fora de vista e sem tarefas pendentes, e libera a memória. Retomar continua a conversa de onde parou.")
                }
                if capsLight.isAvailable {
                    Toggle(isOn: $capsLight.isEnabled) {
                        Text("Avisar pela luz do Caps Lock")
                        Text("Pisca devagar enquanto um agente trabalha e duas vezes seguidas quando um precisa de você. Com o Caps Lock ligado, a luz continua mostrando o Caps Lock.")
                    }
                }
            }
            Section("Texto") {
                Toggle(isOn: $preferences.ligatures) {
                    Text("Ligaduras")
                    Text("Junta sinais como => e != em um só desenho.")
                }
                LabeledContent("Exemplo") { Text("a => b != c && d >= 0").font(.code(13)) }
            }
            Section("Servidores com recursos sempre ativos") {
                ForEach(servers, id: \.self) { server in
                    LabeledContent { Button("Remover") { servers.removeAll { $0 == server }; Remote.always = Set(servers) } } label: { Label(server, image: "dns") }
                }
                if servers.isEmpty { Text("Nenhum. Escolha “Sempre neste servidor” ao conectar por SSH.").foregroundStyle(.muted) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { servers = Remote.always.sorted() }
    }
}
