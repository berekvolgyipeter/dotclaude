#!/bin/bash
# Away mode: a per-session switch that says the developer is not at the computer. Every mode reads the hook's JSON on
# stdin, and exit 0 with no output always means "do nothing".
#   switch (UserPromptExpansion on /away): no argument → on for this session; `off` → off; anything else is refused.
#   signal (UserPromptSubmit): while away, shows the developer the away line and tells Claude that away mode is on.
#   check <stage> (Stop, in a stage skill): while away in an auto-mode session, a reply ending with the stage's own
#   next-step line starts the next stage in a new background session, once per session; any other reply is left to
#   answer.
#   answer (Stop): while away, a question is answered with the away message, and anything else but a next-step line
#   lets the session stop with a note.
#   guard (PermissionRequest): while away, refuses every permission request and question.
#   next (UserPromptExpansion on /away-next): starts the next-step line the session's last reply ended with as a new
#   background session with away mode on, as a stage's check does; this session's own away mode is left as it is.
# DOTCLAUDE_AWAY_MARKER_DAYS sets how many days an untouched marker stays on (default 7);
# DOTCLAUDE_AWAY_MAX_CONTINUATIONS how many times answer continues one session (default 20).

set -uo pipefail

AWAY_DIR="$HOME/.claude/away"
# Resolve through the install symlink, so the table is read from this repo.
SELF="${BASH_SOURCE[0]}"
[ -L "$SELF" ] && SELF="$(readlink "$SELF")"
PLANNING_CONTEXT="$(dirname "$SELF")/../shared/planning-context.md"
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

# The Next-step line section's table rows, as "<stage>|<template>": the template is the line's first code span,
# empty for a stage with none (like validate).
stage_table() {
  sed -n '/^### [0-9.]* *Next-step line$/,/^### /p' "$PLANNING_CONTEXT" 2>/dev/null |
    awk -F'|' '$2 ~ /^ *`[a-z-]+` *$/ { stage = $2; gsub(/[ `]/, "", stage)
      template = ""; if (match($3, /`[^`]*`/)) template = substr($3, RSTART + 1, RLENGTH - 2)
      print stage "|" template }'
}

# The template of the stage's next-step line; fails when the table has no row for the stage.
stage_template() {
  stage_table | awk -F'|' -v stage="$1" '$1 == stage { print $2; found = 1; exit } END { exit !found }'
}

# is_next_step_line <line> — the line starts with the command of any stage's next-step line
is_next_step_line() {
  local command
  while IFS= read -r command; do
    [ -n "$command" ] && [[ $1 == "$command" || $1 == "$command "* ]] && return 0
  done < <(stage_table | sed -n 's/^[^|]*|\(\/[^ ]*\).*/\1/p')
  return 1
}

# own_folder <template> <line> — the change folder the line names, when the line is exactly the template's form
own_folder() {
  local command="${1%% *}"
  [ "${1#* }" = "<change folder>" ] && [[ $2 =~ ^"$command "([^[:space:]]+)$ ]] && echo "${BASH_REMATCH[1]}"
}

# The last non-blank line of the text on stdin, trimmed, with backticks around it dropped. A code block's bare fence
# is no line of its own, so a command in a closing code block is found like a plain one.
last_line_of() {
  # shellcheck disable=SC2016  # the backticks are the characters to drop
  tr -d '\r' | awk 'NF && !/^[[:space:]]*```+[[:space:]]*$/ { line = $0 } END { print line }' |
    sed -E 's/^[[:space:]`]+|[[:space:]`]+$//g'
}

# The last line of the reply that just ended, as last_line_of finds it.
last_line() {
  jq -r '.last_assistant_message // empty' <<<"$INPUT" | last_line_of
}

# The text of the main session's last reply in its transcript; subagents' replies and tool calls are skipped.
last_reply_text() {
  local transcript
  transcript=$(jq -r '.transcript_path // empty' <<<"$INPUT")
  [ -f "$transcript" ] || return 0
  jq -Rr 'fromjson? | select(.type == "assistant" and (.isSidechain | not)) | .message.content
    | [if type == "array" then .[] | select(.type == "text") | .text else tostring end] | join("\n")
    | select(test("\\S")) | @json' "$transcript" | tail -n 1 | jq -r '. // empty'
}

# stage_folder <line> — the change folder a next-step line names, when it has the form of its stage's line
stage_folder() {
  local template
  template=$(stage_table | awk -F'|' -v command="${1%% *}" '{ split($2, word, " ") } word[1] == command \
    { print $2; exit }')
  [ -n "$template" ] && own_folder "$template" "$1"
}

# folder_path <folder> <project> — the change folder's path, relative ones taken from the project folder
folder_path() {
  local path="${1#@}"
  [[ $path == /* ]] || path="$2/$path"
  echo "$path"
}

# note <text> — lets the session stop and tells the developer why away mode did not carry on
note() {
  jq -cn --arg m "Away mode: $1" '{systemMessage: $m}'
}

# hand_over <claim> <line> <folder> <project> — starts the line as a new background session in the project folder,
# with away mode on for it, and prints its name; only whichever caller creates the claim folder first. Fails with 1
# when the claim was already taken, and with 2, releasing the claim, when the session could not be started.
hand_over() {
  local claim="$1" line="$2" folder="$3" project="$4" name output id
  mkdir -p "$(dirname "$claim")" && mkdir "$claim" 2>/dev/null || return 1
  folder="${folder%/}"
  # "Away: <stage> - <change folder without its number>", e.g. "Away: implement - away mode".
  name="${line%% *}"
  folder="${folder##*/}"
  [[ "$folder" =~ ^[0-9]+-(.+)$ ]] && folder="${BASH_REMATCH[1]}"
  name="Away: ${name#/} - ${folder//-/ }"
  output=$(cd "$project" && claude --bg --permission-mode auto --name "$name" \
    --settings '{"worktree":{"bgIsolation":"none"}}' "$line" 2>&1 </dev/null)
  id=$(LC_ALL=C sed -n 's/.*backgrounded · \([A-Za-z0-9-]\{8\}\) · .*/\1/p' <<<"$output" | head -n 1)
  if [ -z "$id" ]; then
    rm -rf "$claim"
    return 2
  fi
  mkdir -p "$AWAY_DIR/$id"
  printf 'line: %s\nsession: %s\nname: %s\nat: %s\n' "$line" "$id" "$name" "$(date '+%F %T')" >"$claim/record"
  echo "$name"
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
  local stage="$1" dir template line command project folder
  dir=$(live_marker) || exit 0
  template=$(stage_template "$stage") || exit 0
  line=$(last_line)
  if is_next_step_line "$line"; then
    # Only this stage's own line, naming one existing change folder, is handed over; another stage's line is the
    # developer's.
    command="${template%% *}"
    [ -n "$command" ] && [[ $line == "$command" || $line == "$command "* ]] || exit 0
    folder=$(own_folder "$template" "$line") || {
      note "did not start the next stage ($line): only a line naming one change folder is started."
      exit 0
    }
    project="${CLAUDE_PROJECT_DIR:-$(jq -r '.cwd // empty' <<<"$INPUT")}"
    if [ ! -d "$(folder_path "$folder" "$project")" ]; then
      note "did not start the next stage ($line): the change folder does not exist."
      exit 0
    fi
    # The next stage runs in auto mode, so it is started only from a session the developer already runs in auto mode.
    if [ "$(jq -r '.permission_mode // empty' <<<"$INPUT")" != auto ]; then
      note "did not start the next stage ($line): this session is not in auto mode."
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
    hand_over "$dir/handed-over" "$line" "$folder" "$project" >/dev/null
    [ $? != 2 ] || note "could not start the next stage ($line); type that command to start it."
  fi
}

next() {
  local id args line folder project dir claim name status
  id=$(jq -r '.session_id // empty' <<<"$INPUT")
  [[ $id =~ ^[A-Za-z0-9-]{8} ]] || exit 0
  prune
  args=$(jq -r '.command_args // empty' <<<"$INPUT" | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')
  [ -z "$args" ] || { block "Usage: /away-next"; exit 0; }
  # The next stage runs in auto mode, so it is started only from a session the developer already runs in auto mode.
  if [ "$(jq -r '.permission_mode // empty' <<<"$INPUT")" != auto ]; then
    block "Away mode: did not start the next stage: this session is not in auto mode."
    exit 0
  fi
  line=$(last_reply_text | last_line_of)
  if ! is_next_step_line "$line"; then
    block "Away mode: did not start a next stage: the last reply did not end with a next-step line."
    exit 0
  fi
  folder=$(stage_folder "$line") || {
    block "Away mode: did not start the next stage ($line): only a line naming one change folder is started."
    exit 0
  }
  project="${CLAUDE_PROJECT_DIR:-$(jq -r '.cwd // empty' <<<"$INPUT")}"
  if [ ! -d "$(folder_path "$folder" "$project")" ]; then
    block "Away mode: did not start the next stage ($line): the change folder does not exist."
    exit 0
  fi
  # While away, the stage's own check and /away-next share one claim, so only one of them starts the next stage.
  # Otherwise one start per reply's line, however often /away-next is typed after it.
  if dir=$(live_marker); then
    claim="$dir/handed-over"
  else
    claim="$AWAY_DIR/next-${id:0:8}/$(printf '%s' "$line" | cksum | tr -d ' ')"
  fi
  name=$(hand_over "$claim" "$line" "$folder" "$project")
  status=$?
  case "$status" in
    0) context UserPromptExpansion "Away mode started $line as a new background session, \"$name\", with away mode \
on for it. Away mode in this session did not change." ;;
    1) block "Away mode: did not start the next stage ($line): this session already started it." ;;
    *) block "Away mode: could not start the next stage ($line); type /away-next again, or the line itself." ;;
  esac
}

answer() {
  local dir count
  dir=$(live_marker) || exit 0
  if [ -e "$dir/just-switched" ]; then
    rm -f "$dir/just-switched"
    exit 0
  fi
  # A next-step line is the stage's own check's to act on.
  ! is_next_step_line "$(last_line)" || exit 0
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
