import SwiftUI

/// Hora, máquina, pasta e data acima da entrada. No servidor, máquina e pasta são as dele.
struct Indicators: View {
    let pane: Pane

    var body: some View {
        TimelineView(.everyMinute) { context in
            let date = context.date
            // Sem espaço, some primeiro o que menos ajuda a saber onde o comando vai rodar.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { clock12(date); clock24(date); machine; folder; day(date) }.fixedSize()
                HStack(spacing: 8) { clock24(date); machine; folder; day(date) }.fixedSize()
                HStack(spacing: 8) { clock24(date); machine; folder }.fixedSize()
                HStack(spacing: 8) { machine; folder }.fixedSize()
                folder
            }
        }
        .frame(height: 24)
    }

    private func clock12(_ date: Date) -> some View { chip(Self.text(date, "hh:mm a", "en_US_POSIX").lowercased(), .time).accessibilityHidden(true) }
    private func clock24(_ date: Date) -> some View { chip(Self.text(date, "HH:mm", "en_US_POSIX"), .time) }
    private func day(_ date: Date) -> some View { chip(Self.text(date, "EEE d MMM yyyy", "pt_BR").replacing(".", with: ""), .day) }
    private var machine: some View { chip(pane.remote?.host ?? Self.host, .machine) }
    private var folder: some View {
        chip(pane.remote?.directory ?? (pane.directory as NSString).abbreviatingWithTildeInPath, .primary, symbol: "folder").help(pane.remote?.directory ?? pane.directory)
    }

    private func chip(_ text: String, _ color: Color, symbol: String? = nil) -> some View {
        HStack(spacing: 6) {
            if let symbol { Image(symbol).resizable().frame(width: 16, height: 16).accessibilityHidden(true) }
            Text(text).font(.code(13)).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(.quinary, in: .rect(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.separator) }
    }

    /// `ProcessInfo.hostName` consulta a rede e pode travar a interface.
    private static let host: String = {
        var name = [CChar](repeating: 0, count: 256)
        gethostname(&name, name.count - 1)
        return String(cString: name)
    }()

    private static func text(_ date: Date, _ format: String, _ locale: String) -> String {
        let formatter = DateFormatter()
        (formatter.locale, formatter.dateFormat) = (Locale(identifier: locale), format)
        return formatter.string(from: date)
    }
}
