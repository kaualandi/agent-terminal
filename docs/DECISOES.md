# Decisões técnicas

O porquê de cada escolha do Epicteto. O andamento por fase, com as evidências, está em [`GOAL.md`](../GOAL.md).

## Por que não usar só o Warp

Em 22/12/2026, o Warp 0.2026.12.09, aberto há 7 dias com 8 shells, ocupava 790 MB, com pico de 3,4 GB. Cerca de 567 MB estavam no heap. O que ocupa esse heap não foi investigado.

A memória dos próprios agentes não muda com o terminal: 8 processos `claude` somavam cerca de 1,2 GB residentes.

## Stack (a validar na Fase 0 do [`GOAL.md`](../GOAL.md))

- **Interface:** SwiftUI, macOS 26 ou superior, com Liquid Glass nativo. AppKit só para a superfície do terminal, o editor de texto, o painel da ilha e o ícone da barra de menus.
- **Terminal:** `libghostty`, para emulação e renderização na GPU. A API ainda muda, então fica fixada em um commit e isolada em um módulo.
- **Sem fork do Warp:** são cerca de 71 MB de código Rust, e quase tudo é AGPL v3. Só `warpui` e `warpui_core` são MIT.

## Comando ou linguagem natural

- Se a primeira palavra existe no shell (comando, alias, função, builtin ou caminho), roda como comando. Caso contrário, abre `claude "<texto>"`, passando o texto como um argumento único e escapado.
- O Claude abre sempre interativo, no próprio terminal da sessão, como se a pessoa tivesse digitado o comando. As únicas exceções estão em "Claude em segundo plano".
- Exceção para erros de digitação: uma palavra só, ou texto com sintaxe de shell (`|`, `>`, `--opção`), continua indo para o shell.
- Casos ambíguos, como "make o botão azul", são resolvidos pelo indicador e pelo atalho de troca.
- Não copiar o detector do Warp: as listas de palavras do heurístico são em inglês, e o código é AGPL.

## Claude em segundo plano

O Claude só roda headless (`claude -p`) em dois casos, e sempre por uma ação da pessoa: um clique, ⌘J ou o Return na barra com o destino Claude.

**Resolver um erro neste Mac**

- Quando um comando falha, o app oferece "Resolver". Nada é enviado ao Claude antes do clique.
- O Claude recebe o comando, o código de saída e o fim da saída, que podem conter senhas ou chaves.
- Ele só lê e propõe. A mudança aparece por inteiro, como diff ou comando, e só acontece com "Executar". Dá para ajustar o texto antes ("Editar antes") ou recusar ("Descartar").
- "Executar" vale para aquela mudança e para repetir, uma vez, o comando que falhou, que também aparece no cartão. Outra mudança é outra proposta.
- "Desfazer edição" devolve os arquivos, mas não o que o comando repetido fez.

**Mexer no servidor**

- O Claude roda neste Mac e não recebe nenhuma ferramenta dele. Só pede comandos ao app, que os roda por uma segunda conexão SSH. Ela precisa de chave, porque não há onde digitar senha.
- Leituras simples (`df`, `ls`, `systemctl status`) rodam direto, e o conteúdo lido vai para o Claude.
- Cada comando que muda algo pede aprovação, com o comando inteiro e o nome do servidor à vista. Na dúvida se um comando muda algo, pede.
- Falha, tempo esgotado ou conexão encerrada nunca contam como aprovação.

Resumos, títulos e qualquer outro recurso do app continuam sem execução headless. O Codex também: nada de `codex exec`.

## Hooks do Claude

- São do app, em `App/Resources/shell/claude-settings.json`, e entram por `--settings` só nas sessões do Epicteto. Não há plugin para instalar.
- Falam o protocolo do [`claude-code-warp`](https://github.com/warpdotdev/claude-code-warp): OSC 777 com título `warp://cli-agent` e o mesmo JSON. Assim o mesmo leitor serve ao Codex, que ainda usa o `codex-warp` se a pessoa o instalou.
- Um filtro do jq, `claude-events.jq`, monta o evento. O `/usr/bin/jq` vem no macOS desde o 15, então não precisa do Homebrew.
- A sequência sai pelo campo `terminalSequence`, que o próprio Claude Code escreve no terminal. Os hooks não têm `/dev/tty` ("Device not configured" no 2.1.358). Isso exige o Claude Code 2.1.335 ou mais novo, a primeira versão com o evento `Interrupt`.
- Eventos: prompt enviado, ferramenta concluída, permissão pedida, aguardando resposta, fim, falha e interrupção. O fim usa o `last_assistant_message` do próprio hook, sem ler o transcript.
- O início sai da função `claude` do shell, com o `$PWD` de `cd pasta && claude`. Um hook `SessionStart` rápido não serve: o Claude Code descarta o `terminalSequence` que chega antes de a tela dele abrir.
- O terminal define `WARP_CLI_AGENT_PROTOCOL_VERSION=1` para o Codex. No Claude, a variável vai vazia, e o `claude-code-warp`, se instalado, fica quieto em vez de repetir cada evento.
- O canal só vai do Claude para o terminal. A notificação do macOS abre a sessão. Para aprovar pela ilha, é preciso o hook de permissão (ver "Ilha no notch").

## Atalhos

| Atalho | Ação |
|---|---|
| ⌘K | Limpa o terminal |
| ⌘T | Nova aba: shell na mesma pasta, sem perguntar nada |
| ⌘D / ⌘⇧D | Divide à direita / abaixo |
| ⌘W | Fecha o painel em foco. Se houver processo rodando, confirma antes |
| ⌘N | Nova sessão, com escolha de agente, projeto e worktree |
| ⌘1 a ⌘9 | Vai para a sessão |
| ⌘⇧A | Vai para a sessão que está aguardando |
| ⌘P / ⌘⇧P | Abre arquivo / paleta de comandos |
| ⌘S | Salva o arquivo aberto |
| ⌘F / ⌃R | Busca na sessão / no histórico |
| ⌘I | Troca o destino da entrada entre Comando e Claude |
| ⌘J | Resolve com o Claude o último comando que falhou |
| Espaço | Espiada no arquivo selecionado na árvore |

- Cada aba é um item em "Sessões" na sidebar. Não existe uma segunda barra de abas no topo.
- Com o Claude aberto, ⌘K limpa só o histórico de rolagem e redesenha a tela. Nunca envia `/clear`, que apagaria o contexto da conversa.

## Restauração ao reabrir

- Voltam sozinhos, sem perguntar: janela, projetos, abas, ordem, divisões, pasta de cada painel, arquivos abertos e o foco.
- O estado é salvo a cada mudança, então também sobrevive a travamento e reinício do Mac.
- Agentes não são reabertos. O painel volta como shell na mesma pasta. Sessão SSH volta como shell local, sem reconectar.
- Só some o que a pessoa fechou de propósito, com ⌘W.
- O texto antigo do terminal não volta na V1. O histórico de comandos continua disponível.

## Visualizador de arquivos

- A V1 edita qualquer arquivo de texto puro: Markdown, txt, código, JSON, YAML, `.env`, logs. A detecção é pelo conteúdo, não pela extensão.
- É um editor simples, com o componente de texto nativo do macOS: digitar, desfazer, buscar e salvar. Sem LSP, autocomplete de código ou formatação. Para isso, "Abrir no editor".
- Salvar é explícito, com ⌘S, e preserva codificação e quebras de linha. Fechar com mudanças pede confirmação.
- Se o arquivo mudar no disco: sem edição pendente, recarrega sozinho; com edição pendente, pergunta. Nunca sobrescreve em silêncio, nem o texto da pessoa nem o do Claude.
- Imagem, PDF e o resto pelo Quick Look do macOS.
- Arquivo muito grande abre em partes e somente leitura, e fechar a aba libera a memória.
- Markdown é conteúdo não confiável: não executa HTML nem scripts, e não baixa imagens remotas sozinho.

## Modo cafeína

- Três opções: desligado, inteligente e ligado.
- Usa a API de energia do macOS (`IOPMAssertion`, tipo `PreventUserIdleSystemSleep`). Impede a hibernação por inatividade, mas a tela pode apagar.
- **Limite:** não impede o Mac de dormir ao fechar a tampa.
- **Inteligente:** fica ativo enquanto ao menos um agente estiver trabalhando. Um shell comum rodando não conta.
- O estado vem dos eventos do agente: "prompt enviado" e "ferramenta concluída" ativam; "fim", "falha" e o encerramento do processo liberam. Se o "fim" informar tarefas em segundo plano pendentes, continua ativo.
- Agente esperando resposta não conta como trabalhando. A liberação tem 5 minutos de folga, para dar tempo de responder.
- Interrupção com Esc: vem do evento `Interrupt` do Claude Code, pelos hooks do app.
- Proteção contra evento perdido: 10 minutos sem nenhuma saída no terminal também liberam.
- Os hooks do app cobrem só o Claude Code. Para o Codex, usar os [hooks do próprio Codex](https://learn.chatgpt.com/docs/hooks), que a pessoa precisa revisar e aprovar uma vez em `/hooks`.
- Se o app fechar ou travar, o macOS libera o bloqueio sozinho.

## Ilha no notch

- Referência de interação: [Openbar](https://github.com/wrr-studio/Openbar). É GPL v3, então serve de inspiração, não de código.
- Janela `NSPanel` sem ativação, acima da barra de menus. Nunca rouba o foco do teclado de outro app.
- A posição do notch vem de `NSScreen` (`safeAreaInsets` e áreas auxiliares do topo). Sem notch, vira uma cápsula no topo.
- **Aprovar pela ilha:** um hook `PermissionRequest` nosso, para Claude Code e Codex, conversa com o app por socket local e devolve permitir ou negar.
- Permitir e Negar só por clique. Sem atalho global e sem "Sempre permitir" na ilha, para evitar aprovação acidental.
- Se o app não responder, o hook sai sem decidir, e o agente pergunta no terminal. Nunca aprova por falha ou tempo esgotado.
- **Responder:** o texto é escrito no terminal da própria sessão.
- Não abre sozinha se a sessão já estiver visível e em foco. Com a ilha ativa, a notificação do macOS equivalente não é enviada.
- **A validar:** se o Claude Code mostra o pedido no terminal enquanto o hook espera, e o que acontece quando ele sai sem decidir. O tempo limite padrão de hooks de comando é de 600 segundos.

## Tipografia

- **Interface:** SF Pro, a fonte do sistema.
- **Terminal, código e diff:** Fira Code, embutida no app (licença OFL), com ligaduras ativas por padrão e opção de desligar nos ajustes.
- A ligadura é só visual: copiar, buscar e selecionar usam os caracteres originais, e cada um continua ocupando a sua célula.

## Outros

- Voz: framework Speech do macOS.
- Notificações: UserNotifications.
- Servidor: injetar um script de integração no shell remoto, a mesma ideia do Warpify.
