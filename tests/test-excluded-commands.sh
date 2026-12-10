#!/usr/bin/env bash
# Behavior tests for hooks/excluded-commands.sh (the sandbox-excluded commands notice and guard).
# Each case gives the hook a throwaway HOME with user settings and a project folder with shared and local settings,
# then checks what the notice prints or whether the guard denies a Bash command.

set -uo pipefail

HOOK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/hooks/excluded-commands.sh"
FAILS=0

# new_case — user settings exclude git push and docker, the project's shared file gh, its local file make install
new_case() {
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/excluded-commands.XXXXXX")" || exit 1
  PROJECT="$WORK/project"
  mkdir -p "$WORK/home/.claude" "$PROJECT/.claude"
  settings '"git push *", "docker *"' >"$WORK/home/.claude/settings.json"
  settings '"gh *", "git push *"' >"$PROJECT/.claude/settings.json"
  settings '"make install"' >"$PROJECT/.claude/settings.local.json"
}

# settings <json list items> — a settings file excluding those commands
settings() {
  printf '{"sandbox": {"excludedCommands": [%s]}}\n' "$1"
}

# run_hook <mode> [command] — sets OUT and STATUS; a command is sent as a Bash call
run_hook() {
  local input='{}'
  [ $# -ge 2 ] && input="$(jq -cn --arg c "$2" '{tool_name: "Bash", tool_input: {command: $c}}')"
  OUT="$(HOME="$WORK/home" CLAUDE_PROJECT_DIR="$PROJECT" bash "$HOOK" "$1" <<<"$input")"
  STATUS=$?
}

report() {
  if [ "$2" = 1 ]; then
    echo "ok   - $1"
  else
    echo "FAIL - $1"
    echo "       exit: $STATUS  stdout: $OUT"
    FAILS=$((FAILS + 1))
  fi
}

deny_reason() {
  jq -r 'select(.hookSpecificOutput.permissionDecision == "deny") | .hookSpecificOutput.permissionDecisionReason' \
    <<<"$OUT" 2>/dev/null
}

# expect_denied <command> [reason text] — the guard denies it, its reason holding the text
expect_denied() {
  local is_ok=0
  run_hook guard "$1"
  [ "$STATUS" = 0 ] && [ -n "$(deny_reason)" ] && [[ "$(deny_reason)" == *"${2:-ONLY command}"* ]] && is_ok=1
  report "denied: ${1//$'\n'/\\n}" "$is_ok"
}

expect_allowed() {
  local is_ok=0
  run_hook guard "$1"
  [ "$STATUS" = 0 ] && [ -z "$OUT" ] && is_ok=1
  report "allowed: ${1//$'\n'/\\n}" "$is_ok"
}

# --- behaviors ---

new_case
run_hook notice
is_ok=0
[ "$STATUS" = 0 ] && [[ "$OUT" == *"Excluded commands: git push *, docker *, gh *, make install"* ]] &&
  [[ "$OUT" == *"ONLY command in its Bash call"* ]] && [[ "$OUT" == *"cd there in its own Bash call first"* ]] &&
  is_ok=1
report "the notice states the rule and lists the user, shared and local entries, each once" "$is_ok"

run_hook guard "ls && git push origin x"
notice_rule="$(HOME="$WORK/home" CLAUDE_PROJECT_DIR="$PROJECT" bash "$HOOK" notice | sed -n '1s/^IMPORTANT: //p')"
is_ok=0
[ -n "$notice_rule" ] && [[ "$(deny_reason)" == *"$notice_rule"* ]] && is_ok=1
report "a deny reason states the notice's rule" "$is_ok"

expect_denied "(git push)"
expect_denied "if true; then git push; fi"
expect_denied "ls && FOO=1 git push origin x"
expect_denied "ls | xargs docker ps"
expect_denied "env gh pr list | cat"
expect_denied "ls | xargs -n 1 docker ps"
expect_denied "env -u HOME gh pr list | cat"
expect_denied "echo \$(gh api user)"
expect_denied $'ls\ngit push origin x'
expect_denied "git -C /tmp push origin x && ls" "in its own Bash call first"
expect_denied "git -C /tmp push origin x" "in its own Bash call first"
expect_denied "make install && ls"
expect_denied "git push origin x > out.log"
expect_denied "echo \`gh api user\`"
expect_denied "echo \`git push\`"
expect_denied "make install>/dev/null"
expect_denied "make install</dev/null"
# shellcheck disable=SC2016  # the $dir is the Bash call's own, unexpanded
expect_denied 'git -C "$dir" push origin x' "in its own Bash call first"
expect_denied "GH_TOKEN=t gh api user" "start the call with it"

expect_allowed "git push origin main"
expect_allowed "git ls-files | xargs -0 grep -l docker"
expect_allowed "ls | xargs -r grep gh"
expect_allowed "gh api repos/{owner}/{repo}"
expect_allowed 'grep -n "git push" notes.md | head'
expect_allowed $'cat <<\'EOF\' > notes.md\ngit push origin main\nEOF'
expect_allowed "ls -la && git status | head"
expect_allowed "make install"
expect_allowed "git push origin x 2>&1"

settings '"git -C * push *"' >"$WORK/home/.claude/settings.json"
expect_allowed "git -C /tmp push origin x"
rm -rf "${WORK:?}"

new_case
settings '"npm publish *"' >"$PROJECT/.claude/settings.local.json"
expect_denied "npm publish && ls"
rm -rf "${WORK:?}"

new_case
printf 'not json' >"$PROJECT/.claude/settings.json"
rm "$PROJECT/.claude/settings.local.json"
run_hook notice
is_ok=0
[ "$STATUS" = 0 ] && [[ "$OUT" == *"Excluded commands: git push *, docker *" ]] && is_ok=1
report "a missing or broken settings file adds nothing" "$is_ok"
rm -rf "${WORK:?}"

new_case
git -C "$PROJECT" init -q
git -C "$PROJECT" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$PROJECT" worktree add -q "$WORK/wt"
settings '"npm publish *"' >"$PROJECT/.claude/settings.local.json"
PROJECT="$WORK/wt"
run_hook notice
is_ok=0
[ "$STATUS" = 0 ] && [[ "$OUT" == *"npm publish *"* ]] && is_ok=1
report "in a worktree, the main checkout's local entries are listed" "$is_ok"
expect_denied "npm publish && ls"
rm -rf "${WORK:?}"

new_case
settings '' >"$WORK/home/.claude/settings.json"
settings '' >"$PROJECT/.claude/settings.json"
settings '' >"$PROJECT/.claude/settings.local.json"
run_hook notice
is_ok=0
[ "$STATUS" = 0 ] && [[ "$OUT" == *"ONLY command in its Bash call"* ]] && [[ "$OUT" == *"Excluded commands: none" ]] &&
  is_ok=1
report "with no excluded commands, the notice still states the rule" "$is_ok"
expect_allowed "ls && git push origin x"
rm -rf "${WORK:?}"

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
