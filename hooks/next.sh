#!/bin/bash
# UserPromptExpansion hook on /next: starts the next-step line the session's last reply ended with as a new background
# session, with this session's approval setting. Blocks the command with the reason when nothing was started; otherwise
# the added context names the new session.

set -uo pipefail

# Resolve through the install symlink, so the starter works before `make install` links it.
SELF="${BASH_SOURCE[0]}"
[ -L "$SELF" ] && SELF="$(readlink "$SELF")"
NEXT_STAGE="$(dirname "$SELF")/../scripts/next-stage.sh"

command -v jq >/dev/null || exit 0
INPUT=$(cat)

# field <key> <json> — that key's value, empty when it is missing
field() {
  jq -r --arg k "$1" '.[$k] // empty' <<<"$2"
}

# block <reason> — stops the typed command and shows the developer why
block() {
  jq -cn --arg r "$1" '{decision: "block", reason: $r}'
  exit 0
}

[[ $(field command_args "$INPUT") =~ ^[[:space:]]*$ ]] || block "Usage: /next"

PROJECT="${CLAUDE_PROJECT_DIR:-$(field cwd "$INPUT")}"
FAILED="the next-stage starter failed"
FOUND=$(bash "$NEXT_STAGE" read "$PROJECT" "$(field transcript_path "$INPUT")") && [ -n "$FOUND" ] ||
  block "Did not start a next stage: $FAILED."
LINE=$(field line "$FOUND")
REASON=$(field reason "$FOUND")
if [ -z "$LINE" ]; then
  [ -z "$REASON" ] || block "Did not start a next stage: $REASON."
  block "Did not start a next stage: the last reply does not end with a next-step line. Ask Claude for the next step \
again, then type /next."
fi
[ -z "$REASON" ] || block "Did not start $LINE: $REASON."

STARTED=$(bash "$NEXT_STAGE" start "$PROJECT" "$LINE" "$(field permission_mode "$INPUT")" "" "$(field reply "$FOUND")")
SESSION=$(field session "$STARTED")
if [ -z "$SESSION" ]; then
  REASON=$(field reason "$STARTED")
  block "Did not start $LINE: ${REASON:-$FAILED}"
fi
jq -cn --arg t "Started $LINE as a new background session, \"$(field name "$STARTED")\". Open it with \
\`claude attach $SESSION\`." '{hookSpecificOutput: {hookEventName: "UserPromptExpansion", additionalContext: $t}}'
