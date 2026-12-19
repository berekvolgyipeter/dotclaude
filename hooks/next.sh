#!/bin/bash
# UserPromptExpansion hook on /next: gives the next-step line the session's last reply ended with a new session. In the
# VS Code chat panel that is a new tab with the line typed in, for the developer to send; anywhere else, or when the tab
# cannot be opened, a background session with this session's approval setting. Blocks the command with the reason when
# there is neither; otherwise the added context says what was opened or started.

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

# note <text> — lets the typed command go on, with the text added to Claude's context
note() {
  jq -cn --arg t "$1" '{hookSpecificOutput: {hookEventName: "UserPromptExpansion", additionalContext: $t}}'
  exit 0
}

# open_tab <line> — opens a panel tab with the line typed in, through the VS Code extension's link; fails when nothing
# could open the link, or when the line has a character, such as @ or &, that makes the extension type it in as plain
# text instead of a command. The pattern follows the extension's own check on links that carry a command, a little
# narrower.
open_tab() {
  local link opener
  jq -en --arg l "$1" \
    '$l | test("^(?:[\\p{L}\\p{M}\\p{N} .,:/_]|(?<=[\\p{L}\\p{M}\\p{N}])[-?])*$")' >/dev/null || return 1
  link="vscode://anthropic.claude-code/open?prompt=$(jq -rn --arg l "$1" '$l | @uri')"
  for opener in open xdg-open; do
    "$opener" "$link" >/dev/null 2>&1 && return 0
  done
  return 1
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

NO_TAB=""
if [ "${CLAUDE_CODE_ENTRYPOINT:-}" = claude-vscode ]; then
  open_tab "$LINE" &&
    note "Opened a new tab with $LINE typed in. The tab uses VS Code's own approval setting, not this session's: check \
it, then press Enter there to start the stage. If no tab appeared, type the line in a new session yourself."
  NO_TAB=" No tab was opened, because the link failed or cannot carry this line as a command."
fi

STARTED=$(bash "$NEXT_STAGE" start "$PROJECT" "$LINE" "$(field permission_mode "$INPUT")" "" "$(field reply "$FOUND")")
SESSION=$(field session "$STARTED")
if [ -z "$SESSION" ]; then
  REASON=$(field reason "$STARTED")
  block "Did not start $LINE: ${REASON:-$FAILED}"
fi
note "Started $LINE as a new background session, \"$(field name "$STARTED")\". Open it with \
\`claude attach $SESSION\`.$NO_TAB"
