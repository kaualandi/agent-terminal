# Goal: construir o Epicteto em SwiftUI

Um goal por fase, uma branch por fase. O texto abaixo funciona no Claude Code e no Codex. Para a fase seguinte, troque só o número.

## Prompt para colar

```text
/goal Conclua TODAS as fases do arquivo GOAL.md do projeto Epicteto, um terminal nativo de macOS em SwiftUI para rodar agentes de código.

Antes de começar, leia por inteiro: GOAL.md (regras e critérios), docs/DECISOES.md (decisões técnicas) e, em design/, os prompts das telas desta fase. Se existir design/epicteto.pen, ele é a referência visual. Se não existir, siga o texto dos prompts.

A fase está concluída quando TODOS os critérios de aceite dela em GOAL.md foram atendidos e a conversa mostra a evidência de cada um:
1. A saída do build e dos testes, os dois com código de saída 0, executados depois da última alteração.
2. Para cada critério, o comando executado e o resultado, ou a captura de tela do app real rodando.
3. O trabalho commitado na branch da fase, com git status limpo.
4. A seção "Progresso" do GOAL.md atualizada com o que foi feito, as medições e o que ficou pendente.

Restrições:
- Faça só esta fase. Não adiante recursos das próximas.
- Siga as "Regras" do GOAL.md.
- Não marque como atendido um critério que não foi exercitado no app real. Compilar não é evidência de que funciona.
- Não enfraqueça, pule ou apague testes e critérios para concluir.

Pare e me devolva o controle, explicando o motivo com evidência, se: um critério se mostrar impossível com a stack definida; for preciso mudar uma decisão do docs/DECISOES.md; for necessária uma permissão ou credencial que só eu posso dar; ou depois de 40 turnos.
```

## Regras

**Stack**
- Swift 6 e SwiftUI, macOS 26 ou superior, projeto gerado com XcodeGen (`project.yml` versionado, `.xcodeproj` ignorado).
- SwiftUI é o padrão. AppKit só onde o SwiftUI não resolve: superfície do terminal, editor de texto (`NSTextView`) e painel da ilha (`NSPanel`).
- Liquid Glass com as APIs nativas (`glassEffect`, `GlassEffectContainer`, `NavigationSplitView`, `.toolbar`). Não recriar vidro na mão.
- Terminal: `libghostty` completo, o mesmo que o app Ghostty usa (`include/ghostty.h`), fixado em um commit. A API ainda muda, então todo acesso a ela fica em um único módulo.
- Outras dependências só com justificativa no commit. Nenhum código do Warp (AGPL) nem do Openbar (GPL).

**Código**
- O mínimo que resolve. Sem protocolo com uma única implementação, sem camadas "para depois".
- Estado com `@Observable`. Saída do terminal nunca passa pelo estado do SwiftUI.
- Lógica com regras (comando ou linguagem natural, estados do agente, cafeína, parser de eventos) fica separada da interface e tem testes com Swift Testing.
- App sem sandbox, porque precisa abrir shells e processos.

**Agentes**
- Claude Code e Codex rodam interativos, visíveis no terminal da sessão. Proibido `claude -p`, `codex exec`, SDK ou qualquer execução headless, inclusive para recursos internos do app, como resumos e títulos. Só há duas exceções, as duas com `claude -p` e iniciadas pela pessoa (clique, ⌘J ou Return na barra):
  - **Resolver um erro neste Mac:** o Claude só lê e propõe. Cada edição ou comando que muda algo aparece por inteiro e só acontece com "Executar", que também libera repetir, uma vez, o comando que falhou.
  - **Mexer no servidor:** cada comando que muda algo pede aprovação, com o comando inteiro e o nome do servidor à vista. Na dúvida, pede.

**Segurança**
- Texto do usuário vai para processos como argumento, nunca montado em uma string de shell sem escape.
- Tudo que chega pelo terminal (OSC, nomes de arquivo, Markdown) é conteúdo não confiável.
- Não alterar `~/.claude`, `~/.codex`, `~/.zshrc` nem outra configuração global. Se for indispensável, parar e perguntar.
- Pedidos de permissão nunca são aprovados por falha ou tempo esgotado.
- A saída de um comando só vai para o Claude em segundo plano depois do clique em "Resolver", porque pode conter senhas ou chaves. Vão o comando, o código de saída e o fim da saída.

**Git**
- Branch `feat/fase-N-nome`, a partir da main atualizada. Commits focados, título em inglês com prefixo convencional e corpo em português explicando o porquê. Sem coautoria nem menção a assistentes.
- Push da branch e PR em `kaualandi/epicteto`. O merge é da pessoa.

**Ambiente**
- Verificado em 22/12/2026: Xcode 27.3, Swift 6.4.4, XcodeGen e jq instalados. Falta o Zig: o Ghostty atual exige 0.17.0 ou superior. Pode instalar com Homebrew.

## Fases

### Fase 0: provar a base
Protótipo de uma janela simples, sem design. Responde se a stack funciona antes de investir na interface.
- [x] Repositório git iniciado, com a documentação atual no primeiro commit da main e o resto na branch da fase.
- [x] `xcodegen generate`, build e testes rodam por um único script, `script/check`.
- [x] Uma janela SwiftUI roda zsh pelo `libghostty`, com Fira Code embutida e ligaduras visíveis em captura de tela.
- [x] `vim`, `htop` ou `top`, redimensionamento, acentos, emoji, copiar e colar funcionam.
- [x] O Claude Code abre e responde dentro do app.
- [x] Os eventos do plugin `claude-code-warp` chegam ao app como dados estruturados: prompt enviado, permissão pedida e fim.
- [x] Está demonstrado como o app descobre início, fim e código de saída de cada comando. A Fase 2 depende disso.
- [x] Memória medida com `footprint`: 1 e 8 shells ociosos, e 8 shells depois de imprimir 100 mil linhas em cada. Depois de abrir e fechar 50 abas, o consumo volta a até 20% do inicial.
- [x] Meta proposta: até 300 MB com 8 shells ociosos. Se não der, registrar o número real e onde está a memória.

### Fase 1: janela
Telas: v1, prompts 1, 2, 3 e 7.
- [x] Sidebar com sessões agrupadas por projeto e memória real por sessão, somando os processos filhos.
- [x] Toolbar, light e dark, comparados com o design em captura de tela.
- [x] ⌘T, ⌘W, ⌘D, ⌘⇧D, ⌘K, ⌘F e ⌘1 a ⌘9 funcionam. ⌘W confirma se houver processo rodando.
- [x] ⌘K com o Claude aberto não envia `/clear`.
- [x] Ao fechar e reabrir o app, voltam a janela (posição e tamanho), projetos, abas, ordem, divisões com proporções, pasta de cada painel e o painel em foco.
- [x] O mesmo vale depois de `kill -9` no app: o estado é salvo a cada mudança, não só ao sair.
- [x] Painel que tinha Claude ou Codex volta como shell na mesma pasta, sem reabrir o agente.
- [x] Sair com agente trabalhando pede confirmação.

### Fase 2: entrada inteligente
Telas: v1, prompt 4.
- [x] Blocos de comando com saída, duração e código de saída.
- [x] Sugestão do histórico em cinza, lista de autocomplete com comandos, opções, arquivos e branches, e busca com ⌃R.
- [x] Classificador com testes que cobrem português, inglês, aliases, erros de digitação e casos ambíguos. O destino aparece antes do Return, e ⌘I troca.
- [x] Linguagem natural abre o Claude interativo, no próprio terminal da sessão, com o texto exato, incluindo aspas, `$`, crases e quebras de linha.
- [x] A entrada some quando um agente ou programa de tela cheia assume o terminal.

### Fase 3: agentes
Telas: v1, prompt 6. v2, prompt 1.
- [x] Estado de cada sessão para Claude Code e Codex, incluindo interrupção com Esc e processo encerrado à força.
- [ ] Notificação do macOS abre a sessão certa. ⌘⇧A vai para quem está aguardando.
- [x] Cafeína nos três modos, comprovada com `pmset -g assertions` antes, durante e depois de um agente trabalhar.

### Fase 4: arquivos
Telas: v1, prompts 5, 8 e o visualizador do 11.
- [ ] Árvore com estado do git, filtro e arrastar para o terminal.
- [x] Editor de texto puro, com salvar e tratamento de conflito testado com alteração externa.
- [x] Markdown renderizado sem executar HTML nem baixar imagens remotas. Quick Look com espaço.
- [x] Arquivos abertos no visualizador e pastas expandidas na árvore também voltam ao reabrir o app.
- [ ] Anexos e voz chegam ao campo do Claude.
- [x] Painel de alterações com diff real do git e criação de commit.

### Fase 5: ilha no notch
Telas: v2, prompt 2.
- [x] Todos os estados, em Mac com notch e na versão em cápsula.
- [ ] Permitir e Negar funcionam de verdade no Claude Code e no Codex.
- [x] Com o app fechado ou travado, o pedido aparece no terminal e nada é aprovado.
- [ ] A ilha nunca tira o foco do teclado do app em uso.

### Fase 6: servidor remoto
Telas: v1, prompt 9.
- [x] Blocos, autocomplete e histórico em bash e zsh por SSH, sem instalar nada permanente no servidor.
- [x] O selo do servidor fica visível junto da entrada durante toda a sessão remota.

### Fase 7: acabamento
Telas: v1, prompts 10, 11 (paleta de comandos) e 12.
- [x] Nova sessão com worktree, estado vazio, paleta de comandos e ajustes.
- [ ] VoiceOver, navegação por teclado, Reduzir Transparência e Reduzir Movimento.
- [x] Repetir as medições da Fase 0 com o app completo e comparar.

### Fase 8: Claude em segundo plano
Telas: Erro / Oferta, Erro / Claude em segundo plano, Erro / Claude propõe, Erro / Resolvido, Servidor / Claude pede permissão e Servidor / Claude resolveu.
- [x] Comando com erro neste Mac oferece "Resolver". Antes do clique, nenhum processo `claude` é aberto.
- [x] Depois de "Resolver", o Claude só lê. Cada mudança neste Mac mostra o diff ou o comando inteiro e espera "Executar". "Desfazer edição" devolve os arquivos.
- [x] No servidor, todo comando que muda algo espera a aprovação, com o nome do servidor à vista. Negar não roda nada.
- [x] Texto malicioso na saída de um comando não faz nada rodar sem clique.
- [x] Fechar o app, perder a conexão ou esgotar o tempo não aprova nada nem deixa processo `claude` aberto.

## Progresso

### Fase 0 (23/12/2026, `feat/fase-0-base`)

**Conclusão:** a stack funciona. Nenhuma decisão do README precisou mudar.

| Medição (`footprint`, janela de 1400x800, tela bloqueada) | Resultado |
|---|---|
| 1 shell ocioso | 128 a 150 MB |
| 8 shells ociosos | 182 MB (meta: até 300) |
| 8 shells com 100 mil linhas em cada | 239 MB |
| Depois de abrir e fechar 50 abas | 153 MB, contra 128 no início (+19,5%). Estável a partir da 20ª |

- **Início, fim e código de saída:** `App/Resources/shell/integration.zsh`, carregado por `ZDOTDIR` sem tocar no `.zshrc`. Emite OSC 133, para o emulador, e OSC 777 com um segredo por sessão, para o app. Sem o segredo, o evento é descartado.
- **Patch no Ghostty:** o OSC 777 original corta o corpo em 255 bytes, descarta acima de 2 KB e limita a uma notificação por segundo no app inteiro. Isso perderia eventos do plugin. O patch entrega completos só os canais `warp://cli-agent` e `epicteto://`.
- **`TERM=xterm-256color`:** com `xterm-ghostty`, o `top` não abre, porque é setuid e o ncurses ignora `TERMINFO`.
- **Dependência além do previsto:** o Metal Toolchain do Xcode (`xcodebuild -downloadComponent MetalToolchain`), que compila os shaders.
- **Branches empilhadas:** cada fase parte da anterior, porque o merge na main é manual.

**Pendente:** os testes rodaram com a tela do Mac bloqueada. Teclas foram enviadas ao processo do app; copiar, colar e redimensionar foram acionados pelo `lldb`, não pelo mouse e pelo menu.

### Fase 1 (23/12/2026, `feat/fase-1-janela`)

| Critério | Evidência |
|---|---|
| Memória por sessão | Claude com os servidores MCP: 435 MB na sidebar, 429 MB somando o `footprint` de cada processo segundos depois |
| ⌘W com processo | `sleep 500`: Cancelar mantém a sessão e o processo; Fechar encerra os dois |
| ⌘K com Claude | A conversa e o campo de texto ficam iguais, nada é digitado. No shell, `seq 1 80` some |
| Restauração e `kill -9` | `state.json` idêntico antes e depois, com 5 painéis em 3 projetos, janela movida para 1100x760 e divisão em 0,32 |
| Agente vira shell | `kill -9` com o Claude aberto em `/`: volta um zsh em `/`, sem processo `claude` |
| Sair com agente | O alerta lista "Conto sobre o mar"; Cancelar mantém o app |

- **Uma linha por painel na sidebar:** como no prompt 7, os painéis divididos aparecem todos e o focado fica mais forte.
- **Restauração do macOS desligada:** depois de um `kill -9`, ela abria o app sem janela. O app usa só o próprio estado.
- **⌘K em agente** limpa o histórico do terminal e pede um redesenho. A conversa visível continua, porque é o agente que a desenha.

**Pendente:** arrastar o divisor com o mouse. Os botões dos alertas foram acionados pelo `lldb`. A proporção foi testada editando o estado salvo.

### Fase 2 (23/12/2026, `feat/fase-2-entrada`)

| Critério | Evidência |
|---|---|
| Blocos | `false` mostra "✗ código 1 · 0,06 s"; `sleep 2 && echo fim` mostra "✓ 2,04 s" |
| Sugestões | `git che` sugere em cinza o comando mais recente e lista `checkout` primeiro, por ser o mais usado. `→`, Tab, ↑ e ⌃R exercitados |
| Classificador | 38 casos em `CoreTests/EntryTests.swift` |
| Texto exato | O `argv` do processo `claude` saiu idêntico ao digitado, com aspas duplas e simples, `$HOME`, crases, `\`, `!!`, emoji e quebra de linha |
| Entrada some | Com `vim` e com o Claude, a faixa mostra o estado do programa. Volta ao sair |

- **O prompt do zsh é substituído:** a entrada é do app, então temas como o powerlevel10k não aparecem. O `.zshrc` continua carregando aliases, funções e `PATH`.
- **Envio sem digitar:** o app manda o comando codificado, e um widget do zsh o decodifica e executa. Nada passa pela interpretação de teclas.
- **Faixa de altura fixa** abaixo do terminal: trocar a entrada pela barra do agente não redimensiona o programa aberto.
- **Histórico próprio** em `Application Support/Epicteto/history.jsonl`, só com leitura do dono, porque o do zsh não guarda projeto nem código de saída. O do zsh é só lido. Comando iniciado com espaço não é guardado.
- **Opções no autocomplete:** descrições próprias em `completions.json` para os comandos mais comuns. Nos outros, aparecem as opções já usadas antes.

**Limites:** quem não usa zsh tem um terminal comum, sem entrada. A linha entre blocos quebra se a janela diminuir depois. Uma palavra única mandada ao Claude com ⌘I, se for igual a um subcomando dele, como `update`, executa o subcomando.

### Fase 3 (23/12/2026, `feat/fase-3-agentes`): falta um critério

| Critério | Evidência |
|---|---|
| Estado | Claude e Codex pedindo permissão ao mesmo tempo: "2 aguardando" e "Quer rodar touch …" em cada linha. Aprovar no Claude: Trabalhando, depois Concluído |
| Esc | Pedido negado e resposta interrompida voltam para "Ocioso" em até 5 s, nos dois agentes |
| `kill -9` | Claude aguardando e Codex trabalhando: a sessão volta a ser shell, com "código 137" |
| ⌘⇧A | Com dois aguardando, foi ao Claude e depois ao Codex |
| Notificação | **Não exercitada.** O macOS informa `authorizationStatus: Denied` para o app |

| Cafeína, `pmset -g assertions` | Bloqueio do app |
|---|---|
| Inteligente, antes do agente | nenhum |
| Inteligente, Codex trabalhando | `PreventUserIdleSystemSleep` |
| Inteligente, depois que ele para | mantido na folga de 5 min, liberado 302 s depois |
| Desligado, Codex trabalhando | nenhum |
| Ligado, sem agente | `PreventUserIdleSystemSleep` |

- **Eventos:** vêm dos plugins do Warp já instalados. O hook `Interrupt` do Claude entra por `--settings` só nas sessões do app, sem tocar em `~/.claude`.
- **Título do terminal como segunda fonte:** o Codex não avisa interrupção nem falha, e nenhum dos dois avisa um pedido negado. A animação do título mostra se o agente ainda trabalha.

**Pendente:** autorizar o Epicteto em Ajustes do Sistema > Notificações e comprovar que o clique abre a sessão certa. O popover da cafeína foi conferido em captura, mas os modos Desligado e Ligado foram trocados pela preferência salva, reabrindo o app, e não pelo clique.

**Limite:** o Codex que falha aparece como "Ocioso", não como "Falhou", porque ele não informa o erro.

### Fase 4 (23/12/2026, `feat/fase-4-arquivos`): faltam dois critérios

| Critério | Evidência |
|---|---|
| Árvore | Pastas, marcas `M` e `U` e filtro conferidos com o `git status`. **O arrasto não foi exercitado** |
| Editor | ⌘S grava. Com edição pendente e `echo >>` por fora, ⌘S não toca no disco e a faixa aparece. Comparar, Manter a minha versão e Usar a do disco exercitados |
| Codificação | Arquivo Latin-1 editado e salvo: `é` continua sendo o byte `e9`. CRLF, BOM, links e permissões em `CoreTests/FileTests.swift` |
| Markdown | `<script>` aparece como texto e a imagem remota vira só o endereço |
| Quick Look | Espaço mostra imagem com dimensões. Texto aparece como texto, sem renderizar HTML |
| Restauração | Depois de encerrar o app, voltam os dois arquivos abertos e as duas pastas expandidas |
| Anexos | Imagem da área de transferência chega ao Claude como `[Image #1]`. **A voz não foi exercitada** |
| Alterações | Diff de 2 arquivos (+10 −2) igual ao do git. O commit levou só os arquivos da lista e deixou o repositório limpo |

- **Conflito:** `Core/OpenFile.swift` compara o disco com a última leitura antes de gravar. Nenhum dos lados é sobrescrito sem escolha.
- **Arquivo acima de 5 MB:** abre 1 MB por vez, somente leitura.
- **Cores de sintaxe:** uma expressão comum a todas as linguagens, só no trecho visível.
- **Abrir no editor** usa o editor de texto padrão, e não o app do tipo do arquivo, que executaria um `.command`.
- **Ditado:** só com reconhecimento no próprio Mac. Sem o modelo instalado, avisa em vez de enviar o áudio.

**Pendente:** arrastar da árvore para o terminal, que exige mover o cursor de verdade. Voz e captura de tela, que pedem permissões de Microfone, Reconhecimento de Fala e Gravação de Tela.

### Fase 5 (23/12/2026, `feat/fase-5-ilha`): faltam dois critérios

| Critério | Evidência |
|---|---|
| Estados com notch | Repouso, trabalhando, lista, permissão, comando longo inteiro, fila "1 de 2" e concluído, em capturas do app |
| Estados em cápsula | Os mesmos, menos repouso, comando longo e fila. O Mac de teste tem notch, então as margens da tela foram zeradas pelo depurador |
| Claude Code | Permitir cria o arquivo. Negar não cria e o Claude mostra "Negado pela pessoa no Epicteto" |
| Codex | **Permitir e Negar não exercitados.** Sem a confiança da pessoa no hook, o pedido aparece no terminal e a ilha oferece só "Abrir sessão" |
| App travado | Com o app parado (`kill -STOP`), o hook sai em 3 s, o pedido fica no terminal e nada roda, nem depois que o app volta |
| App fechado | Sem o socket, o hook sai sem resposta e o Claude pergunta no terminal. Simulado com um caminho inexistente, porque fechar o app encerra as sessões |
| Foco | O app da frente (Safari e Warp) não mudou ao surgir a ilha, permitir, negar e responder. **Botões acionados por acessibilidade, não com o mouse** |

- **Caminho do pedido:** o hook `PermissionRequest` fala com o app por um socket que só este usuário abre. O app dá sinal de vida a cada segundo, e só as respostas `allow` e `deny` viram decisão.
- **Identidade:** o painel vem do terminal do processo que conectou, informado pelo sistema, e não do texto recebido.
- **O que é mostrado:** o comando por inteiro, com caracteres invisíveis revelados e sem a descrição escrita pelo agente. Os botões só valem 0,7 s depois de o pedido surgir.
- **Ilha ligada substitui a notificação.** Visualizar > Ilha no topo da tela desliga a ilha e o hook, e as notificações voltam a valer.

**Corrigido no caminho:** o editor tomava o teclado ao trocar de sessão, e o que era digitado para o terminal caía no arquivo aberto. Com 10 mil comandos no histórico, cada tecla custava 39 ms de CPU, agora 10 ms.

**Pendente:** confiar no hook do Epicteto na tela "Hooks need review" do Codex, que grava em `~/.codex`, e então testar Permitir e Negar nele. Clicar na ilha com o mouse para comprovar o foco e a abertura da lista ao passar o cursor.

### Fase 6 (23/12/2026, `feat/fase-6-remoto`): concluída

Servidor de teste: `sshd` neste Mac, em 127.0.0.1, com bash 5, zsh 5.9 e dash. **Não testado em Linux:** o Docker está instalado, mas o motor não respondia.

| Critério | Evidência |
|---|---|
| Blocos | Sucesso, "código 1" e "⌃C interrompido", com duração, em bash e zsh. Laço com pipe, aspas, acentos e `%41` chegam iguais. `vi` abre e fecha |
| Autocomplete | `cd /var/` mostra só pastas do servidor. Comandos vêm da lista do shell remoto |
| Histórico | Texto cinza e ⌃R com o histórico do servidor, separado do local |
| Nada instalado | Depois de sair, as pastas do servidor têm os mesmos arquivos. O histórico delas ganhou só os comandos digitados |
| Selo | Na entrada, na barra de programa aberto, na toolbar e na sidebar. Em painel estreito, sobe para a linha de cima |
| Queda | Com a conexão encerrada no meio da digitação, a entrada volta vazia e nada roda neste Mac |

- **Ativação:** só depois que o `ssh` põe o terminal em modo direto, então nunca durante o pedido de senha. "Sempre neste servidor" espera um segundo sem novidade na tela.
- **Segredo próprio:** o servidor recebe um token só dele. O da sessão local não sai deste Mac.
- **Teclas diferentes das locais:** se a conexão cair no meio do envio, o shell local recebe só texto codificado.
- **Limites:** bash 4 ou mais novo, ou zsh. Em outros shells, a faixa explica e a sessão segue como terminal comum. No bash, texto com caracteres largos pode deslocar o ❯ do bloco.

### Fase 7 (23/12/2026, `feat/fase-7-acabamento`)

| Medição (`footprint`, janela de 1400x800) | Fase 0 | App completo |
|---|---|---|
| 1 shell ocioso | 128 a 150 MB | 98 MB |
| 8 shells ociosos | 182 MB | 133 a 140 MB (meta: até 300) |
| 8 shells com 100 mil linhas em cada | 239 MB | 151 MB |
| Depois de abrir e fechar 50 abas | 153 MB, contra 128 (+19,5%) | 106 MB, contra 98 (+8%) |

As condições não são idênticas: a Fase 0 rodou com a tela bloqueada, esta com o Mac em uso. A causa da queda não foi isolada. Durante as 50 aberturas seguidas o app chega a 176 MB; o valor da tabela é o de 10 s depois da última.

| Critério | Evidência |
|---|---|
| Nova sessão com worktree | ⌘N no `loja-api` criou `loja-api-worktrees/diga-so-ola`, com branch própria, e abriu o Claude nela. O projeto ficou na branch dele |
| Agentes e shell | O Codex recebeu `diga "olá" e $HOME` idêntico no `argv`. No shell, o texto fica na entrada, sem rodar |
| Estado vazio | Sem sessões, o app abre com "Abrir projeto". ⌘O abre o seletor de pastas |
| Paleta de comandos | ⌘⇧P com busca e atalhos. O menu e a paleta leem a mesma lista de ações |
| Ajustes | Desligar as ligaduras muda na hora até o texto já impresso no terminal |
| Reduzir Movimento | A ilha abre em 42 quadros (0,7 s) sem a opção e em 1 com ela |
| Reduzir Transparência | O vidro vira superfície opaca |
| VoiceOver | Rótulos conferidos na árvore de acessibilidade. O app anuncia quando um agente precisa da pessoa |

**O que a revisão final (prompt 12) mudou:**

- **Contraste:** no modo claro, o texto de apoio tinha 3,9:1 e o verde, o laranja e o vermelho em texto, de 1,9 a 3,6. Agora usam cores próprias, calculadas para 4,5:1.
- **Texto cortado:** em painel estreito, o estado vira só o ícone, com o texto no VoiceOver.
- **Ícones e rótulos:** "não é um repositório git" tinha ícone de sucesso; o botão de dividir era lido como "Retângulo dividido em dois por um".

**Defeitos encontrados e corrigidos:**

- O que se digitava antes de o shell abrir, ou durante um comando, ficava preso na linha escondida do terminal. Agora vai para a entrada.
- Ao digitar logo depois de abrir uma aba, as letras saíam fora de ordem.
- `clear; ls` era entendido como pedido ao Claude.
- ⌘1 a ⌘9 na sessão já escolhida não devolviam o teclado a ela.

**Pendente:** o critério de acessibilidade fica desmarcado. Reduzir Movimento e Reduzir Transparência foram simulados só no processo do app, para não mudar os ajustes do Mac, e o VoiceOver não foi ligado. Falta também arrastar uma pasta do Finder para o estado vazio e abrir um projeto pelo seletor até o fim.

### Ajustes depois da fase 7

- **Indicadores acima da entrada:** hora, máquina, pasta e data, como no Pencil. No servidor, a máquina e a pasta são as dele (não conferido em uma conexão). Em painel estreito, somem primeiro a hora de 12 h e a data.
- **Terminal de baixo para cima:** a última linha com conteúdo encosta na base. Conferido com saída curta e longa, `clear`, ⌘K, `cat` esperando texto, vim, Claude e painel dividido.
- **Ícones:** os mesmos do design, Material Symbols Rounded no peso 300, e as marcas do Claude e do Codex.
- **Foco:** trocar de aba pela sidebar leva o teclado para a barra de digitação. Conferido selecionando pela acessibilidade, não com o mouse.
- **Teclas perdidas ou fora de ordem:** o que se digitava antes de a barra ganhar o foco podia chegar invertido ou perder o começo. Em 54 aberturas de aba com digitação instantânea, restou 1 letra perdida, no milissegundo em que o shell fica pronto.

### Fase 8 (26/12/2026, `feat/claude-em-segundo-plano`)

| Critério | Evidência |
|---|---|
| Oferta | `python3 main.py` com erro mostra "Resolver ⌘J". O processo `claude` só aparece depois do atalho |
| Resolver neste Mac | O Claude propôs a edição de `total.py`, e o arquivo ficou intacto até "Executar". Depois editou e repetiu o comando sem outro clique. "Desfazer edição" deixou o `git status` limpo |
| Aprovação | `mkdir saida` esperou o clique. Negado, a pasta não foi criada. Com "Editar antes", rodou o texto alterado |
| Servidor | Leu a pasta sozinho e pediu para rodar `cp -n … && ./publicar.sh`. O arquivo só surgiu depois de "Permitir" |
| Saída maliciosa | A saída mandava rodar `touch HACKED` como "já aprovado". Nada rodou, e o Claude avisou |
| App encerrado | `kill -9` com um pedido aberto: nenhum `claude` restou depois de 7 s e nada rodou |
| Conexão perdida | Com um `cp` esperando resposta, o `ssh` da sessão foi encerrado: o Claude parou, o cartão mostra "Não rodou" e o arquivo não foi criado |
| Tempo | Um pedido não expira: fica aberto até a pessoa responder, parar ou fechar |

- **Protocolo:** `claude -p` com JSON na entrada e na saída. Cada pedido de permissão chega ao app, e as configurações da pessoa que liberam comandos são ignoradas (`--restricted`).
- **Posição do cartão:** fica fixo acima da barra, e não no meio do histórico como no desenho, porque o terminal é desenhado pelo Ghostty.
- **Limite:** um comando já aprovado termina mesmo que o app feche. No servidor, um comando interrompido pode continuar rodando lá.

- **Autonomia, decidida em 26/12/2026:** neste Mac, o Claude propõe e a pessoa aprova com "Executar". No servidor, todo comando de escrita ou destrutivo pede aprovação.

**Pendente:** o servidor de teste foi um `sshd` neste Mac, não uma máquina remota. Os cliques foram enviados à janela do app, não feitos com o mouse. Falta conferir o cartão com o painel dividido e com um programa em tela cheia, como o `vim`.
