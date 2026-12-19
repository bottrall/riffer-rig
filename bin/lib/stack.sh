# shellcheck shell=bash

SCRIPT="bin/$(basename "$0")"

fail() {
  echo "$SCRIPT: $*" >&2
  exit 2
}

not_applicable() {
  echo "$SCRIPT: $*; nothing to do"
  exit 0
}

skip_stack() {
  echo "$SCRIPT: $*; skipping"
}

has_ruby() { [[ -f Gemfile ]]; }
has_ts() { [[ -f package.json ]]; }
has_vite_config() { compgen -G 'vite.config.*' >/dev/null; }

list_rake_tasks() { bundle exec rake -P; }

has_rake_task() {
  local task=$1 rake_tasks=$2
  grep -qx "rake $task" <<<"$rake_tasks"
}

set_array() {
  eval "$1=(\"\${@:2}\")"
}

parse_args() {
  local only_var=$1 paths_var=$2 flags_var=$3 mode=$4 value_flags=" " only_arg="" path_args=() flag_args=()
  shift 4
  while [[ $1 != -- ]]; do
    value_flags+="$1 "
    shift
  done
  shift

  while (($#)); do
    case $1 in
      --only=ruby | --only=ts) only_arg=${1#--only=} ;;
      --only=*) fail "--only takes ruby or ts, not '${1#--only=}'" ;;
      -*)
        flag_args+=("$1")
        if [[ $value_flags == *" $1 "* ]] && (($# > 1)); then
          flag_args+=("$2")
          shift
        fi
        ;;
      *)
        if [[ $mode == paths ]]; then
          path_args+=("$1")
        else
          flag_args+=("$1")
        fi
        ;;
    esac
    shift
  done

  printf -v "$only_var" %s "$only_arg"
  set_array "$paths_var" ${path_args[@]+"${path_args[@]}"}
  set_array "$flags_var" ${flag_args[@]+"${flag_args[@]}"}
}

select_stacks() {
  local stacks_var=$1 ruby_paths_var=$2 ts_paths_var=$3 only_stack=$4 stack_of_path=$5
  shift 5
  local given_paths=(${@+"$@"}) selected_stacks=() paths_for_ruby=() paths_for_ts=() path stack

  if ! has_ruby && ! has_ts; then
    not_applicable "no Gemfile or package.json"
  fi

  if [[ -n $only_stack ]]; then
    require_stack "$only_stack"
    selected_stacks=("$only_stack")
  elif has_ruby && has_ts && ((${#given_paths[@]})); then
    for path in "${given_paths[@]}"; do
      stack=$("$stack_of_path" "$path") ||
        fail "can't tell whether $path is Ruby or TS; pass --only=ruby or --only=ts"
      if [[ $stack == ruby ]]; then paths_for_ruby+=("$path"); else paths_for_ts+=("$path"); fi
    done
    if ((${#paths_for_ruby[@]})); then selected_stacks+=(ruby); fi
    if ((${#paths_for_ts[@]})); then selected_stacks+=(ts); fi
  elif has_ruby && has_ts; then
    selected_stacks=(ruby ts)
  elif has_ruby; then
    selected_stacks=(ruby)
  else
    selected_stacks=(ts)
  fi

  if ((${#selected_stacks[@]} == 1)) && ((${#given_paths[@]})); then
    if [[ ${selected_stacks[0]} == ruby ]]; then paths_for_ruby=("${given_paths[@]}"); else paths_for_ts=("${given_paths[@]}"); fi
  fi

  set_array "$stacks_var" "${selected_stacks[@]}"
  set_array "$ruby_paths_var" ${paths_for_ruby[@]+"${paths_for_ruby[@]}"}
  set_array "$ts_paths_var" ${paths_for_ts[@]+"${paths_for_ts[@]}"}
}

require_one_stack_for_flags() {
  local stack_count=$1
  shift
  if (($#)) && ((stack_count != 1)); then
    fail "$* can only go to one stack's runner; pass --only=ruby or --only=ts"
  fi
}

require_stack() {
  case $1 in
    ruby) has_ruby || fail "--only=ruby, but there's no Gemfile" ;;
    ts) has_ts || fail "--only=ts, but there's no package.json" ;;
  esac
}

run_stacks() {
  local stack code status=0
  for stack in "$@"; do
    if (($# > 1)); then echo "$SCRIPT: $stack" >&2; fi
    set +e
    (
      set -e
      "run_$stack"
    )
    code=$?
    set -e
    if ((code != 0)); then
      echo "$SCRIPT: $stack failed (exit $code)" >&2
      status=$code
    fi
  done
  return "$status"
}
