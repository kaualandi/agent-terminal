#!/bin/zsh -f
# Leva o pedido de permissão do agente até a ilha e devolve a decisão.
# Qualquer falha sai sem escrever nada: o agente segue perguntando no terminal.
zmodload zsh/net/socket 2>/dev/null || exit 0
zsocket "$AGENT_TERMINAL_SOCKET" 2>/dev/null || exit 0
fd=$REPLY
# O app dá sinal de vida a cada segundo. Três segundos de silêncio valem como app travado.
read -t 3 -ru $fd reply && [[ $reply == ok ]] || exit 0
request=$(</dev/stdin)
print -ru $fd -- "${request//$'\n'/ }" 2>/dev/null || exit 0
while read -t 3 -ru $fd reply; do
  case $reply in
    ok) ;;
    allow) print -r -- '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}'; exit 0 ;;
    deny) print -r -- '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"Negado pela pessoa no Agent Terminal."}}}'; exit 0 ;;
    *) exit 0 ;;
  esac
done
exit 0
