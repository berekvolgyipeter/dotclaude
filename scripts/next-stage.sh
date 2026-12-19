#!/usr/bin/env bash
# The next-stage starter: which next-step line a finished stage's reply ends with, whether it can be started, and
# starting it once as a background session. The lines are the ones shared/planning-context.md lists.
# Usage: next-stage.sh read <project dir> [<transcript>]
# Usage: next-stage.sh start <project dir> <line> <permission mode> <name prefix> [<reply>]
# Every call prints one JSON object. read takes the session's last reply from the transcript, or a reply's text on
# stdin without one, and prints:
#   {}                       no reply yet, or it does not end with a next-step line
#   {line, stage, reply?}    it ends with one that can be started; stage is the stage that ends with it, and reply the
#                            reply's id in the transcript
#   {line, stage, reason}    it ends with one that cannot be started
#   {reason}                 the list of next-step lines could not be read
# start checks the line itself. An empty permission mode leaves the developer's default, and an empty prefix adds
# nothing to the session's name. With a reply, as read gives it, that reply is started at most once. It prints:
#   {session, name}          started; only an answer with a session means that
#   {reason}                 not started
# A reason is a clause that fits after "did not start <line>: ".

set -uo pipefail

# Resolve through the install symlink, so the list is read from this repo.
SELF="${BASH_SOURCE[0]}"
[ -L "$SELF" ] && SELF="$(readlink "$SELF")"
PLANNING_CONTEXT="$(dirname "$SELF")/../shared/planning-context.md"
# One empty folder per started reply, named after its id; old enough to delete after 30 days.
RECORDS_DIR="$HOME/.claude/next-stage"
RECORD_MAX_AGE_MINUTES=$((30 * 1440))

# The Next-step line section's table rows, as "<stage>|<template>": the template is the line's first code span,
# empty for a stage with none (like validate).
stage_table() {
  sed -n '/^### [0-9.]* *Next-step line$/,/^### /p' "$PLANNING_CONTEXT" 2>/dev/null |
    awk -F'|' '$2 ~ /^ *`[a-z-]+` *$/ { stage = $2; gsub(/[ `]/, "", stage)
      template = ""; if (match($3, /`[^`]*`/)) template = substr($3, RSTART + 1, RLENGTH - 2)
      print stage "|" template }'
}

# The last non-blank line of the text on stdin, trimmed, with backticks around it dropped. A code block's bare fence
# is no line of its own, so a command in a closing code block is found like a plain one.
last_line() {
  # shellcheck disable=SC2016  # the backticks are the characters to drop
  tr -d '\r' | awk 'NF && !/^[[:space:]]*```+[[:space:]]*$/ { line = $0 } END { print line }' |
    sed -E 's/^[[:space:]`]+|[[:space:]`]+$//g'
}

# last_reply <transcript> — the main session's last reply in it, as {id, text}; subagents' replies, tool calls and
# Claude Code's own notices, such as a usage limit, are skipped. Prints nothing when there is none.
last_reply() {
  [ -f "$1" ] || return 0
  jq -Rc 'fromjson? | select(.type == "assistant" and (.isSidechain | not) and .message.model != "<synthetic>")
    | {id: (.uuid // ""), text: (.message.content
        | [if type == "array" then .[] | select(.type == "text") | .text else tostring end] | join("\n"))}
    | select(.text | test("\\S"))' "$1" | tail -n 1
}

# folder_path <folder> <project> — the change folder's path, relative ones taken from the project folder
folder_path() {
  local path="${1#@}"
  [[ $path == /* ]] || path="$2/$path"
  echo "$path"
}

# inspect <project> — what read prints for the reply's text on stdin
inspect() {
  local project="$1" line table row stage command path reason=""
  line=$(last_line)
  table=$(stage_table)
  if [ -z "$table" ]; then
    jq -cn --arg f "$PLANNING_CONTEXT" '{reason: "the list of next-step lines could not be read from \($f)"}'
    return
  fi
  # A next-step line starts with the command of a listed stage's line.
  command="${line%% *}"
  row=$(awk -F'|' -v command="$command" '{ split($2, word, " ") } $2 != "" && word[1] == command { print; exit }' \
    <<<"$table")
  [ -n "$row" ] || { echo '{}'; return; }
  stage="${row%%|*}"
  if [ "${row#*|}" != "$command <change folder>" ] || [[ ! $line =~ ^"$command "([^[:space:]]+)$ ]]; then
    reason="it does not name exactly one change folder, so type it in a new session"
  else
    path=$(folder_path "${BASH_REMATCH[1]}" "$project")
    [ -d "$path" ] || reason="the change folder $path does not exist"
  fi
  jq -cn --arg l "$line" --arg s "$stage" --arg r "$reason" \
    '{line: $l, stage: $s} + if $r == "" then {} else {reason: $r} end'
}

# read_transcript <project> <transcript>
read_transcript() {
  local last
  last=$(last_reply "$2")
  [ -n "$last" ] || { echo '{}'; return; }
  jq -r '.text' <<<"$last" | inspect "$1" |
    jq -c --arg id "$(jq -r '.id' <<<"$last")" 'if .line and (.reason | not) then . + {reply: $id} else . end'
}

refuse() {
  jq -cn --arg r "$1" '{reason: $r}'
}

# session_name <line> <prefix> — "<prefix><stage> - <change folder without its number>", e.g. "implement - next command"
session_name() {
  local stage="${1%% *}" folder="${1#* }"
  folder="${folder#@}"
  folder="${folder%/}"
  folder="${folder##*/}"
  [[ $folder =~ ^[0-9]+-(.+)$ ]] && folder="${BASH_REMATCH[1]}"
  echo "$2${stage#/} - ${folder//-/ }"
}

# start <project> <line> <permission mode> <name prefix> [<reply>]
start() {
  local project="$1" mode="$3" prefix="$4" found line reason record="" name args output id
  found=$(inspect "$project" <<<"$2")
  reason=$(jq -r '.reason // empty' <<<"$found")
  [ -z "$reason" ] || { refuse "$reason"; return; }
  line=$(jq -r '.line // empty' <<<"$found")
  [ -n "$line" ] || { refuse "it is not a next-step line"; return; }

  # The reply is recorded before the start, so an interrupted start counts as started.
  if [ $# -ge 5 ]; then
    [[ $5 =~ ^[A-Za-z0-9-]+$ ]] || { refuse "the reply it came from has no usable id"; return; }
    record="$RECORDS_DIR/$5"
    mkdir -p "$RECORDS_DIR" 2>/dev/null &&
      find "$RECORDS_DIR" -mindepth 1 -maxdepth 1 -type d ! -mmin -"$RECORD_MAX_AGE_MINUTES" -exec rmdir {} +
    if ! mkdir "$record" 2>/dev/null; then
      if [ -d "$record" ]; then
        refuse "this finished reply was already started"
      else
        refuse "the start could not be recorded in $RECORDS_DIR"
      fi
      return
    fi
  fi

  name=$(session_name "$line" "$prefix")
  args=(--bg)
  [ -z "$mode" ] || args+=(--permission-mode "$mode")
  # The stages build on each other's uncommitted work, so the session stays in the same working copy.
  args+=(--name "$name" --settings '{"worktree":{"bgIsolation":"none"}}' "$line")
  output=$({ cd "$project" && claude "${args[@]}"; } 2>&1 </dev/null)
  id=$(LC_ALL=C sed -n 's/.*backgrounded · \([A-Za-z0-9-]\{8\}\) · .*/\1/p' <<<"$output" | head -n 1)
  if [ -z "$id" ]; then
    [ -z "$record" ] || rmdir "$record"
    # Claude Code's message, on one line and cut to a length that still reads as a notice.
    jq -cn --arg o "$output" '($o | gsub("\\s+"; " ") | sub("^ "; "") | sub(" $"; "") | .[0:300]) as $message
      | {reason: ("the background session could not be created, so it can be tried again; Claude Code "
          + if $message == "" then "gave no message" else "said: \($message)" end)}'
    return
  fi
  jq -cn --arg s "$id" --arg n "$name" '{session: $s, name: $n}'
}

case "${1:-}:$#" in
  read:2) inspect "$2" ;;
  read:3) read_transcript "$2" "$3" ;;
  start:5 | start:6) start "${@:2}" ;;
  *)
    sed -n 's/^# \(Usage: .*\)/\1/p' "$0" >&2
    exit 1
    ;;
esac
