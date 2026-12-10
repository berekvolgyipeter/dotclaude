#!/usr/bin/env bash
# Behavior tests for scripts/statusline-command.sh (the status line).
# Each case pipes status line JSON to the script with a throwaway HOME and working folder, so no email or branch
# shows, and checks the model line.

set -uo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/scripts/statusline-command.sh"
FAILS=0

ORANGE=$'\033[38;5;214m'
RESET=$'\033[0m'
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
RED=$'\033[31m'

# new_case — a throwaway HOME and working folder
new_case() {
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/statusline.XXXXXX")" || exit 1
}

# run_line <used_percentage|null> <context tokens> [window size] — sets OUT to the model line and STATUS
run_line() {
  local input
  input="$(jq -cn --arg cwd "$WORK" --argjson pct "$1" --argjson tokens "$2" --argjson size "${3:-200000}" '{
    cwd: $cwd,
    model: {display_name: "Opus"},
    context_window: {
      used_percentage: $pct,
      context_window_size: $size,
      current_usage: (if $tokens == 0 then null
        else {input_tokens: $tokens, cache_creation_input_tokens: 0, cache_read_input_tokens: 0} end)
    }
  }')"
  OUT="$(HOME="$WORK" bash "$SCRIPT" <<<"$input" | tail -n 1)"
  STATUS=$?
}

# check <name> <expected model line>
check() {
  if [ "$STATUS" = 0 ] && [ "$OUT" = "$2" ]; then
    echo "ok   - $1"
  else
    echo "FAIL - $1"
    echo "       exit: $STATUS"
    echo "       want: $(printf '%q' "$2")"
    echo "       got:  $(printf '%q' "$OUT")"
    FAILS=$((FAILS + 1))
  fi
  rm -rf "${WORK:?}"
}

# --- behaviors ---

new_case
run_line 30 50000
check "the figure is the used tokens over the full window" \
  "${ORANGE}Opus${RESET} ${GREEN}ctx: 25% (50.0k / 200k)${RESET}"

new_case
run_line 55 50000
check "the colour follows used_percentage past 50 even when the figure is lower" \
  "${ORANGE}Opus${RESET} ${YELLOW}ctx: 25% (50.0k / 200k)${RESET}"

new_case
run_line 85 50000
check "the colour follows used_percentage past 80 even when the figure is lower" \
  "${ORANGE}Opus${RESET} ${RED}ctx: 25% (50.0k / 200k)${RESET}"

new_case
run_line 50 50000
check "the colour turns yellow at 50" \
  "${ORANGE}Opus${RESET} ${YELLOW}ctx: 25% (50.0k / 200k)${RESET}"

new_case
run_line 80 50000
check "the colour turns red at 80" \
  "${ORANGE}Opus${RESET} ${RED}ctx: 25% (50.0k / 200k)${RESET}"

new_case
run_line 49 150000
check "the colour stays green below 50 even when the figure is higher" \
  "${ORANGE}Opus${RESET} ${GREEN}ctx: 75% (150.0k / 200k)${RESET}"

new_case
run_line null 50000
check "no colour while used_percentage is empty" \
  "${ORANGE}Opus${RESET} ctx: 25% (50.0k / 200k)"

new_case
run_line null 0
check "before the first reply the figure is 0%" \
  "${ORANGE}Opus${RESET} ctx: 0% (0.0k / 200k)"

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
