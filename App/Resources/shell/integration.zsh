# Avisa o app sobre prompt, início e fim de cada comando: OSC 133 para o emulador, OSC 777 para o app.
# O OSC 777 leva um segredo por sessão, senão um `cat` em arquivo malicioso poderia fingir ser o shell.
typeset -g _at_token=$EPICTETO_TOKEN
unset EPICTETO_TOKEN
typeset -g _at_running= _at_started= _at_known=
zmodload zsh/datetime zsh/parameter

_at_encode() {
  emulate -L zsh
  REPLY=${1//\%/%25}
  REPLY=${REPLY//;/%3B}
  REPLY=${REPLY//$'\n'/%0A}
  REPLY=${REPLY//$'\t'/%09}
  REPLY=${REPLY//[[:cntrl:]]/}
}

# _at_emit <evento> [chave valor]...
_at_emit() {
  emulate -L zsh
  local out="$1" REPLY; shift
  while (( $# > 1 )); do
    _at_encode "$2"; out+=";$1=$REPLY"; shift 2
  done
  print -rn -- $'\e]777;notify;epicteto://shell;'"$_at_token;$out"$'\a' > $TTY
}

# Rodapé do bloco: resultado e duração do comando, seguidos de uma linha fina.
_at_footer() {
  emulate -L zsh
  local code=$1 label
  float elapsed=$(( EPOCHREALTIME - _at_started ))
  integer whole=$(( elapsed ))
  if (( elapsed < 60 )); then
    printf -v label '%.*f s' $(( elapsed < 10 ? 2 : 0 )) $elapsed; label=${label/./,}
  elif (( whole < 3600 )); then label="$(( whole / 60 )) min $(( whole % 60 )) s"
  else label="$(( whole / 3600 )) h $(( whole / 60 % 60 )) min"; fi
  # Programa morto à força deixa restos na tela e o mouse capturado.
  (( code > 128 )) && print -n '\e[?1047l\e[?1000l\e[?1002l\e[?1003l\e[?1006l\e[<u'
  print -n '\r\e[J'
  case $code in
    0) print -rn -- $'\e[2m✓ '"$label" ;;
    130) print -rn -- $'\e[2m⌃C interrompido · '"$label" ;;
    *) print -rn -- $'\e[31m✗ código '"$code"$' ·\e[0;2m '"$label" ;;
  esac
  print -rn -- $'\e[0m\r\n\e[90;2m'"${(l:COLUMNS::─:)}"$'\e[0m\r\n'
}

# Nomes que o shell sabe executar. Só vai de novo quando algum conjunto muda de tamanho.
_at_names() {
  local key="$PATH|${#commands}|${#aliases}|${#functions}|${#builtins}"
  [[ $key == $_at_known ]] && return
  _at_known=$key
  local -aU names=(${(k)commands} ${(k)aliases} ${(k)builtins} ${(k)reswords} ${${(k)functions}:#_*})
  names=(${names:#*[[:space:]]*})
  _at_emit names list "${(j: :)names}" history "$HISTFILE"
}

_at_precmd() {
  local code=$?
  if [[ -n $_at_running ]]; then
    print -n "\e]133;D;$code\a" > $TTY
    [[ $_at_running == (clear|reset) ]] || _at_footer $code > $TTY
    _at_running=
    _at_emit end code $code
  fi
  # A entrada é do app: o prompt fica vazio até o envio. As marcas OSC 133 vão no PS1 para sobreviver a redesenhos.
  PS1=$'%{\e]133;A;cl=line\a\e[?25l%}%{\e]133;B\a%}' RPS1=
  print -rn -- $'\e]7;kitty-shell-cwd://'"${HOST//[[:cntrl:]]}${PWD//[[:cntrl:]]}"$'\a' > $TTY
  _at_emit prompt cwd "$PWD"
  _at_names
}

_at_preexec() {
  _at_running=${1%%[[:space:]]#} _at_started=$EPOCHREALTIME
  print -n '\e[?25h\e]133;C\a' > $TTY
  _at_emit start cmd "$1" cwd "$PWD"
}

# Pronto para receber um comando. O texto só existe quando o zsh devolve a linha, como em `!!` com HIST_VERIFY.
_at_ready() {
  local text=$BUFFER char
  # O que foi digitado antes de o shell abrir ainda está na fila, e ficaria preso na linha escondida.
  while read -t 0 -k 1 char; do
    case $char in
      ($'\r'|$'\n') BUFFER=$text CURSOR=${#text}; zle .accept-line; return ;;
      ($'\x7f') text=${text%?} ;;
      ([[:cntrl:]]) zle -U -- "$char"; break ;;
      (*) text+=$char ;;
    esac
  done
  BUFFER=
  _at_emit ready text "$text"
}

# O app envia `ESC [ 9001 ~`, o comando em %XX e um `;`. Assim o texto chega igual, sem passar por teclas.
_at_submit() {
  local char text=
  while read -k 1 char; do
    [[ $char == ';' ]] && break
    text+=$char
  done
  PS1=$'%{\e]133;A;cl=line\a%}%B%F{blue}❯%f%b %{\e]133;B\a%}'
  BUFFER=${(g::)${text//\%/\\x}} CURSOR=${#BUFFER} POSTDISPLAY=
  zle reset-prompt
  zle .accept-line
}

# O início do agente sai daqui, com a pasta de `cd pasta && claude`.
# O Claude Code descarta o que um hook de início rápido manda, e assim o do Codex não depende de aprovação.
_at_started() {
  local cwd=${${${PWD//[[:cntrl:]]}//\\/\\\\}//\"/\\\"}
  print -rn -- $'\e]777;notify;warp://cli-agent;{"agent":"'"$1"$'","event":"session_start","cwd":"'"$cwd"$'"}\a' > $TTY
}

# Soma os hooks do app aos da pessoa só nesta sessão, sem tocar em ~/.claude.
_at_claude() {
  [[ -n ${argv[(r)--settings*]} ]] && { command claude "$@"; return }
  _at_started claude
  command claude --settings "$EPICTETO_SHELL/claude-settings.json" "$@"
}

# O Codex só roda estes hooks depois que a pessoa os aprova em /hooks. Até lá, pergunta no terminal e o app se guia pelo título.
# Mudar o texto de um hook pede a aprovação de novo. Os hooks não têm terminal: escrevem no do painel, por EPICTETO_TTY.
_at_codex() {
  local events='{hooks=[{type="command",command="/usr/bin/jq -j --arg agent codex -f \"$EPICTETO_SHELL/agent-events.jq\" > \"$EPICTETO_TTY\""}]}'
  local permission='{hooks=[{type="command",command="\"$EPICTETO_SHELL/permission-hook.zsh\"",timeout=600}]},'
  [[ -S $EPICTETO_SOCKET ]] || permission=
  _at_started codex
  EPICTETO_TTY=$TTY command codex -c "hooks.UserPromptSubmit=[$events]" -c "hooks.PostToolUse=[$events]" -c "hooks.Stop=[$events]" \
    -c "hooks.Interrupt=[$events]" -c "hooks.PermissionRequest=[$permission$events]" "$@"
}

# Entra por último, depois que o .zshrc montou os ganchos dele.
_at_install() {
  local code=$? map
  precmd_functions=(${precmd_functions:#_at_install} _at_precmd)
  preexec_functions+=(_at_preexec)
  autoload -Uz add-zle-hook-widget
  add-zle-hook-widget line-init _at_ready
  zle -N _at_submit
  for map in emacs viins vicmd; do bindkey -M $map "${_at_key:-\\e[9001~}" _at_submit; done
  # No servidor não existem os arquivos do app.
  if [[ -n $EPICTETO_SHELL ]]; then
    (( $+functions[claude] )) || functions[claude]=$functions[_at_claude]
    (( $+functions[codex] )) || functions[codex]=$functions[_at_codex]
  fi
  unfunction _at_install
  (exit $code); _at_precmd
}
typeset -ga precmd_functions preexec_functions
precmd_functions+=(_at_install)
