# Carregado porque o app aponta ZDOTDIR para esta pasta. Devolve o ZDOTDIR da pessoa,
# lê o .zshenv dela e só então instala a integração. Nenhum arquivo dela é alterado.
if [[ -n "${EPICTETO_ZDOTDIR+x}" ]]; then
  export ZDOTDIR="$EPICTETO_ZDOTDIR"
  unset EPICTETO_ZDOTDIR
else
  unset ZDOTDIR
fi
[[ -r "${ZDOTDIR:-$HOME}/.zshenv" ]] && source "${ZDOTDIR:-$HOME}/.zshenv"
[[ -o interactive && -n "$EPICTETO_TOKEN" ]] && source "$EPICTETO_SHELL/integration.zsh"
