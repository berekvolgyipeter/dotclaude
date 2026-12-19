#!/usr/bin/env bash
# Behavior tests for hooks/away.sh (away mode: the /away switch, the away line, the stage's end-of-reply check, the
# end-of-reply check every session runs, the prompt guard and /away-next). Which lines can be started and how is
# tested in test-next-stage.sh.

set -uo pipefail

# shellcheck source=tests/lib/stage-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/stage-fixtures.sh"
HOOK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/hooks/away.sh"

# run_hook <mode> [arg] <input json> — sets OUT and STATUS
run_hook() { run "$HOOK" "${*: -1}" "${@:1:$#-1}"; }

# switch <args> [session] — types /away with those arguments
switch() {
  run_hook switch "$(jq -cn --arg a "$1" --arg s "${2:-$SESSION}" --arg mode "${MODE:-auto}" \
    '{session_id: $s, hook_event_name: "UserPromptExpansion", permission_mode: $mode, command_name: "away",
      command_args: $a}')"
}

# signal [session] — a developer prompt arrives
signal() {
  run_hook signal "$(jq -cn --arg s "${1:-$SESSION}" '{session_id: $s, hook_event_name: "UserPromptSubmit"}')"
}

# guard [tool] — a permission request comes up
guard() {
  run_hook guard "$(jq -cn --arg s "$SESSION" --arg t "${1:-Bash}" \
    '{session_id: $s, hook_event_name: "PermissionRequest", tool_name: $t, tool_input: {}}')"
}

# stop <stage> <reply> [continued] [prompt id] [background tasks json] — a reply ends in a session running that stage
stop() {
  run_hook check "$1" "$(stop_input "$2" "${3:-false}" "${4:-p1}" "${5:-[]}")"
}

# answer <reply> [continued] [prompt id] [background tasks json] — a reply ends in any session
answer() {
  run_hook answer "$(stop_input "$1" "${2:-false}" "${3:-p1}" "${4:-[]}")"
}

# away_on — types /away and ends its reply, which answer skips
away_on() {
  switch ""
  answer "Away mode is on for this session." false p0
}

stop_input() {
  jq -cn --arg s "$SESSION" --arg m "$1" --argjson c "$2" --arg p "$3" --argjson b "$4" \
    --arg mode "${MODE:-auto}" '{session_id: $s, prompt_id: $p, hook_event_name: "Stop", permission_mode: $mode,
      stop_hook_active: $c, last_assistant_message: $m, background_tasks: $b, session_crons: []}'
}

model_calls() { grep -c $'\t-p ' "$CLAUDE_LOG"; }
markers() { find "$WORK/home/.claude/away" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l | tr -d ' '; }

AWAY_LINE="Away mode is on — \`/away off\` to end it"

# --- the switch and the away line ---

new_case
switch ""
is_ok=0
[ "$STATUS" = 0 ] && [[ "$(jq -r '.hookSpecificOutput.additionalContext' <<<"$OUT")" == *"Away mode is on"* ]] &&
  is_ok=1
signal
[ "$is_ok" = 1 ] && [ "$(jq -r '.systemMessage' <<<"$OUT")" = "$AWAY_LINE" ] &&
  context_text="$(jq -r '.hookSpecificOutput.additionalContext' <<<"$OUT")" &&
  [[ "$context_text" == *"Away mode is on"* ]] && [[ "$context_text" != *"$AWAY_LINE"* ]] || is_ok=0
check "/away switches away mode on; the next prompt shows the developer the away line and tells Claude, \
which does not repeat the line" "$is_ok"

switch "off"
is_ok=0
[ "$STATUS" = 0 ] && [[ "$(jq -r '.hookSpecificOutput.additionalContext' <<<"$OUT")" == *"Away mode is off"* ]] &&
  [ "$(markers)" = 0 ] && is_ok=1
signal
[ -z "$OUT" ] || is_ok=0
check "/away off switches it off, removes its state, and the away line stops" "$is_ok"

switch "later"
is_ok=0
[ "$STATUS" = 0 ] && [ "$(jq -r '.decision' <<<"$OUT")" = block ] &&
  [[ "$(jq -r '.reason' <<<"$OUT")" == *"/away [off]"* ]] && [ "$(markers)" = 0 ] && is_ok=1
check "any other argument is refused with the usage line" "$is_ok"
rm -rf "${WORK:?}"

# days_ago <n> — a touch -t time n days back (BSD date, else GNU date)
days_ago() {
  date -v-"$1"d +%Y%m%d%H%M 2>/dev/null || date -d "-$1 days" +%Y%m%d%H%M
}

new_case
switch ""
touch -t "$(days_ago 8)" "$WORK/home/.claude/away/${SESSION:0:8}"
signal
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && is_ok=1
switch "" "77777777-0000-4000-8000-000000000002"
[ "$(markers)" = 1 ] && [ -d "$WORK/home/.claude/away/77777777" ] || is_ok=0
check "a marker untouched for 7 days counts as off and is pruned at the next switch" "$is_ok"
rm -rf "${WORK:?}"

# --- the prompt guard ---

deny_message() {
  jq -r 'select(.hookSpecificOutput.hookEventName == "PermissionRequest"
    and .hookSpecificOutput.decision.behavior == "deny") | .hookSpecificOutput.decision.message' <<<"$OUT" 2>/dev/null
}

new_case
guard Bash
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && is_ok=1
check "away off: the guard stays silent" "$is_ok"
switch ""
for tool in Bash AskUserQuestion Edit; do
  guard "$tool"
  is_ok=0
  [ "$STATUS" = 0 ] && [[ "$(deny_message)" == *"skip or decide, and note it"* ]] && is_ok=1
  check "away on: the guard denies a $tool request with \"skip or decide, and note it\"" "$is_ok"
done
rm -rf "${WORK:?}"

# --- the end-of-reply check ---

new_case
stop design-change "$DONE_REPLY" true
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && is_ok=1
answer "Which option do you prefer?"
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && [ ! -s "$CLAUDE_LOG" ] || is_ok=0
check "away off: both checks stay silent and never call claude" "$is_ok"

switch ""
stop design-change "$DONE_REPLY"
is_ok=0
[ "$STATUS" = 0 ] && [[ "$(block_reason)" == *$'```\n/write-plan .claude/plans/01-demo-change\n```' ]] &&
  [ "$(bg_calls)" = 0 ] && is_ok=1
check "own next-step line at a first stop: asks to end with the line's code block again, starts nothing yet" "$is_ok"

stop design-change "$DONE_REPLY" true
bg_line="$(grep $'\t--bg ' "$CLAUDE_LOG")"
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$(block_reason)" ] && [ "$(bg_calls)" = 1 ] && [ "${bg_line%%$'\t'*}" = "$PROJECT" ] &&
  [[ "$bg_line" == *"--permission-mode auto"* ]] && [[ "$bg_line" == *"--name Away: write-plan - demo change"* ]] &&
  [[ "$bg_line" == *'--settings {"worktree":{"bgIsolation":"none"}}'* ]] &&
  [[ "$bg_line" == *" /write-plan .claude/plans/01-demo-change" ]] &&
  [ -d "$WORK/home/.claude/away/9f8e7d6c" ] && is_ok=1
check "own next-step line at the continued stop after the first: starts the next stage once, in the project, \
away on for it" "$is_ok"

stop design-change "$DONE_REPLY" true p2
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && [ "$(bg_calls)" = 1 ] && is_ok=1
check "a second continued stop with the line starts nothing more" "$is_ok"
rm -rf "${WORK:?}"

QUESTION_REPLY="Should the cache live in memory or on disk? I recommend memory."

new_case
away_on
answer "$QUESTION_REPLY"
is_ok=0
[ "$STATUS" = 0 ] && [[ "$(block_reason)" == *"recommended answer"* ]] && [ "$(model_calls)" = 1 ] && is_ok=1
check "a question while away, in any session: the session goes on, told to take its recommended answer" "$is_ok"
rm -rf "${WORK:?}"

new_case
switch ""
stop write-plan "$QUESTION_REPLY"
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && [ ! -s "$CLAUDE_LOG" ] && is_ok=1
check "a stage's own check leaves a question to the check every session runs" "$is_ok"
answer "$DONE_REPLY" true
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && [ ! -s "$CLAUDE_LOG" ] && is_ok=1
check "the check every session runs leaves a next-step line to the stage's own check" "$is_ok"
answer $'Done.\n\n/implement .claude/plans/01-demo-change' true
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && [ ! -s "$CLAUDE_LOG" ] && is_ok=1
check "the check every session runs leaves another stage's next-step line alone too" "$is_ok"
rm -rf "${WORK:?}"

new_case
switch ""
answer "Away mode is on for this session."
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && [ ! -s "$CLAUDE_LOG" ] && is_ok=1
answer "$QUESTION_REPLY" false p2
[ "$STATUS" = 0 ] && [ -n "$(block_reason)" ] || is_ok=0
check "the reply to /away itself ends silently, with no model call; the next reply is checked" "$is_ok"
rm -rf "${WORK:?}"

# expect_no_hand_over <name> <silent|note|starter-note> — no session started and no model call; a note tells the
# developer why
expect_no_hand_over() {
  local is_ok=0
  if [ "$STATUS" = 0 ] && [ -z "$(block_reason)" ] && [ ! -s "$CLAUDE_LOG" ]; then
    case "$2" in
      silent) [ -z "$OUT" ] && is_ok=1 ;;
      starter-note) [[ "$OUT" == *"the next-stage starter failed"* ]] && is_ok=1 ;;
      note) [[ "$(jq -r '.systemMessage // empty' <<<"$OUT")" == "Away mode: did not start the next stage"* ]] &&
        is_ok=1 ;;
    esac
  fi
  check "$1" "$is_ok"
}

for scenario in "design-change|another stage's line|/implement .claude/plans/01-demo-change|silent" \
  "design-change|another stage's line that cannot be started|/implement .claude/plans/02-missing|silent" \
  "validate|validate, which has no next-step line|/validate .claude/plans/01-demo-change|silent" \
  "design-change|its own line that cannot be started|/write-plan .claude/plans/02-missing|note"; do
  IFS='|' read -r stage name line expected <<<"$scenario"
  new_case
  switch ""
  stop "$stage" $'Done.\n\n'"$line" true
  expect_no_hand_over "no hand-over and no model call for $name" "$expected"
  rm -rf "${WORK:?}"
done

new_case
MODE=default
switch ""
is_ok=0
[[ "$(jq -r '.hookSpecificOutput.additionalContext' <<<"$OUT")" == *"will not start the next stage"* ]] && is_ok=1
check "/away outside auto mode says the session will not start the next stage by itself" "$is_ok"
stop design-change "$DONE_REPLY"
expect_no_hand_over "a session not in auto mode never starts the next stage" note
rm -rf "${WORK:?}"

new_case
switch ""
stop design-change "$DONE_REPLY" true
switch ""
stop design-change "$DONE_REPLY" true p2
is_ok=0
[ "$STATUS" = 0 ] && [ "$(bg_calls)" = 1 ] && is_ok=1
check "typing /away again while on changes nothing: the next stage is not started a second time" "$is_ok"
rm -rf "${WORK:?}"

new_case
switch ""
stop design-change "$DONE_REPLY" true
: >"$CLAUDE_LOG"
stop design-change "$DONE_REPLY" false p2
expect_no_hand_over "a session that already handed over: a later next-step line is not asked for again, with a note" \
  note
rm -rf "${WORK:?}"

new_case
switch ""
answer "Waiting for the review to finish." false p1 '[{"id": "t1", "type": "subagent", "status": "running"}]'
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$OUT" ] && [ ! -s "$CLAUDE_LOG" ] && is_ok=1
check "background work still running: the check does nothing" "$is_ok"

# expect_stop_note <name> — the session may stop, and the developer is told why
expect_stop_note() {
  local is_ok=0
  [ "$STATUS" = 0 ] && [ -z "$(block_reason)" ] &&
    [[ "$(jq -r '.systemMessage // empty' <<<"$OUT")" == "Away mode: "* ]] && is_ok=1
  check "$1" "$is_ok"
}

FAKE_VERDICT=stuck
answer "The build needs a login I do not have." false p2
expect_stop_note "stuck: the session stops with a note"
FAKE_VERDICT=fail
answer "Something odd happened." false p3
expect_stop_note "the model call fails: the session stops with a note"
rm -rf "${WORK:?}"

new_case
switch ""
FAKE_BG=refused
stop design-change "$DONE_REPLY" true
expect_stop_note "the next stage cannot be started: the session stops with a note"
is_ok=0
[[ "$OUT" == *"Workspace not trusted."* ]] && is_ok=1
unset FAKE_BG
stop design-change "$DONE_REPLY" true p2
[ -z "$OUT" ] && [ "$(bg_calls)" = 2 ] || is_ok=0
check "that note gives Claude Code's message, and a later stop can start the stage" "$is_ok"
rm -rf "${WORK:?}"

new_case
switch ""
mkdir -p "$WORK/repo/hooks" && cp "$HOOK" "$WORK/repo/hooks/"
run "$WORK/repo/hooks/away.sh" "$(stop_input "$DONE_REPLY" true p1 '[]')" check design-change 2>/dev/null
expect_no_hand_over "a missing starter: the stage's own check says why nothing started" starter-note
mkdir -p "$WORK/repo/scripts" && cp "$(dirname "$HOOK")/../scripts/next-stage.sh" "$WORK/repo/scripts/"
run "$WORK/repo/hooks/away.sh" "$(stop_input "$DONE_REPLY" true p2 '[]')" check design-change
is_ok=0
[[ "$(jq -r '.systemMessage // empty' <<<"$OUT")" == *"could not be read"* ]] && is_ok=1
check "an unreadable list of next-step lines: the stage's own check says so" "$is_ok"
rm -rf "${WORK:?}"

new_case
away_on
continued=0
for n in $(seq 1 20); do
  answer "$QUESTION_REPLY" true "p$n"
  [ -n "$(block_reason)" ] && continued=$((continued + 1))
done
answer "$QUESTION_REPLY" true p21
is_ok=0
[ "$continued" = 20 ] && is_ok=1
check "a session is continued 20 times" "$is_ok"
expect_stop_note "the 21st continuation: the session stops with a note"
rm -rf "${WORK:?}"

new_case
away_on
for n in 1 2 3; do
  DOTCLAUDE_AWAY_MAX_CONTINUATIONS=2 answer "$QUESTION_REPLY" true "p$n"
done
expect_stop_note "DOTCLAUDE_AWAY_MAX_CONTINUATIONS=2: the third continuation stops the session"
away_on
DOTCLAUDE_AWAY_MAX_CONTINUATIONS=2 answer "$QUESTION_REPLY" true p4
expect_stop_note "typing /away again while on keeps the count: the session still stops at the limit"
rm -rf "${WORK:?}"

new_case
away_on
input="$(stop_input "$QUESTION_REPLY" false p1 '[]')"
for copy in 1 2; do
  HOME="$WORK/home" PATH="$WORK/bin:$PATH" CLAUDE_PROJECT_DIR="$PROJECT" CLAUDE_LOG="$CLAUDE_LOG" \
    bash "$HOOK" answer <<<"$input" >"$WORK/out-$copy" &
done
wait
is_ok=0
[ "$(model_calls)" = 1 ] && [ "$(cat "$WORK"/out-* | grep -c '"block"')" = 1 ] && is_ok=1
STATUS=0 OUT="$(cat "$WORK"/out-*)"
check "two copies of the check on one stop: one model call, one continuation" "$is_ok"
rm -rf "${WORK:?}"

# --- /away-next: starts the last reply's next-step line in the background, from a session with away mode off ---

# away_next <last reply> [args] [reply id] — the session's record ends with that reply, then the developer types
# /away-next
away_next() {
  transcript "$1" "${3:-reply-1}"
  run_hook next "$(typed away-next "${2:-}")"
}

new_case
away_next "$DONE_REPLY"
bg_line="$(grep $'\t--bg ' "$CLAUDE_LOG")"
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$(block_reason)" ] && [ "$(bg_calls)" = 1 ] && [ "$(model_calls)" = 0 ] &&
  [ "${bg_line%%$'\t'*}" = "$PROJECT" ] && [[ "$bg_line" == *"--permission-mode auto"* ]] &&
  [[ "$bg_line" == *"--name Away: write-plan - demo change"* ]] &&
  [[ "$bg_line" == *" /write-plan .claude/plans/01-demo-change" ]] &&
  [ -d "$WORK/home/.claude/away/9f8e7d6c" ] && [ ! -e "$WORK/home/.claude/away/${SESSION:0:8}" ] &&
  [[ "$(context_text)" == *"Away: write-plan - demo change"* ]] && is_ok=1
check "/away-next starts the last reply's next-step line in the background with away mode on for it; this \
session stays without away mode" "$is_ok"

away_next "$DONE_REPLY"
is_ok=0
[ "$STATUS" = 0 ] && [[ "$(block_reason)" == *"already started"* ]] && [ "$(bg_calls)" = 1 ] && is_ok=1
check "/away-next again after the same reply starts nothing more" "$is_ok"

away_next "$DONE_REPLY" "" reply-2
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$(block_reason)" ] && [ "$(bg_calls)" = 2 ] && is_ok=1
check "/away-next starts a stage again that was revised and finished again with the same line" "$is_ok"
rm -rf "${WORK:?}"

new_case
away_next $'Done.\n\n/write-plan .claude/plans/01-demo-change'
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$(block_reason)" ] && [ "$(bg_calls)" = 1 ] && is_ok=1
check "/away-next also starts a next-step line outside a code block" "$is_ok"
rm -rf "${WORK:?}"

# expect_next_refused <name> <reason part> — /away-next is refused with a reason naming why, and starts nothing
expect_next_refused() {
  local is_ok=0
  [ "$STATUS" = 0 ] && [[ "$(block_reason)" == *"$2"* ]] && [ ! -s "$CLAUDE_LOG" ] &&
    [ ! -e "$WORK/home/.claude/away/${SESSION:0:8}" ] && is_ok=1
  check "$1" "$is_ok"
}

new_case
away_next "All done, nothing else to do."
expect_next_refused "/away-next is refused when the last reply has no next-step line" "next-step line"
away_next $'Done.\n\n/write-plan .claude/plans/02-missing'
expect_next_refused "/away-next is refused for a line that cannot be started, with the reason" "does not exist"
rm -rf "${WORK:?}"

new_case
MODE=default
away_next "$DONE_REPLY"
expect_next_refused "/away-next is refused outside auto mode" "auto mode"
unset MODE
away_next "$DONE_REPLY" "now"
expect_next_refused "/away-next with an argument is refused with the usage line" "Usage: /away-next"
rm -rf "${WORK:?}"

new_case
FAKE_BG=refused
away_next "$DONE_REPLY"
is_ok=0
[ "$STATUS" = 0 ] && [[ "$(block_reason)" == *"Workspace not trusted."* ]] && is_ok=1
unset FAKE_BG
away_next "$DONE_REPLY"
[ -z "$(block_reason)" ] && [ "$(bg_calls)" = 2 ] || is_ok=0
check "/away-next whose background start fails is refused with Claude Code's message, and can be typed again" "$is_ok"
rm -rf "${WORK:?}"

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
