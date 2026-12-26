import Core
import UserNotifications

/// Notificações do macOS. Uma por painel: a nova substitui a anterior.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    private var onOpen: (UUID) -> Void = { _ in }
    private var center: UNUserNotificationCenter { .current() }

    func start(onOpen: @escaping (UUID) -> Void) {
        self.onOpen = onOpen
        center.delegate = self
        let open = UNNotificationAction(identifier: "open", title: "Abrir sessão", options: .foreground)
        center.setNotificationCategories([UNNotificationCategory(identifier: "agent", actions: [open], intentIdentifiers: [])])
    }

    func update(_ pane: Pane, isWatching: Bool) {
        let message: (String, String)? = switch pane.activity {
        case .needsYou(let summary): ("\(pane.speaker) precisa de você", summary)
        case .finished: ("\(pane.kind) terminou", pane.title)
        case .failed(let error): ("\(pane.kind) parou com erro", error)
        case .idle, .working: nil
        }
        guard let message, !isWatching else { remove(pane.id); return }
        let content = UNMutableNotificationContent()
        content.title = message.0
        content.subtitle = pane.project
        content.body = message.1
        content.sound = .default
        content.categoryIdentifier = "agent"
        let request = UNNotificationRequest(identifier: pane.id.uuidString, content: content, trigger: nil)
        Task {
            // O macOS só pergunta na primeira vez, quando já existe um motivo para a pessoa aceitar.
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            try? await center.add(request)
        }
    }

    func remove(_ pane: UUID) { center.removeDeliveredNotifications(withIdentifiers: [pane.uuidString]) }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let id = UUID(uuidString: response.notification.request.identifier) else { return }
        await MainActor.run { onOpen(id) }
    }

    /// Com o app em outra sessão, a notificação ainda aparece.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
