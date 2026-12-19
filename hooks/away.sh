#!/bin/bash
# Away mode: a per-session switch that says the developer is not at the computer. Every mode reads the hook's JSON on
# stdin, and exit 0 with no output always means "do nothing".
#   switch (UserPromptExpansion on /away): no argument → on for this session; `off` → off; anything else is refused.
#   signal (UserPromptSubmit): while away, shows the developer the away line and tells Claude that away mode is on.
#   check <stage> (Stop, in a stage skill): while away in an auto-mode session, a reply ending with the stage's own
#   next-step line starts the next stage in a new background session, once per session; any other reply is left to
#   answer. When the starter fails, the developer is told why.
#   answer (Stop): while away, a question is answered with the away message, and anything else but a next-step line
#   lets the session stop with a note.
#   guard (PermissionRequest): while away, refuses every permission request and question.
#   next (UserPromptExpansion on /away-next): starts the next-step line the session's last reply ended with as a new
#   background session with away mode on, as a stage's check does, once per finished reply; this session's own away
#   mode is left as it is.
# scripts/next-stage.sh recognizes the next-step lines and starts them.
# DOTCLAUDE_AWAY_MARKER_DAYS sets how many days an untouched marker stays on (default 7);
# DOTCLAUDE_AWAY_MAX_CONTINUATIONS how many times answer continues one session (default 20).

set -uo pipefail

AWAY_DIR="$HOME/.claude/away"
# Resolve through the install symlink, so the starter works before `make install` links it.
SELF="${BASH_SOURCE[0]}"
[ -L "$SELF" ] && SELF="$(readlink "$SELF")"
NEXT_STAGE="$(dirname "$SELF")/../scripts/next-stage.sh"
STARTER_FAILED="the next-stage starter failed"
# The most times answer continues one session, so a misjudging model cannot keep it going forever:
# DOTCLAUDE_AWAY_MAX_CONTINUATIONS, default 20.
MAX_CONTINUATIONS="${DOTCLAUDE_AWAY_MAX_CONTINUATIONS:-20}"
[[ $MAX_CONTINUATIONS =~ ^[1-9][0-9]{0,4}$ ]] || MAX_CONTINUATIONS=20
AWAY_LINE="Away mode is on — \`/away off\` to end it"
GUARD_MESSAGE="Away mode is on: the developer is not here to answer this request, so skip or decide, and note it. \
Skip the step, or take your recommended answer yourself, and record it in the decided-while-away list \
as ~/.claude/shared/away-mode.md says. Never look for another way to do what this refused."
AWAY_MESSAGE="Away mode is on: the developer is not at the computer, and nobody will answer this question, so don't \
wait for one. Answer it yourself: research what you need in the code and docs, take your recommended answer, \
record it in the decided-while-away list as ~/.claude/shared/away-mode.md says, and carry on with the \
task. When the choice needs the developer's own yes — anything irreversible or sent outward, such as a deletion, \
discarding work, a push, a post or a commit — skip that step and record it instead, as that file says."
CLASSIFY_PROMPT="A coding agent working alone, while its developer is away, just ended the reply in <reply> tags. \
Decide what the reply means, so a script knows whether to keep the agent going.
- question: the agent waits on a decision it could make itself. It asks the developer to choose, confirm, approve or \
answer something, often with a recommendation. The script will tell it to take its recommended answer and go on.
- stuck: anything else. The work is finished, even when the reply offers optional extra work or asks whether to act \
on an answer it gave; the agent asks to confirm something irreversible or sent outward (a deletion, discarding work, \
a push, a post, a commit); it reports a failure it cannot fix; it needs something only a person can give (a \
permission, a login, access, an outside action); or it is going in circles. The script then lets the session stop \
and wait for the developer.
When unsure, answer stuck: stopping only costs a wait, while keeping a session going by mistake can loop."
VERDICT_SCHEMA='{"type":"object","properties":{"verdict":{"type":"string","enum":["question","stuck"]}},'\
'"required":["verdict"],"additionalProperties":false}'

command -v jq >/dev/null || exit 0
INPUT=$(cat)

# This session's marker folder, named after the first 8 characters of its id; empty for an id that cannot name one.
marker() {
  local id
  id=$(jq -r '.session_id // empty' <<<"$INPUT")
  [[ $id =~ ^[A-Za-z0-9-]{8} ]] && printf '%s/%s' "$AWAY_DIR" "${id:0:8}"
}

# A marker counts only while touched within DOTCLAUDE_AWAY_MARKER_DAYS days (default 7).
max_age_minutes() {
  local days="${DOTCLAUDE_AWAY_MARKER_DAYS:-7}"
  [[ $days =~ ^[1-9][0-9]{0,4}$ ]] || days=7
  echo $((days * 1440))
}

# This session's marker folder when it is live; fails otherwise.
live_marker() {
  local dir
  dir=$(marker) && [ -d "$dir" ] && [ -n "$(find "$dir" -maxdepth 0 -mmin -"$(max_age_minutes)")" ] && echo "$dir"
}

# Deletes every marker past its age.
prune() {
  [ -d "$AWAY_DIR" ] || return 0
  find "$AWAY_DIR" -mindepth 1 -maxdepth 1 -type d ! -mmin -"$(max_age_minutes)" -exec rm -rf {} +
}

# context <event> <text> — adds the text to Claude's context
context() {
  jq -cn --arg e "$1" --arg t "$2" '{hookSpecificOutput: {hookEventName: $e, additionalContext: $t}}'
}

switch() {
  local dir args
  dir=$(marker) || exit 0
  prune
  args=$(jq -r '.command_args // empty' <<<"$INPUT") || exit 0
  args=$(sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"$args")
  case "$args" in
    "")
      # The reply to /away itself is no work to check: answer skips the next stop.
      mkdir -p "$dir" && touch "$dir" "$dir/just-switched" || exit 0
      if [ "$(jq -r '.permission_mode // empty' <<<"$INPUT")" = auto ]; then
        context UserPromptExpansion "Away mode is on for this session."
      else
        context UserPromptExpansion "Away mode is on for this session, but this session is not in auto mode, so it \
will not start the next stage by itself."
      fi
      ;;
    off)
      rm -rf "$dir"
      context UserPromptExpansion "Away mode is off for this session."
      ;;
    *) jq -cn '{decision: "block", reason: "Usage: /away [off]"}' ;;
  esac
}

signal() {
  live_marker >/dev/null || exit 0
  # The line is for the developer only; Claude gets a quiet note instead, so its replies stay free of it.
  context UserPromptSubmit "Away mode is on: follow ~/.claude/shared/away-mode.md." |
    jq -c --arg line "$AWAY_LINE" '. + {systemMessage: $line}'
}

# The session's project folder, which its change folders are relative to.
project_dir() {
  printf '%s' "${CLAUDE_PROJECT_DIR:-$(jq -r '.cwd // empty' <<<"$INPUT")}"
}

# field <key> <json> — that key's value, empty when it is missing
field() {
  jq -r --arg k "$1" '.[$k] // empty' <<<"$2"
}

# The starter's answer about the reply that just ended.
read_ended_reply() {
  jq -r '.last_assistant_message // empty' <<<"$INPUT" | bash "$NEXT_STAGE" read "$(project_dir)"
}

# note <text> — lets the session stop and tells the developer why away mode did not carry on
note() {
  jq -cn --arg m "Away mode: $1" '{systemMessage: $m}'
}

# start_away <line> [<reply>] — starts the line in auto mode, switches away mode on in the new session, and prints the
# starter's answer
start_away() {
  local line="$1" started id
  shift
  started=$(bash "$NEXT_STAGE" start "$(project_dir)" "$line" auto "Away: " "$@")
  id=$(field session "$started")
  [ -z "$id" ] || mkdir -p "$AWAY_DIR/$id"
  echo "$started"
}

# The small model's verdict on the reply: question or stuck; fails when the call fails.
classify() {
  local reply output
  reply=$(jq -r '.last_assistant_message // empty' <<<"$INPUT")
  output=$(claude -p --model haiku --setting-sources "" --tools "" --strict-mcp-config --output-format json \
    --json-schema "$VERDICT_SCHEMA" "$CLASSIFY_PROMPT"$'\n\n<reply>\n'"$reply"$'\n</reply>' 2>/dev/null </dev/null) &&
    jq -er '.structured_output.verdict | select(. == "question" or . == "stuck")' <<<"$output" 2>/dev/null
}

block() {
  jq -cn --arg r "$1" '{decision: "block", reason: $r}'
}

check() {
  local dir found line reason started
  dir=$(live_marker) || exit 0
  found=$(read_ended_reply)
  # Without the starter's answer nothing can be handed over, so the developer gets the cause instead of silence.
  if [ -z "$(field line "$found")" ] && [ "$found" != "{}" ]; then
    reason=$(field reason "$found")
    note "could not check this reply for a next-step line: ${reason:-$STARTER_FAILED}."
    exit 0
  fi
  # Only this stage's own line is handed over; another stage's line is the developer's.
  [ -n "$1" ] && [ "$(field stage "$found")" = "$1" ] || exit 0
  line=$(field line "$found")
  reason=$(field reason "$found")
  # The next stage runs in auto mode, so it is started only from a session the developer already runs in auto mode.
  [ -n "$reason" ] || [ "$(jq -r '.permission_mode // empty' <<<"$INPUT")" = auto ] ||
    reason="this session is not in auto mode"
  if [ -n "$reason" ]; then
    note "did not start the next stage ($line): $reason."
    exit 0
  fi
  if [ "$(jq -r '.stop_hook_active // false' <<<"$INPUT")" != true ]; then
    # A continued stop after a hand-over is the same finished stage seen twice: it stays silent below.
    if [ -d "$dir/handed-over" ]; then
      note "did not start the next stage ($line): this session already started one; type \`/away off\` then \
\`/away\` to allow another."
      exit 0
    fi
    block "Away mode: once every other check on this reply is settled, end your reply again with this \
command in a code block, with nothing after it:"$'\n```\n'"$line"$'\n```'
    exit 0
  fi
  mkdir "$dir/handed-over" 2>/dev/null || exit 0
  started=$(start_away "$line")
  if [ -z "$(field session "$started")" ]; then
    rmdir "$dir/handed-over"
    reason=$(field reason "$started")
    note "could not start the next stage ($line), so type that command to start it: \
${reason:-$STARTER_FAILED}"
  fi
}

next() {
  local args found line reason started
  prune
  args=$(jq -r '.command_args // empty' <<<"$INPUT" | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')
  [ -z "$args" ] || { block "Usage: /away-next"; exit 0; }
  # The next stage runs in auto mode, so it is started only from a session the developer already runs in auto mode.
  if [ "$(jq -r '.permission_mode // empty' <<<"$INPUT")" != auto ]; then
    block "Away mode: did not start the next stage: this session is not in auto mode."
    exit 0
  fi
  found=$(bash "$NEXT_STAGE" read "$(project_dir)" "$(jq -r '.transcript_path // empty' <<<"$INPUT")")
  line=$(field line "$found")
  reason=$(field reason "$found")
  [ -n "$found" ] || reason="$STARTER_FAILED"
  if [ -z "$line" ]; then
    block "Away mode: did not start a next stage: ${reason:-the last reply did not end with a next-step line}."
    exit 0
  fi
  if [ -z "$reason" ]; then
    started=$(start_away "$line" "$(field reply "$found")")
    if [ -n "$(field session "$started")" ]; then
      context UserPromptExpansion "Away mode started $line as a new background session, \
\"$(field name "$started")\", with away mode on for it. Away mode in this session did not change."
      exit 0
    fi
    reason=$(field reason "$started")
  fi
  block "Away mode: did not start the next stage ($line): ${reason:-$STARTER_FAILED}"
}

answer() {
  local dir count
  dir=$(live_marker) || exit 0
  if [ -e "$dir/just-switched" ]; then
    rm -f "$dir/just-switched"
    exit 0
  fi
  # A next-step line is the stage's own check's to act on.
  [ -z "$(field line "$(read_ended_reply)")" ] || exit 0
  # Background work wakes the session by itself when it finishes.
  [ "$(jq -r '.background_tasks // [] | length' <<<"$INPUT")" = 0 ] || exit 0
  # One stop can arrive more than once; only the copy of answer that claims it first goes on.
  mkdir -p "$dir/claims" &&
    mkdir "$dir/claims/$(jq -r '[.prompt_id, .stop_hook_active, .last_assistant_message] | tostring' <<<"$INPUT" |
      cksum | tr -d ' ')" 2>/dev/null || exit 0
  count=$(cat "$dir/continuations" 2>/dev/null)
  [[ $count =~ ^[0-9]+$ ]] || count=0
  if ((count >= MAX_CONTINUATIONS)); then
    note "this session stopped: away mode already continued it $MAX_CONTINUATIONS times; type \`/away off\` \
then \`/away\` to reset the count."
    exit 0
  fi
  case "$(classify)" in
    question)
      echo $((count + 1)) >"$dir/continuations"
      block "$AWAY_MESSAGE"
      ;;
    stuck) note "this session stopped: its last reply is finished work, or needs you to go on." ;;
    *) note "this session stopped: the check could not read its last reply." ;;
  esac
}

guard() {
  live_marker >/dev/null || exit 0
  jq -cn --arg m "$GUARD_MESSAGE" '{hookSpecificOutput: {hookEventName: "PermissionRequest",
    decision: {behavior: "deny", message: $m}}}'
}

case "${1:-}" in
  switch) switch ;;
  signal) signal ;;
  guard) guard ;;
  check) check "${2:-}" ;;
  answer) answer ;;
  next) next ;;
  *)
    echo "usage: away.sh switch|signal|guard|answer|next|check <stage>" >&2
    exit 1
    ;;
esac
exit 0
