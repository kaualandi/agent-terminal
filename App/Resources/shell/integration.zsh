# Avisa o app sobre prompt, início e fim de cada comando: OSC 133 para o emulador, OSC 777 para o app.
# O OSC 777 leva um segredo por sessão, senão um `cat` em arquivo malicioso poderia fingir ser o shell.
typeset -g _at_token=$AGENT_TERMINAL_TOKEN
unset AGENT_TERMINAL_TOKEN
typeset -g _at_running=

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
  print -rn -- $'\e]777;notify;agent-terminal://shell;'"$_at_token;$out"$'\a' > $TTY
}

_at_precmd() {
  local code=$?
  if [[ -n $_at_running ]]; then
    _at_running=
    print -n "\e]133;D;$code\a" > $TTY
    _at_emit end code $code
  fi
  # As marcas ficam no próprio PS1, para sobreviverem a cada redesenho do prompt.
  [[ $PS1 == *'133;A'* ]] || PS1=$'%{\e]133;A;cl=line\a%}'$PS1$'%{\e]133;B\a%}'
  print -rn -- $'\e]7;kitty-shell-cwd://'"${HOST//[[:cntrl:]]}${PWD//[[:cntrl:]]}"$'\a' > $TTY
  _at_emit prompt cwd "$PWD"
}

_at_preexec() {
  _at_running=1
  print -n '\e]133;C\a' > $TTY
  _at_emit start cmd "$1" cwd "$PWD"
}

# Entra por último, depois que o .zshrc montou os ganchos dele.
_at_install() {
  local code=$?
  precmd_functions=(${precmd_functions:#_at_install} _at_precmd)
  preexec_functions+=(_at_preexec)
  unfunction _at_install
  (exit $code); _at_precmd
}
typeset -ga precmd_functions preexec_functions
precmd_functions+=(_at_install)
