# Integração do bash por SSH. Vive só na memória deste shell: nada é gravado no servidor.
_at_token=$AGENT_TERMINAL_TOKEN
unset AGENT_TERMINAL_TOKEN
_at_running= _at_pending= _at_known= _at_started=0

_at_encode() {
  local LC_ALL=C
  REPLY=${1//%/%25}
  REPLY=${REPLY//;/%3B}
  REPLY=${REPLY//$'\n'/%0A}
  REPLY=${REPLY//$'\t'/%09}
  REPLY=${REPLY//[[:cntrl:]]/}
}

# _at_emit <evento> [chave valor]...
_at_emit() {
  local out=$1 REPLY
  shift
  while (( $# > 1 )); do _at_encode "$2"; out+=";$1=$REPLY"; shift 2; done
  printf '\e]777;notify;agent-terminal://shell;%s;%s\a' "$_at_token" "$out" > /dev/tty
}

# Milissegundos. Antes do bash 5 só há segundos inteiros.
_at_now() {
  if [[ -n $EPOCHREALTIME ]]; then REPLY=${EPOCHREALTIME/[.,]/}; REPLY=${REPLY%???}; else REPLY=${SECONDS}000; fi
}

_at_footer() {
  local code=$1 label line REPLY elapsed
  _at_now; elapsed=$(( REPLY - _at_started ))
  if (( elapsed < 10000 )); then printf -v label '%d,%02d s' $(( elapsed / 1000 )) $(( elapsed % 1000 / 10 ))
  elif (( elapsed < 60000 )); then label="$(( elapsed / 1000 )) s"
  elif (( elapsed < 3600000 )); then label="$(( elapsed / 60000 )) min $(( elapsed / 1000 % 60 )) s"
  else label="$(( elapsed / 3600000 )) h $(( elapsed / 60000 % 60 )) min"; fi
  (( code > 128 )) && printf '\e[?1047l\e[?1000l\e[?1002l\e[?1003l\e[?1006l\e[<u'
  printf '\r\e[J'
  case $code in
    0) printf '\e[2m✓ %s' "$label" ;;
    130) printf '\e[2m⌃C interrompido · %s' "$label" ;;
    *) printf '\e[31m✗ código %s ·\e[0;2m %s' "$code" "$label" ;;
  esac
  printf -v line '%*s' "$COLUMNS" ''
  printf '\e[0m\r\n\e[90;2m%s\e[0m\r\n' "${line// /─}"
}

_at_names() {
  local key="$PATH|$(alias | wc -l)|$(declare -F | wc -l)"
  [[ $key == "$_at_known" ]] && return
  _at_known=$key
  _at_emit names list "$(compgen -c | grep -v '^_' | sort -u | tr '\n' ' ')"
}

_at_prompt() {
  if [[ -n $_at_running ]]; then
    printf '\e]133;D;%s\a' "$_at_code" > /dev/tty
    [[ $_at_running == clear || $_at_running == reset ]] || _at_footer "$_at_code" > /dev/tty
    _at_running=
    _at_emit end code "$_at_code"
  fi
  # O aviso de pronto vai no prompt: só ali o readline já controla o terminal.
  PS1='\[\e]133;A;cl=line\a\e[?25l\]  \[\e]133;B\a\e]777;notify;agent-terminal://shell;'$_at_token';ready\a\]'
  _at_emit prompt cwd "$PWD"
  _at_names
}

# Antes do primeiro comando da linha: marca o início e pinta o ❯ nas duas colunas reservadas pelo prompt.
_at_debug() {
  [[ -n $_at_pending ]] || return 0
  local REPLY line rows=0 used=2
  while IFS= read -r line || [[ -n $line ]]; do
    line=$(( (${#line} + used + COLUMNS - 1) / COLUMNS )); rows=$(( rows + (line > 0 ? line : 1) )); used=0
  done <<< "$_at_pending"
  printf '\e7\e[%dA\r\e[1;34m❯\e[0m\e8\e[?25h\e]133;C\a' "$rows" > /dev/tty
  _at_running=$_at_pending _at_pending=
  _at_now; _at_started=$REPLY
  _at_emit start cmd "$_at_running" cwd "$PWD"
}

_at_read() {
  local hex
  IFS= read -rsd ';' hex < /dev/tty
  printf -v REPLY '%b' "${hex//%/\\x}"
}

# O app envia a tecla, o comando em %XX, um `;` e o Return que executa a linha.
_at_submit() { local REPLY; _at_read; READLINE_LINE=$REPLY READLINE_POINT=${#REPLY} _at_pending=$REPLY; }

_at_list() {
  local REPLY; _at_read
  _at_emit files dir "$REPLY" list "$(command ls -1ApL -- "${REPLY/#\~/$HOME}" 2>/dev/null | head -1000)"
}

if (( BASH_VERSINFO[0] < 4 )); then
  _at_emit unsupported
else
  # Sequência curta no meio do caminho: o bash 4 não aceita `bind -x` em teclas longas.
  bind -x '"\C-x\C-a": _at_submit'; bind -x '"\C-x\C-f": _at_list'
  bind '"\e[9002~": "\C-x\C-a"'; bind '"\e[9003~": "\C-x\C-f"'
  # A linha que ativou os recursos não é um comando da pessoa.
  read -r _at_line REPLY <<< "$(HISTTIMEFORMAT= history 1)"
  [[ $REPLY == *agent-terminal://ssh* ]] && history -d "$_at_line"
  unset _at_line
  _at_emit history list "$(fc -ln -1000 2>/dev/null | sed 's/^[[:space:]]*//')"
  _at_previous=$(IFS=$'\n'; printf %s "${PROMPT_COMMAND[*]}")
  unset PROMPT_COMMAND
  PROMPT_COMMAND='_at_code=$?'$'\n'"${_at_previous:+(exit \$_at_code)$'\n'$_at_previous$'\n'}"_at_prompt
  unset _at_previous
  trap _at_debug DEBUG
fi
