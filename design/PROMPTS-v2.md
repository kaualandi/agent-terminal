# Agent Terminal: prompts para o Pencil, v2

Continuação do [`PROMPTS-v1.md`](PROMPTS-v1.md). Cole só depois de terminar o v1, no mesmo `.pen`. Estes prompts reutilizam as variáveis, os componentes e as telas que já existem.

---

## 1. Modo cafeína

```text
Adicione ao Agent Terminal o modo cafeína, que impede o Mac de hibernar. Use as variáveis e os componentes existentes e não altere as telas do v1: trabalhe em cópias.

O modo tem três opções:
- Desligado: o Mac hiberna normalmente.
- Inteligente: mantém o Mac acordado enquanto houver um agente trabalhando e libera sozinho quando todos terminam.
- Ligado: mantém o Mac acordado até a pessoa desligar.

COMPONENTE "Botão de cafeína", na toolbar, em uma cápsula própria, com ícone de xícara. Quatro variantes:
1. Desligado: xícara em contorno, cor secundária.
2. Inteligente, em espera: xícara em contorno com um pequeno selo "A" de automático.
3. Inteligente, ativo: xícara preenchida, com o mesmo selo e o número de agentes trabalhando ao lado.
4. Ligado: xícara preenchida, sem selo.
As quatro precisam ser distinguíveis pela forma, sem depender de cor. Não use laranja, que é reservado para "precisa de você". Sem animação de vapor.

TELAS, a partir de "Janela principal / Dark":

"Cafeína / Menu": o botão foi clicado e abriu um popover de vidro.
- Três opções em lista, com nome e uma frase curta cada. "Inteligente" está selecionada.
- Abaixo, o motivo atual: "Acordado por 3 agentes" e a lista: Corrigir webhook de pagamento, Testes do carrinho, Migrar tabela de pedidos.
- No rodapé, em texto secundário: "A tela ainda pode apagar. Fechar a tampa faz o Mac dormir."

"Cafeína / Liberado": todos os agentes terminaram. As três sessões aparecem como concluídas na sidebar, o botão voltou para "Inteligente, em espera" e o popover, aberto, diz "Nenhum agente trabalhando. O Mac pode dormir."

Ao lado, em um frame "Cafeína / Estados", mostre as quatro variantes do botão em light e dark, com o nome de cada uma.
```

## 2. Ilha no notch

```text
Adicione ao Agent Terminal uma ilha no notch do MacBook, no espírito da Dynamic Island. Ela mostra o estado dos agentes quando a pessoa está em outro app e permite responder sem voltar ao terminal.

PALCO
Use um frame de 1512x982, a tela de um MacBook Pro de 14 polegadas, com barra de menus, notch central de cerca de 200x32 e outro app em primeiro plano (um navegador com uma documentação qualquer). O Agent Terminal não aparece, porque é justamente aí que a ilha é útil.

MATERIAL
- A ilha é preta e opaca, da mesma cor do notch, para parecer que o próprio notch cresceu. Aqui não se usa vidro.
- Cresce a partir do notch, presa ao topo da tela, com cantos inferiores arredondados e transição côncava para a borda superior.
- Nada importante fica atrás da câmera: o conteúdo ocupa as laterais do notch ou a área abaixo dele.
- É sempre escura, nos dois modos do sistema.
- Mesmos ícones e cores de estado do app.

ESTADOS, um frame para cada:

1. "Ilha / Repouso": nenhum agente ativo. Só o notch, sem nada em volta.

2. "Ilha / Trabalhando": o notch se alarga um pouco para os lados. À esquerda, o ícone do agente. À direita, o número de agentes trabalhando: 3. Discreta o bastante para ser ignorada.

3. "Ilha / Lista": cursor sobre a ilha. Ela abre para baixo, com cerca de 420 de largura, e lista as sessões de agentes com ícone, título, projeto e estado: Corrigir webhook de pagamento, Testes do carrinho, Migrar tabela de pedidos e Revisar acessibilidade. No rodapé, o Botão de cafeína.

4. "Ilha / Permissão": abre sozinha, com cerca de 480 de largura. Mostra "Claude quer rodar um comando", o projeto painel-web, o comando completo npm run db:migrate em Fira Code e os botões Permitir, Negar e Abrir sessão. É o estado mais importante: o comando deve ser o texto mais legível da ilha.

5. "Ilha / Permissão, comando longo": o mesmo estado com um comando de quatro linhas. O texto quebra linha e aparece inteiro, nunca cortado com reticências.

6. "Ilha / Concluído": "Corrigir webhook de pagamento" terminou. Mostra um resumo de uma linha, "3 arquivos alterados, testes passando", um campo "Responder ao Claude" com microfone e o botão Abrir sessão.

7. "Ilha / Fila": dois agentes aguardando ao mesmo tempo. Mostra um pedido por vez, com "1 de 2" e navegação.

8. "Ilha / Sem notch": o estado de permissão em um monitor externo. A ilha vira uma cápsula flutuante preta, centralizada logo abaixo da barra de menus.

Depois, no frame "Ilha / Sequência", coloque lado a lado Repouso, Trabalhando, Permissão e de volta a Trabalhando, para mostrar como a forma cresce e encolhe.
```
