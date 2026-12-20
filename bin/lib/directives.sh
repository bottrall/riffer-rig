# shellcheck shell=bash

JS_TS_FILE='[.]([cm]?[jt]s|[jt]sx)$'
JS_TS_DIRECTIVE='^(//|/[*])[*[:space:]]*(oxlint|eslint)-disable|[[:space:]{](//|/[*])[*[:space:]]*(oxlint|eslint)-disable|^[*[:space:]]*(oxlint|eslint)-disable'
SHELL_SHEBANG='^#!.*[/[:space:]](ba|da|k)?sh([[:space:]]|$)'
SHELL_DIRECTIVE='^[[:space:]]*#[[:space:]]*shellcheck[[:space:]]([^#]*[[:space:]])?disable[[:space:]]*=|[[:space:]]#[[:space:]]*shellcheck[[:space:]]([^#]*[[:space:]])?disable[[:space:]]*='

is_js_ts_file() { [[ $1 =~ $JS_TS_FILE ]]; }

is_shell_script() {
  local first=""
  case $1 in
    *.sh | *.bash) return 0 ;;
  esac
  IFS= read -r first <"$1" || true
  [[ $first =~ $SHELL_SHEBANG ]]
}

grep_tracked() {
  local code=0
  git -c core.quotePath=false "$@" || code=$?
  if ((code > 1)); then return "$code"; fi
}

directives_in() {
  local kind=$1 pattern=$2 candidates path files=()
  shift 2
  candidates=$(grep_tracked grep -l -I -E -e "$pattern" -- "$@") || return
  while IFS= read -r path; do
    if [[ -n $path ]] && "is_$kind" "$path"; then files+=("$path"); fi
  done <<<"$candidates"
  if ((${#files[@]})); then
    grep_tracked --literal-pathspecs grep -n -I -E -e "$pattern" -- "${files[@]}"
  fi
}

inline_directives() {
  directives_in js_ts_file "$JS_TS_DIRECTIVE" "$@" || return
  directives_in shell_script "$SHELL_DIRECTIVE" "$@"
}

check_inline_directives() {
  local found
  found=$(inline_directives "$@") || return
  if [[ -z $found ]]; then return 0; fi
  echo "$found"
  echo "${SCRIPT:-$0}: each line above switches a check off inline, which isn't allowed: delete it and fix the code, or, if the rule is genuinely wrong for this code, exempt the code in the linter's config instead, with a comment beside it saying why" >&2
  return 1
}
