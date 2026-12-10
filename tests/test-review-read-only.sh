#!/usr/bin/env bash
# Behavior tests for hooks/review-read-only.sh (the reviewer agents' Bash guard).
# Each case pipes a PreToolUse Bash call to the hook and checks whether it is let through (exit 0) or blocked (exit 2).

set -uo pipefail

HOOK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/hooks/review-read-only.sh"
FAILS=0

# run_hook <command> — sets STATUS and ERR
run_hook() {
  ERR="$(jq -cn --arg c "$1" '{tool_name: "Bash", tool_input: {command: $c}}' | bash "$HOOK" 2>&1 >/dev/null)"
  STATUS=$?
}

report() {
  if [ "$2" = 1 ]; then
    echo "ok   - $1"
  else
    echo "FAIL - $1"
    echo "       exit: $STATUS  stderr: $ERR"
    FAILS=$((FAILS + 1))
  fi
}

expect_allowed() {
  local is_ok=0
  run_hook "$1"
  [ "$STATUS" = 0 ] && is_ok=1
  report "allowed: ${1//$'\n'/\\n}" "$is_ok"
}

# expect_blocked <command> — blocked, with a reason naming what reviewers may run
expect_blocked() {
  local is_ok=0
  run_hook "$1"
  [ "$STATUS" = 2 ] && [[ "$ERR" == *"git -C <dir> diff"* ]] && is_ok=1
  report "blocked: ${1//$'\n'/\\n}" "$is_ok"
}

# --- behaviors ---

expect_allowed "git -C /repo diff -M HEAD -- a.sh"
expect_allowed "git -C /repo show HEAD:a.sh"
expect_allowed "git -C /repo diff --name-status -M HEAD"
expect_allowed "grep -rn 'a|b; c > d' src"
expect_allowed "find . -name '*.sh'"
expect_allowed "git -C /repo diff HEAD -- a.sh | grep -c foo"
expect_allowed "grep -rn x src | grep -v y"
expect_allowed "find . -name 'a-delete*'"
expect_allowed "grep -n '\`make install\`' README.md"
expect_allowed "grep -rn -- '-exec' hooks"
expect_allowed "grep -n '\$(x)' a.sh"

expect_blocked "git merge --no-commit --no-ff side"
expect_blocked "cd /tmp/scratch"
expect_blocked "git diff HEAD"
expect_blocked "git -C /repo checkout -- a.sh"
expect_blocked "git -C /repo -c core.pager=x diff"
expect_blocked "git -C /repo diff --output=out.txt HEAD"
expect_blocked "git -C /repo diff HEAD > out.txt"
expect_blocked "git -C /repo diff HEAD >/dev/nullx"
expect_blocked "find . -name '*.sh' 2>/dev/null"
expect_blocked "grep -c x a.sh >&2out"
expect_blocked "grep -c x < a.sh"
expect_blocked "grep -c x a.sh &"
expect_blocked "(grep -c x a.sh)"
expect_blocked 'grep -n "x && y" a.sh'
expect_blocked "grep -n \"it's\" a.md; rm x; grep -n \"that's\" b.md"
expect_blocked "grep -n 'x' a.md 'unclosed"
expect_blocked "grep x a | find ."
expect_blocked "grep x a || rm a"
expect_blocked "git -C /repo diff HEAD | head"
expect_blocked "git -C /repo diff HEAD && git merge side"
expect_blocked "git -C /repo diff HEAD; rm a.sh"
expect_blocked $'git -C /repo diff HEAD\ngit merge side'
expect_blocked "grep -c x \$(git merge side)"
expect_blocked "grep -c x \`git merge side\`"
expect_blocked "find . -delete"
expect_blocked "find . -name x -exec rm {} +"
expect_blocked "find . \"-delete\""
expect_blocked "find . -del''ete"
expect_blocked "find . -ex''ec rm {} +"
expect_blocked "find . -{delete,print}"
expect_blocked "find . -del\\ete"
expect_blocked "find . -fprint out"
expect_blocked "find . -fprintf out '%p'"
expect_blocked "find . -fls out"
expect_blocked "git -C . diff --out''put=x HEAD"
expect_blocked "git -C . diff --outp=x HEAD"
expect_blocked "mktemp -d"

STATUS=0
ERR="$(printf '{"tool_input": {"command": "git merge side"}}' | PATH=/nonexistent /bin/bash "$HOOK" 2>&1 >/dev/null)" ||
  STATUS=$?
is_ok=0
[ "$STATUS" = 2 ] && is_ok=1
report "a call it cannot read (no jq) is blocked" "$is_ok"

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
