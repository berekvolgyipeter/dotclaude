#!/usr/bin/env bash
# Behavior tests for hooks/next.sh (/next: starting the last reply's next-step line without away mode, in a panel tab
# or a background session). Which lines can be started and how is tested in test-next-stage.sh.

set -uo pipefail

# shellcheck source=tests/lib/stage-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/stage-fixtures.sh"
HOOK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/hooks/next.sh"

# next <last reply> [args] — the session's record ends with that reply, then the developer types /next
next() {
  transcript "$1"
  run "$HOOK" "$(typed next "${2:-}")"
}

# expect_refused <name> <reason part> — /next is refused with a reason naming why, and starts nothing
expect_refused() {
  local is_ok=0
  [ "$STATUS" = 0 ] && [[ "$(block_reason)" == *"$2"* ]] && [ "$(bg_calls)" = 0 ] && is_ok=1
  check "$1" "$is_ok"
}

new_case
next "$DONE_REPLY"
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$(block_reason)" ] && [ "$(bg_calls)" = 1 ] &&
  [[ "$(bg_line)" == "$PROJECT"$'\t'*"--permission-mode auto"*" /write-plan .claude/plans/01-demo-change" ]] &&
  [[ "$(bg_line)" == *"--name write-plan - demo change --settings"* ]] && is_ok=1
check "/next starts the last reply's next-step line, in a session named after the stage and the change" "$is_ok"
note="$(context_text)"
is_ok=0
[[ "$note" == *'"write-plan - demo change"'* ]] && [[ "$note" == *"claude attach $NEW_SESSION"* ]] &&
  [[ "$(tail -n 1 <<<"$note")" != *"/write-plan .claude/plans/01-demo-change" ]] && is_ok=1
check "the note names the new session and how to open it, and does not end with the started line" "$is_ok"
is_ok=0
[ ! -e "$WORK/home/.claude/away" ] && is_ok=1
check "away mode is off in the new session" "$is_ok"

next "$DONE_REPLY"
is_ok=0
[[ "$(block_reason)" == *"/write-plan .claude/plans/01-demo-change"*"already started"* ]] && [ "$(bg_calls)" = 1 ] &&
  is_ok=1
check "/next again after the same reply starts nothing more" "$is_ok"
rm -rf "${WORK:?}"

new_case
MODE=default
next "$DONE_REPLY"
is_ok=0
[[ "$(bg_line)" == *"--permission-mode default "* ]] && is_ok=1
check "a manual session's approval setting is passed on as reported" "$is_ok"
rm -rf "${WORK:?}"

new_case
MODE=none
next "$DONE_REPLY"
is_ok=0
[ "$(bg_calls)" = 1 ] && [[ "$(bg_line)" != *"--permission-mode"* ]] && is_ok=1
check "a session that reports no approval setting leaves the new one the developer's default" "$is_ok"
rm -rf "${WORK:?}"

new_case
next "$DONE_REPLY" "now"
expect_refused "anything typed after /next is refused with the usage" "Usage: /next"
next "The answer to your side question."
expect_refused "no next-step line: the developer is told to ask Claude for the next step again" \
  "Ask Claude for the next step again, then type /next"
next $'Done.\n\n/write-plan .claude/plans/02-missing'
expect_refused "a line that cannot be started is refused with the reason" \
  "/write-plan .claude/plans/02-missing: the change folder"
rm -rf "${WORK:?}"

new_case
FAKE_BG=refused
next "$DONE_REPLY"
is_ok=0
[[ "$(block_reason)" == *"Workspace not trusted."* ]] && is_ok=1
unset FAKE_BG
next "$DONE_REPLY"
[ -z "$(block_reason)" ] && [ "$(bg_calls)" = 2 ] || is_ok=0
check "a failed start is refused with Claude Code's message, and /next can be typed again" "$is_ok"
rm -rf "${WORK:?}"

new_case
transcript "$DONE_REPLY"
OUT="$(env -u CLAUDE_PROJECT_DIR HOME="$WORK/home" PATH="$WORK/bin:$PATH" CLAUDE_LOG="$CLAUDE_LOG" \
  bash "$HOOK" <<<"$(typed next "" | jq -c --arg d "$PROJECT" '. + {cwd: $d}')")"
is_ok=0
[ "$(bg_calls)" = 1 ] && [[ "$(bg_line)" == "$PROJECT"$'\t'* ]] && is_ok=1
check "without a project folder from Claude Code, the session's own folder is used" "$is_ok"
rm -rf "${WORK:?}"

new_case
mkdir -p "$WORK/repo/hooks" && cp "$HOOK" "$WORK/repo/hooks/"
transcript "$DONE_REPLY"
run "$WORK/repo/hooks/next.sh" "$(typed next "")" 2>/dev/null
expect_refused "a missing starter is reported instead of failing silently" "the next-stage starter failed"
rm -rf "${WORK:?}"

# The last opened link's prompt, decoded; empty when the link is not the one that opens a panel tab.
tab_prompt() {
  tail -n 1 "$OPEN_LOG" | python3 -c 'import sys, urllib.parse as u
link = u.urlsplit(sys.stdin.read().rstrip("\n"))
if (link.scheme, link.netloc, link.path, link.fragment) == ("vscode", "anthropic.claude-code", "/open", ""):
    query = u.parse_qs(link.query, strict_parsing=True)
    print(*query["prompt"] if list(query) == ["prompt"] else "")'
}

new_case
CLAUDE_CODE_ENTRYPOINT=claude-vscode
mkdir -p "$PROJECT/.claude/plans/02-é,b:c_d"
line="/write-plan .claude/plans/02-é,b:c_d"
next $'Done.\n\n'"$line"
is_ok=0
[ "$STATUS" = 0 ] && [ -z "$(block_reason)" ] && [ "$(opened_links)" = 1 ] && [ "$(tab_prompt)" = "$line" ] &&
  [ "$(bg_calls)" = 0 ] && is_ok=1
check "from the panel, /next opens one tab with exactly the line typed in, and starts no background session" "$is_ok"
note="$(context_text)"
is_ok=0
[[ "$note" == *"press Enter"* ]] && [[ "$note" == *"VS Code's own approval setting"* ]] &&
  [[ "$(tail -n 1 <<<"$note")" != *"$line" ]] && is_ok=1
check "the tab's note says to press Enter and whose approval setting applies" "$is_ok"
next $'Done.\n\n'"$line"
is_ok=0
[ -z "$(block_reason)" ] && [ "$(opened_links)" = 2 ] && [ "$(tab_prompt)" = "$line" ] && [ "$(bg_calls)" = 0 ] &&
  is_ok=1
check "/next again from the panel opens a tab again" "$is_ok"
rm -rf "${WORK:?}"

new_case
CLAUDE_CODE_ENTRYPOINT=claude-vscode
next $'Done.\n\n/write-plan .claude/plans/02-missing'
expect_refused "from the panel, a line that cannot be started is refused with the reason" \
  "/write-plan .claude/plans/02-missing: the change folder"
is_ok=0
[ "$(opened_links)" = 0 ] && is_ok=1
check "a line that cannot be started opens no tab" "$is_ok"
rm -rf "${WORK:?}"

for folder in "@.claude/plans/01-demo-change" ".claude/plans/02-r&d"; do
  new_case
  CLAUDE_CODE_ENTRYPOINT=claude-vscode
  mkdir -p "$PROJECT/${folder#@}"
  next $'Done.\n\n/write-plan '"$folder"
  is_ok=0
  [ "$(opened_links)" = 0 ] && [ "$(bg_calls)" = 1 ] && [[ "$(bg_line)" == *" /write-plan $folder" ]] && is_ok=1
  check "from the panel, a line the tab would not run as a command starts a background session: $folder" "$is_ok"
  is_ok=0
  [[ "$(context_text)" == *"No tab was opened"* ]] && is_ok=1
  check "the note says that no tab was opened: $folder" "$is_ok"
  rm -rf "${WORK:?}"
done

new_case
CLAUDE_CODE_ENTRYPOINT=claude-vscode
FAKE_OPEN=fail
next "$DONE_REPLY"
is_ok=0
[ "$(bg_calls)" = 1 ] && [[ "$(bg_line)" == *"--permission-mode auto"*" /write-plan .claude/plans/01-demo-change" ]] &&
  [[ "$(context_text)" == *"claude attach $NEW_SESSION"* ]] && is_ok=1
check "when the tab cannot be opened, /next starts a background session" "$is_ok"
rm -rf "${WORK:?}"

new_case
next "$DONE_REPLY"
is_ok=0
[ "$(bg_calls)" = 1 ] && [ "$(opened_links)" = 0 ] && is_ok=1
check "from a terminal, /next starts a background session and opens no tab" "$is_ok"
rm -rf "${WORK:?}"

new_case
unset CLAUDE_CODE_ENTRYPOINT
next "$DONE_REPLY"
is_ok=0
[ "$(bg_calls)" = 1 ] && [ "$(opened_links)" = 0 ] && is_ok=1
check "when Claude Code does not say where it runs, /next starts a background session and opens no tab" "$is_ok"
rm -rf "${WORK:?}"

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
