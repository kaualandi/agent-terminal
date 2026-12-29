<p align="center">
  <img src="docs/imagens/sessoes.svg" width="100%" alt="Quatro sessões, uma por rosto. Três estão de olhos abertos, trabalhando. A quarta pisca em laranja: precisa de você para rodar npm run db:migrate.">
</p>

# Epicteto

Terminal nativo de macOS para rodar vários agentes de código ao mesmo tempo. Enquanto o Claude Code e o Codex trabalham, o rosto fica de olhos abertos. Quando um deles precisa de você, o rosto pisca.

O nome vem do filósofo que separava o que depende de nós do que não depende. Este README segue a mesma regra:

| | |
|:-:|---|
| <img src="docs/imagens/depende.svg" height="36" alt="Rosto piscando"> | **Depende de você.** Aqui há algo para fazer ou decidir. |
| <img src="docs/imagens/nao-depende.svg" height="36" alt="Rosto de olhos abertos"> | **Não depende de você.** O app cuida disso, é só ler. |

> [!NOTE]
> Versão 0.1.0, em desenvolvimento e só em português. Veja [o que ainda não foi testado](#confiar).

<a id="instalar"></a>

## <img src="docs/imagens/depende.svg" height="28" align="center" alt="Depende de você:"> Instalar

**[Baixar a última versão](https://github.com/kaualandi/epicteto/releases/latest)**

Precisa de um Mac com Apple Silicon e macOS 26 ou mais novo.

<img src="docs/imagens/instalar.jpg" width="460" alt="Janela do instalador: o ícone do Epicteto à esquerda, a pasta Aplicativos na ponta de uma seta laranja e a frase Arrastar depende de você. Copiar, não.">

1. Na página da versão, em Assets, baixe o arquivo `.dmg` e abra.
2. Arraste o Epicteto para a pasta Aplicativos.
3. Abra o Epicteto por lá. Se o macOS avisar que ele veio da internet, clique em Abrir.
4. Ejete o disco no Finder.

O app não se atualiza sozinho. Para atualizar, feche o Epicteto, baixe a nova versão e arraste de novo. Suas sessões, histórico e preferências continuam.

### Ligar os agentes

O Claude Code e o Codex avisam o app sozinhos: os hooks vêm com o Epicteto e só valem nas sessões abertas nele, sem tocar em `~/.claude` nem em `~/.codex`. Valem no zsh, o shell padrão do macOS. Os plugins do Warp (`claude-code-warp` e `codex-warp`) não são mais usados. Se você os instalou para versões antigas, pode removê-los.

No Codex, o estado e os pedidos só chegam ao app depois que você confia nos hooks do Epicteto. Ao abrir, o Codex avisa que há hooks para revisar: abra `/hooks` e confie neles uma vez.

## <img src="docs/imagens/nao-depende.svg" height="28" align="center" alt="Não depende de você:"> O que ele faz sozinho

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/imagens/janela-escura.webp">
  <img src="docs/imagens/janela-clara.webp" alt="Janela principal: sessões agrupadas por projeto à esquerda, cada uma com estado e memória, e o Claude Code trabalhando à direita.">
</picture>

- **Mostra o estado de cada agente**: trabalhando, precisa de você, concluído, falhou ou ocioso. A memória aparece ao lado, somando os processos filhos.
- **Mantém o Mac acordado** só enquanto um agente trabalha, no modo cafeína Inteligente. Fechar a tampa ainda faz o Mac dormir.
- **Congela o Claude parado** para liberar memória. Depois de 30 minutos ocioso, fora de vista e sem tarefas em segundo plano, o app encerra o Claude e mostra Retomar, que abre a mesma conversa. O tempo muda nos Ajustes.
- **Volta como estava** depois de fechar, travar ou reiniciar: janela, projetos, abas, divisões, pastas e arquivos abertos. Os agentes voltam como shell na mesma pasta.
- **Leva os recursos para o servidor.** Por SSH, blocos de comando, autocomplete e histórico funcionam em zsh e bash 4 ou mais novo, sem instalar nada lá.

<sub>As imagens são do design, em <code>design/epicteto.pen</code>.</sub>

## <img src="docs/imagens/depende.svg" height="28" align="center" alt="Depende de você:"> Quando ele chama

<img src="docs/imagens/ilha.jpg" alt="A ilha aberta no notch, sobre o Safari, com o pedido do Claude para rodar npm run db:migrate e os botões Permitir, Negar e Abrir sessão.">

A ilha abre no notch, por cima de qualquer app. Em telas sem notch, vira uma cápsula no topo. Se você ligar nos Ajustes, a luz do Caps Lock também avisa: pisca devagar enquanto um agente trabalha e duas vezes seguidas quando um precisa de você.

| O que acontece | O que o app faz | O que fica com você |
|---|---|---|
| O agente pede permissão | Mostra o comando inteiro na ilha | Permitir ou negar, só com um clique |
| O agente termina | Mostra um resumo | Responder dali mesmo ou abrir a sessão |
| Um comando falha | Oferece "Resolver" | Clicar. Antes disso, nada vai para o Claude |
| O Claude propõe um conserto | Mostra o diff ou o comando inteiro | Executar, editar antes ou descartar |
| Um arquivo que você edita muda no disco | Avisa e não sobrescreve nada | Comparar e escolher a versão |

**Silêncio nunca vira um sim.** Se o app travar, fechar ou perder a conexão, nada é aprovado.

## <img src="docs/imagens/depende.svg" height="28" align="center" alt="Depende de você:"> Escrever

A mesma barra recebe comandos e pedidos. O destino aparece antes do Return, e <kbd>⌘I</kbd> troca.

| Você escreve | Vai para | Por quê |
|---|---|---|
| `git checkout main` | Shell | `git` existe no shell |
| `corrige o erro 500 no webhook` | Claude | `corrige` não é um comando |
| `gti` | Shell | Uma palavra só costuma ser erro de digitação |
| `gti commit --amend` | Shell | Tem sintaxe de shell |
| `make o botão azul` | Shell | `make` existe. Aqui, use <kbd>⌘I</kbd> |

O texto chega ao Claude exatamente como foi digitado, com aspas, `$` e quebras de linha.

### Atalhos

| Atalho | Ação |
|---|---|
| <kbd>⇧⌘A</kbd> | Ir para quem está aguardando |
| <kbd>⌘J</kbd> | Resolver o último erro com o Claude |
| <kbd>⌘I</kbd> | Trocar entre Comando e Claude |
| <kbd>⌘1</kbd> a <kbd>⌘9</kbd> | Ir para a sessão |
| <kbd>⇧⌘P</kbd> | Paleta de comandos |

<details>
<summary>Todos os outros</summary>

| Atalho | Ação |
|---|---|
| <kbd>⌘T</kbd> | Nova aba, na mesma pasta |
| <kbd>⌘N</kbd> | Nova sessão, com agente, projeto e worktree |
| <kbd>⌘O</kbd> | Abrir projeto |
| <kbd>⌘D</kbd> / <kbd>⇧⌘D</kbd> | Dividir à direita / abaixo |
| <kbd>⌘W</kbd> | Fechar o painel. Confirma se houver processo rodando |
| <kbd>⌘K</kbd> | Limpar o terminal. Com o Claude aberto, a conversa continua |
| <kbd>⌘F</kbd> / <kbd>⌃R</kbd> | Buscar na sessão / no histórico |
| <kbd>⌘P</kbd> | Abrir arquivo |
| <kbd>⌘S</kbd> | Salvar o arquivo |
| <kbd>Espaço</kbd> | Espiar o arquivo selecionado na árvore |

</details>

<a id="compilar"></a>

## <img src="docs/imagens/depende.svg" height="28" align="center" alt="Depende de você:"> Compilar

Só para quem quer mexer no código. Para usar, basta [instalar](#instalar).

Precisa de um Mac com Apple Silicon, macOS 26 ou mais novo e Xcode 27.

```sh
brew install xcodegen zig jq                      # o Zig precisa ser 0.17 ou mais novo
xcodebuild -downloadComponent MetalToolchain

git clone https://github.com/kaualandi/epicteto.git
cd epicteto
script/check
open build/Build/Products/Release/Epicteto.app
```

`script/check` baixa e compila o Ghostty, gera o projeto, compila o app e roda os testes. A primeira vez leva cerca de 20 minutos, quase todos no Ghostty.

## <img src="docs/imagens/nao-depende.svg" height="28" align="center" alt="Não depende de você:"> O que o Claude pode fazer

<img src="docs/imagens/proposta.webp" alt="Depois de um erro na migração, o Claude mostra o comando e o diff que propõe, com os botões Executar, Editar antes e Descartar.">

Os agentes rodam interativos, no terminal da sessão. O Claude só roda em segundo plano em dois casos, sempre depois de uma ação sua:

- **Resolver um erro neste Mac.** Ele recebe o comando, o código de saída e o fim da saída, que podem conter senhas. Lê e propõe, e a mudança só acontece com "Executar".
- **Mexer em um servidor.** Leituras simples rodam direto. Tudo que muda algo pede aprovação, com o comando inteiro e o nome do servidor à vista.

O app não altera `~/.claude`, `~/.codex` nem `~/.zshrc`.

## <img src="docs/imagens/nao-depende.svg" height="28" align="center" alt="Não depende de você:"> Quanto pesa

| Situação | Memória do app |
|---|--:|
| 1 shell ocioso | 98 MB |
| 8 shells ociosos | 133 a 140 MB |
| 8 shells com 100 mil linhas em cada | 151 MB |

<sub>Medido com <code>footprint</code> em 23/12/2026, janela de 1400 × 800. Os agentes são processos à parte e somam a memória deles.</sub>

<a id="confiar"></a>

## <img src="docs/imagens/depende.svg" height="28" align="center" alt="Depende de você:"> Antes de confiar

O que ainda não foi testado ou não funciona:

- **Codex pela ilha:** Permitir e Negar ainda não foram testados de ponta a ponta. Quando o Codex falha, ele aparece como ocioso.
- **Servidores:** testado com um `sshd` local, ainda não em uma máquina Linux.
- **Outros shells:** a barra inteligente depende do zsh. Nos demais, a sessão é um terminal comum.
- **Tema do prompt:** a barra substitui o prompt, então temas como o powerlevel10k não aparecem.
- **Notificações do macOS, ditado e VoiceOver:** existem, mas falta testar o fluxo completo.

A lista completa, com as evidências, está em [`GOAL.md`](GOAL.md#progresso).

## Mexer no código

| Pasta | O que tem |
|---|---|
| [`App/`](App) | Interface em SwiftUI, ilha, sessões e servidor de permissões |
| [`Core/`](Core) | Regras sem interface: destino do texto, estado dos agentes, cafeína, diff |
| [`CoreTests/`](CoreTests) | Testes dessas regras, com Swift Testing |
| [`Terminal/`](Terminal) | O único módulo que fala com o `libghostty` |
| [`design/`](design) | Telas no Pencil, ícone e prompts |

- [`docs/DECISOES.md`](docs/DECISOES.md): por que cada coisa é como é.
- [`GOAL.md`](GOAL.md): fases, regras do projeto e o que falta.
- [`THIRD_PARTY.md`](THIRD_PARTY.md): Ghostty, Fira Code, Material Symbols e suas licenças.

O Epicteto ainda não tem uma licença definida.
