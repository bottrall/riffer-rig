#!/usr/bin/env bash

trap 'wait; exit 130' INT

run_in_turn() {
  local step status=0
  for step in "$@"; do
    echo "==> $step"
    "$step" || {
      echo "==> $step failed"
      status=1
    }
  done
  return "$status"
}

run_at_once() {
  local i status=0 steps=("$@") pids=()
  outputs=$(mktemp -d)
  trap 'rm -rf "$outputs"' EXIT

  for i in "${!steps[@]}"; do
    (trap 'exit 130' INT; "${steps[i]}") >"$outputs/$i" 2>&1 &
    pids+=("$!")
  done

  for i in "${!steps[@]}"; do
    if wait "${pids[i]}"; then
      echo "==> ${steps[i]} passed"
    else
      echo "==> ${steps[i]} failed"
      status=1
    fi
    cat "$outputs/$i"
  done
  return "$status"
}
