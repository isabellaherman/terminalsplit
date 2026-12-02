# Tag do projeto no iTerm2: texto pequeno no canto de cima de cada terminal.
# Padrão = nome da pasta do projeto. Trocar: `tag Novo Nome`  |  voltar ao padrão: `tag`
# Os nomes ficam em ~/.terminal-tags (uma linha por projeto: pasta<TAB>nome).
[[ "$TERM_PROGRAM" == "iTerm.app" ]] || return

TERMINAL_TAGS_FILE="$HOME/.terminal-tags"

_ttag_root() {
  local r
  r=$(git rev-parse --show-toplevel 2>/dev/null) || r=$PWD
  print -r -- "$r"
}

_ttag_lookup() {
  [[ -f $TERMINAL_TAGS_FILE ]] || return 1
  awk -F'\t' -v p="$1" '$1==p {n=$2} END {if (n=="") exit 1; print n}' "$TERMINAL_TAGS_FILE"
}

_ttag_setvar() {
  printf '\e]1337;SetUserVar=%s=%s\a' "$1" "$(printf %s "$2" | base64 | tr -d '\n')"
}

_ttag_update() {
  local root name
  root=$(_ttag_root)
  name=$(_ttag_lookup "$root") || name=${root:t}
  _ttag_setvar tag "$name"
  _ttag_setvar tagroot "$root"
}

tag() {
  local root tmp
  root=$(_ttag_root)
  tmp=$(mktemp)
  [[ -f $TERMINAL_TAGS_FILE ]] && awk -F'\t' -v p="$root" '$1!=p' "$TERMINAL_TAGS_FILE" > "$tmp"
  [[ -n "$*" ]] && printf '%s\t%s\n' "$root" "$*" >> "$tmp"
  mv "$tmp" "$TERMINAL_TAGS_FILE"
  _ttag_update
}

# Usa o perfil "Default (tag)", que é o seu Default + a tag no canto.
printf '\e]1337;SetProfile=%s\a' "Default (tag)"

autoload -Uz add-zsh-hook
add-zsh-hook precmd _ttag_update
