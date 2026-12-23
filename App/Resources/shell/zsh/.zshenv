# Carregado porque o app aponta ZDOTDIR para esta pasta. Devolve o ZDOTDIR da pessoa,
# lê o .zshenv dela e só então instala a integração. Nenhum arquivo dela é alterado.
if [[ -n "${AGENT_TERMINAL_ZDOTDIR+x}" ]]; then
  export ZDOTDIR="$AGENT_TERMINAL_ZDOTDIR"
  unset AGENT_TERMINAL_ZDOTDIR
else
  unset ZDOTDIR
fi
[[ -r "${ZDOTDIR:-$HOME}/.zshenv" ]] && source "${ZDOTDIR:-$HOME}/.zshenv"
[[ -o interactive && -n "$AGENT_TERMINAL_TOKEN" ]] && source "$AGENT_TERMINAL_SHELL/integration.zsh"
