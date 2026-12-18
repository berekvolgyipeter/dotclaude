#!/usr/bin/env bash
# Behavior tests for scripts/next-stage.sh (which next-step line a reply ends with, whether it can be started, and
# starting it once as a background session). The fixtures fake `claude`, so no real session starts.

set -uo pipefail

# shellcheck source=tests/lib/stage-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/stage-fixtures.sh"
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SCRIPT="$REPO/scripts/next-stage.sh"

# --- read: the line a reply ends with ---

# read_reply <reply> — reads the reply's text from stdin
read_reply() { run "$SCRIPT" "$1" read "$PROJECT"; }

# field <key> — that key of the printed object, empty when it is missing
field() { jq -r --arg k "$1" '.[$k] // empty' <<<"$OUT" 2>/dev/null; }

# is_json <json> — the script printed exactly this object
is_json() { [ "$STATUS" = 0 ] && [ "$(jq -cS . <<<"$OUT" 2>/dev/null)" = "$(jq -cS . <<<"$1")" ]; }

new_case
read_reply "All done, nothing else to do."
is_ok=0
is_json '{}' && is_ok=1
check "read: a reply that does not end with a next-step line" "$is_ok"
read_reply $'/write-plan .claude/plans/01-demo-change\n\nShall I go on?'
is_ok=0
is_json '{}' && is_ok=1
check "read: a next-step line that is not the last line does not count" "$is_ok"

# stage that ends with the line | the line as the reply writes it | the line as read
mkdir -p "$PROJECT/.claude/plans/demo-change"
while IFS='|' read -r stage written line; do
  written="${written/PROJECT/$PROJECT}" line="${line/PROJECT/$PROJECT}"
  read_reply $'Done.\n\n'"$written"$'\n\n'
  is_ok=0
  is_json "$(jq -cn --arg l "$line" --arg s "$stage" '{line: $l, stage: $s}')" && is_ok=1
  check "read: can be started: $written" "$is_ok"
done <<'LINES'
design-change|/write-plan .claude/plans/01-demo-change|/write-plan .claude/plans/01-demo-change
write-plan|/implement .claude/plans/01-demo-change|/implement .claude/plans/01-demo-change
implement|`/validate .claude/plans/01-demo-change/`|/validate .claude/plans/01-demo-change/
design-change|/write-plan @.claude/plans/01-demo-change|/write-plan @.claude/plans/01-demo-change
design-change|/write-plan PROJECT/.claude/plans/01-demo-change|/write-plan PROJECT/.claude/plans/01-demo-change
design-change|  /write-plan .claude/plans/demo-change  |/write-plan .claude/plans/demo-change
LINES

while IFS='|' read -r name stage line reason; do
  read_reply $'Done.\n\n'"$line"
  is_ok=0
  [ "$STATUS" = 0 ] && [ "$(field line)" = "$line" ] && [ "$(field stage)" = "$stage" ] &&
    [[ "$(field reason)" == *"$reason"* ]] && is_ok=1
  check "read: cannot be started, with the reason: $name" "$is_ok"
done <<'LINES'
a repo named as well|design-change|/write-plan .claude/plans/01-demo-change api|one change folder
no change folder|implement|/validate|one change folder
a retro report|retro|/design-change ~/.claude/retros/r.md|one change folder
a missing change folder|design-change|/write-plan .claude/plans/02-missing|/plans/02-missing does not exist
LINES
rm -rf "${WORK:?}"

# --- read: the last reply in a session's record ---

new_case
transcript "$DONE_REPLY" reply-7
run "$SCRIPT" "" read "$PROJECT" "$TRANSCRIPT"
is_ok=0
is_json '{"line": "/write-plan .claude/plans/01-demo-change", "stage": "design-change", "reply": "reply-7"}' && is_ok=1
check "read: finds the main session's last reply past tool calls, subagent replies and Claude Code's notices" "$is_ok"
transcript "The answer to your side question."
run "$SCRIPT" "" read "$PROJECT" "$TRANSCRIPT"
is_ok=0
is_json '{}' && is_ok=1
check "read: a side question after the next-step line leaves no line to start" "$is_ok"
run "$SCRIPT" "" read "$PROJECT" "$WORK/missing.jsonl"
is_ok=0
is_json '{}' && is_ok=1
check "read: a missing record means no reply yet" "$is_ok"
rm -rf "${WORK:?}"

new_case
mkdir -p "$WORK/repo/scripts" && cp "$SCRIPT" "$WORK/repo/scripts/"
run "$WORK/repo/scripts/next-stage.sh" "$DONE_REPLY" read "$PROJECT"
is_ok=0
[ "$STATUS" = 0 ] && [[ "$(field reason)" == *"could not be read"* ]] && [ -z "$(field line)" ] && is_ok=1
check "read: an unreadable list of lines gives a reason, not \"no next-step line\"" "$is_ok"
rm -rf "${WORK:?}"

# --- start ---

LINE="/write-plan .claude/plans/01-demo-change"

# start <line> <permission mode> <name prefix> [reply]
start() { run "$SCRIPT" "" start "$PROJECT" "$@"; }

# expect_refused <name> <reason part> <background starts so far>
expect_refused() {
  local is_ok=0
  [ "$STATUS" = 0 ] && [ -z "$(field session)" ] && [[ "$(field reason)" == *"$2"* ]] && [ "$(bg_calls)" = "$3" ] &&
    is_ok=1
  check "$1" "$is_ok"
}

new_case
start "$LINE" auto "Night: "
is_ok=0
is_json "{\"session\": \"$NEW_SESSION\", \"name\": \"Night: write-plan - demo change\"}" && [ "$(bg_calls)" = 1 ] &&
  [ "$(bg_line)" = "$PROJECT"$'\t'"--bg --permission-mode auto --name Night: write-plan - demo change --settings \
{\"worktree\":{\"bgIsolation\":\"none\"}} $LINE" ] && is_ok=1
check "start: one background session in the project's working copy, with the approval setting and the name prefix" \
  "$is_ok"
start "$LINE" "" ""
is_ok=0
[ "$(field name)" = "write-plan - demo change" ] && [[ "$(bg_line)" != *"--permission-mode"* ]] &&
  [[ "$(bg_line)" == *"--name write-plan - demo change --settings"* ]] && is_ok=1
check "start: no approval setting leaves the developer's default; no prefix adds nothing to the name" "$is_ok"
mkdir -p "$PROJECT/.claude/plans/demo-change"
for folder in @.claude/plans/01-demo-change .claude/plans/01-demo-change/ .claude/plans/demo-change; do
  start "/validate $folder" auto ""
  is_ok=0
  [ "$(field name)" = "validate - demo change" ] && is_ok=1
  check "start: the session is named after the stage and the change for $folder" "$is_ok"
done
rm -rf "${WORK:?}"

new_case
start "/write-plan .claude/plans/02-missing" auto "" reply-1
expect_refused "start: checks the line itself and refuses a missing change folder" "does not exist" 0
start "rm -rf /" auto "" reply-1
expect_refused "start: refuses a line that is no next-step line" "not a next-step line" 0
start "$LINE" auto "" "../escape"
expect_refused "start: refuses a reply id that cannot safely name a folder" "id" 0
start "$LINE" auto "" ""
expect_refused "start: refuses an empty reply id" "id" 0
start "$LINE" auto "" reply-1
is_ok=0
[ "$(field session)" = "$NEW_SESSION" ] && [ "$(bg_calls)" = 1 ] && is_ok=1
check "start: a refused line leaves the reply free to be started" "$is_ok"
start "$LINE" auto "" reply-1
expect_refused "start: the same reply is started only once" "already started" 1
start "$LINE" auto "" reply-2
is_ok=0
[ "$(field session)" = "$NEW_SESSION" ] && [ "$(bg_calls)" = 2 ] && is_ok=1
check "start: a new reply with the same line starts again" "$is_ok"
rm -rf "${WORK:?}"

new_case
FAKE_BG=refused
start "$LINE" auto "" reply-1
expect_refused "start: a failed start reports Claude Code's message on one line" \
  "Workspace not trusted. Run \`claude\` once and accept the trust prompt, then retry." 1
FAKE_BG=none
start "$LINE" auto "" reply-1
expect_refused "start: a failed start without a message still gives a reason" "gave no message" 2
unset FAKE_BG
start "$LINE" auto "" reply-1
is_ok=0
[ "$(field session)" = "$NEW_SESSION" ] && is_ok=1
check "start: a failed start can be tried again" "$is_ok"
rm -rf "${WORK:?}"

# days_ago <n> — a touch -t time n days back (BSD date, else GNU date)
days_ago() { date -v-"$1"d +%Y%m%d%H%M 2>/dev/null || date -d "-$1 days" +%Y%m%d%H%M; }

new_case
start "$LINE" auto "" old-reply
start "$LINE" auto "" recent-reply
touch -t "$(days_ago 31)" "$WORK/home/.claude/next-stage/old-reply"
touch -t "$(days_ago 29)" "$WORK/home/.claude/next-stage/recent-reply"
start "$LINE" auto "" new-reply
is_ok=0
[ "$(cd "$WORK/home/.claude/next-stage" && echo *)" = "new-reply recent-reply" ] && is_ok=1
check "start: deletes the records of replies started more than 30 days ago" "$is_ok"
rm -rf "${WORK:?}"

new_case
mkdir -p "$WORK/home/.claude" && touch "$WORK/home/.claude/next-stage"
start "$LINE" auto "" reply-1
expect_refused "start: starts nothing when it cannot record the reply, and says so" "could not be recorded" 0
rm -rf "${WORK:?}"

new_case
run "$SCRIPT" "" start "$PROJECT" "$LINE" 2>/dev/null
is_ok=0
[ "$STATUS" = 1 ] && [ -z "$OUT" ] && [ ! -s "$CLAUDE_LOG" ] && is_ok=1
check "misuse prints no answer and exits 1" "$is_ok"
rm -rf "${WORK:?}"

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
