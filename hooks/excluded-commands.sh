#!/bin/bash
# Keeps each sandbox.excludedCommands entry alone in its Bash call, the only way it runs outside the sandbox.
#   notice (SessionStart): prints the rule and this session's excluded commands.
#   guard (PreToolUse on Bash): denies a call that mixes an excluded command with anything else; prints nothing to
#   allow. Both modes exit 0.

set -uo pipefail

RULE="Run each excluded command as the ONLY command in its Bash call: no |, &&, ||, ;, cd, git -C, \$(), backticks \
(even escaped ones) or redirects, otherwise it is sandboxed and fails. To run one in another folder, cd there in its \
own Bash call first, and check that it took. Put text that contains backticks in a file and pass the file \
(e.g. glab api -F description=@file)."

NL=$'\n'
# Where a command starts: the call's start, or after a newline, |, &, ;, (, ), {, }, $( or a backtick.
START="(^|[${NL}|;&(){}\`])"
# What may stand before the command itself: shell keywords, NAME=value assignments, and env or xargs with options,
# the options that take a value given with it (`xargs -n 1`, `env -u HOME`).
PREFIX="[[:space:]]*((if|then|else|elif|do|while|until|!|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|(env|xargs)\
([[:space:]]+(-[nILPsEdJRuCS][[:space:]]+[^[:space:]]+|-[^[:space:]]+))*)[[:space:]]+)*"
END="([[:space:]]|[;&|)}<>\`]|$)"
# Anything that makes a call more than one plain command.
COMPOUND="[${NL}|;&<>()\`]"

# The user's settings, then the project's shared and local files; a worktree's local file also at the main checkout.
settings_files() {
  printf '%s\n' "$HOME/.claude/settings.json"
  [ -n "${CLAUDE_PROJECT_DIR:-}" ] || return 0
  printf '%s\n' "$CLAUDE_PROJECT_DIR/.claude/settings.json" "$CLAUDE_PROJECT_DIR/.claude/settings.local.json"
  local git_dir
  git_dir=$(git -C "$CLAUDE_PROJECT_DIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) &&
    printf '%s\n' "$(dirname "$git_dir")/.claude/settings.local.json"
}

# One excluded command per line, each once; a missing or broken settings file adds nothing.
excluded_commands() {
  settings_files | while IFS= read -r file; do
    [ -f "$file" ] && jq -r '.sandbox.excludedCommands // [] | .[]? | strings' "$file" 2>/dev/null
  done | awk 'NF && !seen[$0]++'
}

notice() {
  local commands
  commands=$(excluded_commands | awk 'NR > 1 { printf ", " } { printf "%s", $0 }')
  printf 'IMPORTANT: %s\nExcluded commands: %s\n' "$RULE" "${commands:-none}"
}

deny() {
  jq -n --arg reason "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny",
    permissionDecisionReason: $reason}}'
}

# The command with heredoc bodies, quoted text and 2>&1-style fd duplications removed, and its ends trimmed.
strip_command() {
  perl -0pe "s/<<-?\s*['\"]?(\w+)['\"]?(.*?)\n.*?\n\s*\1(?=\n|\$)/<<\2/gs;
    s/'[^']*'//g; s/\"[^\"]*\"//g; s/[0-9]*>&[0-9-]+//g; s/^\s+|\s+\$//g" <<<"$1"
}

# The regular expression an entry's words match; a `*` inside one (e.g. `git -C * fetch`) matches one argument.
entry_pattern() {
  sed -E 's/[][\.^$+?(){}|]/\\&/g; s/\*/[^[:space:]]*/g; s/ +/[[:space:]]+/g' <<<"$1"
}

guard() {
  local command entries entry pattern
  command=$(strip_command "$(jq -r '.tool_input.command // empty')")
  entries=$(excluded_commands | sed 's/ \*$//')
  [ -n "$entries" ] || return 0
  while IFS= read -r entry; do
    pattern=$(entry_pattern "$entry")
    [[ $command =~ ${START}${PREFIX}${pattern}${END} ]] || continue
    if [[ $command =~ $COMPOUND ]]; then
      deny "\`$entry\` is an excluded command. $RULE"
    elif ! [[ $command =~ ^${pattern}${END} ]]; then
      deny "\`$entry\` is an excluded command: start the call with it, dropping what stands before it. $RULE"
    fi
    return 0
  done <<<"$entries"
  while IFS= read -r entry; do
    [[ $entry == "git "* && $entry != "git -C"* ]] || continue
    pattern=$(entry_pattern "${entry#git }")
    if [[ $command =~ ${START}${PREFIX}git[[:space:]]+-C[[:space:]]+[^[:space:]]*[[:space:]]+${pattern}${END} ]]; then
      deny "\`$entry\` runs outside the sandbox only without git -C: cd to the folder in its own Bash call first. $RULE"
      return 0
    fi
  done <<<"$entries"
}

case "${1:-}" in
  notice) notice ;;
  guard) guard ;;
  *)
    echo "usage: excluded-commands.sh notice|guard" >&2
    exit 1
    ;;
esac
exit 0
