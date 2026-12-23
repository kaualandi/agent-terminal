import SwiftUI
import Terminal

@main
struct AgentTerminalApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Agent Terminal", id: "main") {
            ContentView().environment(model)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Nova aba") { model.newTab() }.keyboardShortcut("t")
                Button("Fechar aba") { model.closeTab() }.keyboardShortcut("w")
            }
        }
    }
}
