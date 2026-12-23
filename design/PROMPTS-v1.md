# Agent Terminal: prompts para o Pencil

Terminal nativo de macOS para rodar vários agentes (Claude Code, Codex) ao mesmo tempo. Visual Liquid Glass, estrutura de janela do Finder.

**Como usar**

1. Crie um `.pen` novo e salve em `design/agent-terminal.pen`.
2. Cole um prompt por vez, na ordem, na mesma conversa. Espere terminar e revise antes do próximo.
3. Os prompts 1 a 3 são a base. Só siga para o 4 quando a janela principal estiver boa, porque as outras telas são cópias dela.
4. Se abrir uma conversa nova, cole o prompt 1 de novo com esta frase antes: "A base já existe no documento. Use como referência, não recrie."

---

## 1. Fundação

```text
Vamos desenhar um app nativo de macOS chamado Agent Terminal: um terminal para desenvolvedores que rodam vários agentes de código (Claude Code e Codex) em paralelo. A pergunta que a interface responde o tempo todo é: "qual agente precisa de mim agora?"

Neste passo, crie só as variáveis e um frame de referência chamado "Fundação". Não desenhe telas ainda.

DIREÇÃO
- Deve parecer um app feito pela Apple para o macOS atual. A referência estrutural é o Finder: sidebar flutuante, toolbar com controles agrupados em cápsulas, conteúdo como protagonista.
- Liquid Glass é um pedido explícito deste projeto. Use o efeito nativo do Pencil: effect { type: "glass" }, com refraction, depth, blur e tint. Não escreva shader e não simule com gradiente.
- Não é site, dashboard web nem app Electron. Nada de cards decorativos, gradiente roxo, neon, brilho nas bordas ou estética hacker.

REGRAS DO VIDRO
- Vidro só na camada de navegação e controle: sidebar, grupos da toolbar, entrada inteligente, barra do agente, popovers e paletas.
- Terminal, diff e listas de conteúdo ficam sobre fundo opaco. Legibilidade do código vem primeiro.
- Nunca coloque vidro sobre vidro. Dentro de um painel de vidro, seleção e hover são preenchimentos translúcidos simples.
- Nó com vidro não pode ter fill opaco. Para colorir, use o tint.
- Pontos de partida: sidebar com refraction 40, depth 16, blur 24; cápsulas com refraction 24, depth 8, blur 12. Ajuste olhando o resultado.

VARIÁVEIS, com tema de eixo "mode": light e dark
- Cores: fundo da janela, fundo do terminal, texto primário, secundário e terciário, separador, preenchimento de seleção, preenchimento de hover, tint do vidro, acento.
- Acento: azul do sistema (#007AFF no claro, #0A84FF no escuro). Use só em seleção, foco e ação principal.
- Estados: laranja = precisa de você, azul = trabalhando, verde = concluído, vermelho = erro, cinza = ocioso. O estado nunca depende só da cor: sempre tem ícone ou texto junto.
- Raios concêntricos: janela 26, sidebar 18 com recuo de 8, itens internos 10. Controles da toolbar são cápsulas.
- Espaçamento em base 4.

TIPOGRAFIA
- Interface: SF Pro. Se não estiver disponível, use Inter.
- Terminal, código e diff: Fira Code, com ligaduras ativas. Escreva os caracteres normais (=>, !==, >=, ->, &&) e deixe a fonte formar a ligadura. Não troque por símbolos Unicode como ⇒ ou ≠.
- Escala de macOS, compacta: 11 legenda, 13 corpo, 13 semibold para título de linha, 15 semibold para título da janela. Terminal em 13 com altura de linha 1.5.

ÍCONES
- Use uma biblioteca só, Material Symbols Rounded, com peso perto de 300, para lembrar SF Symbols. Monocromáticos na toolbar.

O frame "Fundação" mostra: cores nos dois modos, escala tipográfica, os cinco estados e uma amostra de cada vidro sobre um papel de parede, para eu conferir a refração. Inclua também um trecho de TypeScript em Fira Code com =>, !==, >=, ?? e &&, para eu conferir as ligaduras. Se elas não aparecerem no canvas, me avise.
```

## 2. Componentes

```text
Usando as variáveis da fundação, crie os componentes reutilizáveis em um frame "Componentes". Todos precisam funcionar em light e dark.

1. Controles da janela: os três botões do macOS (fechar, minimizar, ampliar).
2. Botão de toolbar e Grupo de toolbar: cápsula de vidro que agrupa de 1 a 4 botões de ícone. Altura 36.
3. Cabeçalho de seção da sidebar: nome do projeto em 11 semibold, cor secundária, com seta de recolher.
4. Item de sessão da sidebar, em duas linhas:
   - Linha 1: ícone do tipo (Claude, Codex ou shell) e título da tarefa.
   - Linha 2: estado em texto e, à direita, a memória usada em dígitos tabulares.
   - Variantes: normal, hover, selecionado e precisa de você. Essa última ganha indicador laranja com ícone, sem pintar a linha toda.
5. Bloco de comando: comando, saída, duração e código de saída. Separado dos vizinhos por um separador fino e espaço, sem virar card. Variantes: sucesso, erro e em execução.
6. Entrada inteligente: cápsula de vidro usada quando o shell está livre. À esquerda, um indicador do destino, que muda enquanto a pessoa digita: "Comando" (ícone de terminal) ou "Claude" (ícone do agente). À direita, anexar, microfone e enviar. Variantes: vazia, comando, linguagem natural, ouvindo.
7. Barra do agente: cápsula de vidro baixa, usada quando o Claude Code ou o Codex está aberto. Ela não tem campo de texto, porque o agente já tem o dele. Traz anexar, microfone, arquivos, alterações e o estado do agente.
8. Linha de arquivo alterado: nome, caminho e contagem de linhas adicionadas e removidas.
9. Lista de sugestões do autocomplete: painel de vidro com ícone do tipo (subcomando, opção, arquivo, branch, histórico), nome e descrição curta. A linha selecionada usa o acento.
10. Linha da árvore de arquivos: seta, ícone, nome e marca de estado do git. Variantes: pasta aberta, pasta fechada, arquivo, selecionado.
11. Anexo: miniatura ou ícone, nome do arquivo e botão de remover.
12. Selo de servidor: ícone e nome do host, para sessões SSH.

Para os agentes, use símbolos genéricos e distintos. Não invente nem redesenhe os logos da Anthropic e da OpenAI.
```

## 3. Janela principal

```text
Monte a tela "Janela principal / Dark" com 1440x900, usando instâncias dos componentes. A janela fica sobre um papel de parede abstrato no estilo macOS, com margem em volta, para o vidro ter o que refratar.

ESTRUTURA, como no Finder
- Sidebar flutuante de vidro à esquerda, 260 de largura, recuada 8 das bordas da janela. No topo, um controle segmentado: "Sessões" (ativo) e "Arquivos". O fundo da janela continua por baixo dela. Os controles da janela ficam no topo da sidebar.
- Toolbar sem barra de fundo: só as cápsulas flutuando sobre o conteúdo. À esquerda, o título da sessão e, embaixo, projeto e branch. À direita, um grupo com dividir painel e mostrar alterações, e outro com busca.
- Área do terminal opaca, ocupando todo o resto.
- Barra do agente flutuando no rodapé, em uma faixa reservada abaixo da interface do Claude Code. Ela nunca cobre o campo de texto do Claude.

SIDEBAR, com estes dados exatos
Projeto loja-api
- Claude, "Corrigir webhook de pagamento", trabalhando, 212 MB (selecionado)
- Codex, "Testes do carrinho", trabalhando, 148 MB
- Shell, "Servidor local", ocioso, 38 MB
Projeto painel-web
- Claude, "Migrar tabela de pedidos", trabalhando, 196 MB
- Claude, "Revisar acessibilidade", concluído, 171 MB
Projeto infra
- Shell, "Logs de produção", ocioso, 12 MB
No rodapé da sidebar: botão "Nova sessão" e o texto discreto "6 sessões, 777 MB".

TERMINAL
Sessão do Claude Code na branch fix/webhook-pagamento. Mostre uma conversa plausível: o pedido do usuário, a leitura de dois arquivos, uma edição em webhook.ts com trecho de diff e os testes rodando. Use código TypeScript real, sem lorem ipsum. Termine com o campo de texto do próprio Claude Code, desenhado em mono como interface de terminal.

O terminal é o elemento dominante. Sidebar e toolbar devem ficar mais quietas que ele.

Depois, duplique a tela como "Janela principal / Light", trocando só o tema. Confira o contraste do texto sobre o vidro nas duas.
```

## 4. Entrada inteligente

```text
Duplique "Janela principal / Dark" para mostrar a função central do app: uma única entrada que decide entre rodar um comando e chamar o Claude. A sessão é um shell livre no projeto loja-api, então aqui aparece a Entrada inteligente, e não a Barra do agente. Atualize a sidebar: a sessão selecionada é "Servidor local", do tipo Shell. O terminal mostra blocos de comandos anteriores.

Crie quatro telas, lado a lado:

1. "Entrada / Comando": o texto é "git che", o indicador diz "Comando". O restante da sugestão do histórico, "ckout fix/webhook-pagamento", aparece em cinza na mesma linha, como no zsh-autosuggestions. Acima, a lista de sugestões: checkout, cherry-pick, cherry, check-ignore, com descrições curtas. Mostre as dicas: Tab escolhe na lista, seta para a direita aceita o texto cinza.

2. "Entrada / Linguagem natural": o texto é "corrige o erro 500 no webhook de pagamento", o indicador diz "Claude". Sem lista de sugestões. Uma dica discreta mostra que Return abre o Claude com esse texto e que existe um atalho para trocar para Comando.

3. "Entrada / Claude aberto": o resultado da tela 2. O Claude Code está aberto no mesmo terminal, com a frase já enviada como primeira mensagem e a resposta começando. A Entrada inteligente deu lugar à Barra do agente.

4. "Entrada / Histórico": busca no histórico, aberta com Control R, com o termo "docker". Lista de comandos com projeto, há quanto tempo rodou e se deu erro.

O indicador precisa ser percebido antes do Return, porque é ele que evita mandar um comando para o Claude ou uma frase para o shell. Destaque com ícone, texto e posição, não só com cor.
```

## 5. Arquivos, voz e anexos

```text
Crie três telas a partir de "Janela principal / Dark".

"Arquivos": a sidebar está no segmento "Arquivos" e mostra a árvore do projeto loja-api, com src/webhooks aberta, webhook.ts selecionado e com marca de modificado. Inclua um campo de filtro no topo da árvore. Mostre um arquivo sendo arrastado da árvore para o terminal, com a área de destino indicada.

"Voz": a pessoa está ditando com o Claude aberto. A Barra do agente cresce e mostra forma de onda, a transcrição parcial "adiciona um teste para assinatura inválida" e os botões Cancelar e Inserir. O texto só vai para o Claude depois de Inserir.

"Anexos": dois anexos acima da Barra do agente, "erro-checkout.png" com miniatura e "resposta.json" com ícone. Mostre também o menu do botão anexar: Escolher arquivo, Capturar tela, Colar da área de transferência.
```

## 6. Agente precisa de você

```text
Duplique "Janela principal / Dark" como "Precisa de você". Este é o estado mais importante do app.

- A sessão selecionada continua sendo "Corrigir webhook de pagamento", trabalhando.
- Outra sessão, "Migrar tabela de pedidos", passa para "precisa de você" na sidebar, com a segunda linha dizendo "Quer rodar npm run db:migrate".
- Na toolbar aparece uma cápsula "1 aguardando", que leva para a sessão.
- Em um frame separado chamado "Notificação", desenhe a notificação nativa do macOS: título "Claude precisa de você", projeto painel-web, o comando pedido e a ação "Abrir sessão".
- Crie também "Precisa de você / Aberta", depois do clique: a sessão selecionada, com o pedido de permissão desenhado pelo próprio Claude Code dentro do terminal, em mono. O app não cria outro pedido por cima.

Quem olha a tela por um segundo, de longe, precisa saber qual sessão está esperando. Consiga isso com posição e contraste, sem pintar áreas grandes de laranja.
```

## 7. Painéis divididos

```text
Duplique "Janela principal / Dark" como "Painéis divididos".

- Divida a área do terminal em dois painéis lado a lado: à esquerda, Claude em "Corrigir webhook de pagamento"; à direita, Codex em "Testes do carrinho".
- Cada painel tem um cabeçalho compacto com ícone do agente, título e estado.
- O painel em foco se distingue pelo texto em contraste total e pela Barra do agente. O outro fica levemente atenuado. Não use borda colorida.
- O divisor é uma linha fina que parece arrastável.
- Existe uma única Barra do agente, dentro do painel em foco.
- Na sidebar, as duas sessões visíveis ficam marcadas, com a focada mais forte.
```

## 8. Revisar alterações

```text
Duplique "Janela principal / Dark" como "Revisar alterações". A sessão "Corrigir webhook de pagamento" agora está concluída.

- Abra um inspetor à direita, com 480 de largura e fundo opaco, porque é conteúdo.
- Cabeçalho: "3 arquivos alterados", +42 e −11.
- Arquivos: webhook.ts (+24 −8), assinatura.ts (+12 −3), webhook.test.ts (+6 −0).
- webhook.ts está selecionado e mostra o diff unificado, com números de linha e trechos adicionados e removidos em fundo verde e vermelho discretos, sempre com os sinais + e −.
- Ações no rodapé do inspetor: "Criar commit" (principal) e "Pedir ajuste", que devolve o foco ao campo de texto do Claude Code.
- O terminal encolhe, mas continua legível.
```

## 9. Servidor remoto

```text
Crie duas telas a partir de "Janela principal / Dark". A sessão selecionada é um shell conectado por SSH ao servidor "vps-producao", chamada "Logs de produção", no projeto infra.

"Servidor / Conectar recursos": a conexão SSH acabou de abrir e ainda é um terminal comum. Uma faixa compacta oferece "Ativar recursos neste servidor", explica em uma frase que isso traz blocos, autocomplete e histórico para a sessão remota, e tem as ações "Ativar", "Sempre neste servidor" e "Agora não".

"Servidor / Ativo": os mesmos blocos de comando, autocomplete e Entrada inteligente do terminal local, agora no servidor. O Selo de servidor aparece na sidebar, na toolbar e na entrada. A lista de sugestões mostra pastas remotas para o texto "cd /var/".

A pessoa nunca pode confundir servidor com máquina local antes de apertar Return. O selo fica sempre visível ao lado da entrada.
```

## 10. Nova sessão e estado vazio

```text
Crie duas telas a partir de "Janela principal / Dark".

"Nova sessão": aberta com ⌘N. Paleta central de vidro no estilo do Spotlight, 640 de largura, sobre a janela.
- Campo no topo com o texto "Corrigir bug no login".
- Abaixo, três escolhas compactas em linha: agente (Claude selecionado, Codex, Shell), projeto (loja-api) e a opção "Criar worktree isolada", ligada.
- Projetos recentes: loja-api, painel-web, infra. O primeiro está selecionado.
- Dicas de teclado no rodapé: Return para iniciar, Esc para fechar.
- Escureça levemente a janela atrás, sem outra camada de blur.

"Estado vazio": primeira abertura, sem nenhuma sessão.
- Sidebar presente, com uma única linha explicando que as sessões aparecem ali.
- No centro: título curto, uma frase de apoio e o botão "Abrir projeto". Abaixo, em texto secundário, que também dá para arrastar uma pasta do Finder.
- Sem ilustração grande e sem tour de recursos.
```

## 11. Visualizador de arquivos e atalhos

```text
Crie cinco telas. As quatro primeiras partem da tela "Arquivos" e a última parte de "Janela principal / Dark".

"Visualizador / Markdown": o README.md do projeto loja-api está selecionado na árvore e aberto em um painel à direita do terminal, com 520 de largura e fundo opaco.
- Cabeçalho: ícone, nome, caminho, controle segmentado "Visualizar" (ativo) e "Editar", e um menu com Abrir no editor, Mostrar no Finder e Enviar ao Claude.
- Conteúdo renderizado com tipografia de leitura: títulos, parágrafo, lista de tarefas, tabela e bloco de código. Escreva um README plausível.

"Visualizador / Edição": o mesmo painel com duas abas, webhook.ts (ativa) e notas.txt. O arquivo é editável direto, sem botão para entrar em modo de edição. Mostre o cursor no texto, números de linha, cores de sintaxe discretas e o ponto de "não salvo" na aba. No cabeçalho, o botão Salvar com ⌘S. Um trecho de três linhas está selecionado e, junto dele, aparece a ação "Enviar ao Claude".

"Visualizador / Conflito": o Claude alterou webhook.ts enquanto a pessoa tinha mudanças não salvas nele. Uma faixa compacta no topo do painel diz "O Claude alterou este arquivo" e oferece "Comparar" (principal), "Manter a minha versão" e "Usar a do Claude". O texto da pessoa continua visível e intacto.

"Visualizador / Espiada": prévia rápida aberta com a barra de espaço, como o Quick Look do Finder. Mostra a imagem erro-checkout.png flutuando sobre a janela, com nome, dimensões e o botão "Abrir no painel".

"Paleta de comandos": aberta com ⌘⇧P. Paleta de vidro no mesmo estilo de "Nova sessão", com campo de busca e uma lista de ações agrupada. Cada linha tem ícone, nome e o atalho alinhado à direita:
- Terminal: Limpar terminal ⌘K, Buscar ⌘F
- Sessões: Nova aba ⌘T, Nova sessão ⌘N, Ir para quem está aguardando ⌘⇧A
- Painéis: Dividir à direita ⌘D, Dividir abaixo ⌘⇧D, Fechar painel ⌘W

O terminal continua visível nas quatro telas do visualizador. O painel é um editor de texto simples: sem minimapa, painel de problemas ou barra de status cheia.
```

## 12. Revisão final

```text
Revise todas as telas como um designer da Apple faria e corrija o que encontrar. Não adicione recursos novos.

- Alguma tela mostra a Entrada inteligente com um agente aberto? Nesse caso, só a Barra do agente deve aparecer.
- Existe vidro sobre vidro, ou vidro atrás de código? Remova.
- Todo texto de terminal, código e diff está em Fira Code, com ligaduras?
- Os raios são concêntricos entre janela, sidebar e itens?
- O texto sobre vidro tem contraste mínimo de 4.5:1 em light e dark?
- O acento azul aparece fora de seleção, foco, ação principal e estado "trabalhando"? Remova.
- Todo estado tem ícone ou texto além da cor?
- Os dados batem entre as telas (títulos, memória, contagem de linhas)?
- Algum texto está cortado, ou algum elemento repetido não é instância de componente?
- Se eu tirar os controles da janela, ainda parece um app de Mac? Se parecer um site, aponte o motivo e corrija.

No final, liste o que mudou.
```
