import Foundation

/// Regras da integração com um shell remoto, digitada na própria conexão SSH.
public enum RemoteShell: String, Sendable {
    case zsh, bash

    /// Onde a linha de ativação avisa que está pronta para receber o script.
    public static let channel = "epicteto://ssh"

    /// Lê o script com o eco desligado e o executa na memória. O espaço inicial mantém a linha fora do histórico.
    public static let loader = #" stty -echo;printf "\33]777;notify;epicteto://ssh;${ZSH_VERSION:+zsh}${BASH_VERSION:+bash}\7";IFS= read -rd . x;stty echo;eval "$(printf %s "$x"|base64 -d)""# + "\r"

    /// Linhas curtas, porque o terminal só aceita 1024 bytes por linha neste modo.
    public static func payload(_ script: String) -> String {
        Data(script.utf8).base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed]) + "\n.\n"
    }

    /// Teclas diferentes das locais. Se a conexão cair, o shell deste Mac não reconhece o comando do servidor.
    public func submission(of command: String) -> String { "\u{1b}[9002~" + ShellEvent.encode(command) + ";" + (self == .bash ? "\r" : "") }
    public static func listing(of directory: String) -> String { "\u{1b}[9003~" + ShellEvent.encode(directory) + ";" }

    /// Uma conexão aberta pela pessoa, com o que é preciso para chegar de novo ao mesmo servidor.
    public struct Connection: Equatable, Sendable {
        public let host, destination: String
        /// Só opções de endereço, chave e configuração. Túneis e agente repassado ficam de fora.
        public let options: [String]
    }

    /// Lê uma linha do `ssh`. `nil` quando ela roda um comando em vez de abrir um shell.
    public static func connection(arguments: [String]) -> Connection? {
        let withValue = Set("BbcDEeFIiJLlmOoPpQRSWw"), kept = Set("BbcFIiJlmop")
        var rest = arguments.dropFirst(), destination: String?, options: [String] = []
        while let argument = rest.popFirst() {
            if argument == "--" { continue }
            guard argument.hasPrefix("-"), argument.count > 1 else {
                if destination != nil { return nil }
                destination = argument
                continue
            }
            for (index, flag) in argument.dropFirst().enumerated() {
                if "NTGVWO".contains(flag) { return nil }
                if "46".contains(flag) { options.append("-\(flag)") }
                if withValue.contains(flag) {
                    let value = index == argument.count - 2 ? rest.popFirst() : String(argument.dropFirst(index + 2))
                    if let value, kept.contains(flag) { options += ["-\(flag)", value] }
                    break
                }
            }
        }
        return destination.map { destination in
            let host = destination.hasPrefix("ssh://") ? String(destination.dropFirst(6).prefix { $0 != ":" && $0 != "/" }) : destination
            return Connection(host: Destination.printable(host.split(separator: "@").last.map(String.init) ?? host), destination: destination, options: options)
        }
    }
}
