# Acrescenta à integração do zsh o que só faz falta no servidor. Nada é gravado nele.
# A linha que ativa os recursos não é um comando da pessoa, então fica fora do arquivo de histórico.
: ${HISTORY_IGNORE:='( stty -echo;printf*)'}

_at_list() {
  local char hex= dir
  while read -k 1 char; do [[ $char == ';' ]] && break; hex+=$char; done
  dir=${(g::)${hex//\%/\\x}}
  _at_emit files dir "$dir" list "$(command ls -1ApL -- "${dir/#\~/$HOME}" 2>/dev/null | head -1000)"
}
zle -N _at_list
for _at_map in emacs viins vicmd; do bindkey -M $_at_map '\e[9003~' _at_list; done
unset _at_map
_at_emit history list "$(fc -ln -1000 2>/dev/null)"
