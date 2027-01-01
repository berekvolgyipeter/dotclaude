#!/usr/bin/env bash
# Checks this repo's own rules that a script can verify: every command opts out of model invocation, every linked entry
# is named in README.md, every linked entry is installed in ~/.claude/, every review agent runs the read-only guard,
# every stage skill runs the away check for its own stage, the settings deny Claude's file tools the away marker folder
# and run the /away switch, the away line, the away answer and the away guard, no file reads inside a skill it does not
# belong to, each design smell is defined in one file,
# the commit message rules are defined in one file, and so are the per-repo change-folder file names, the rule for
# deciding alone on sorted findings, the project-instruction folders, the default-branch lookup, the rule for when a
# project's instructions win, what to run for a missing lint or test target, the reply length limit, the one-question
# rule, what the developer decides, which modules get tests, the shape of a finding, the responsibility lines, how many
# rounds a change deserves, the most rounds it may get, how to choose a scenario and what must never be run.

set -uo pipefail

# shellcheck source=setup/lib/targets.sh
source "$(dirname "${BASH_SOURCE[0]}")/../setup/lib/targets.sh"
FAILS=0

# check <name> <problems> — passes when the problems list is empty
check() {
  if [ -z "$2" ]; then
    echo "ok   - $1"
  else
    echo "FAIL - $1"
    printf '       %s\n' "$2"
    FAILS=$((FAILS + 1))
  fi
}

missing_flag=""
for f in "$REPO_DIR"/commands/*.md; do
  grep -q '^disable-model-invocation: true$' "$f" || missing_flag+="${f#"$REPO_DIR"/} "
done
check "every command has disable-model-invocation: true" "$missing_flag"

not_in_readme=""
not_installed=""
for dir in "${DIRS[@]}"; do
  for source in "$REPO_DIR/$dir"/*; do
    is_git_ignored "$source" && continue
    entry="$dir/$(basename "$source")"
    grep -qE "\\(${entry}[/)]" "$REPO_DIR/README.md" || not_in_readme+="$entry "
    # Ends in the entry rather than equals the source, so a worktree passes against the main checkout's install.
    [[ "$(readlink "$CLAUDE_DIR/$entry")" == */"$entry" ]] || not_installed+="$entry "
  done
done
check "every linked entry is named in README.md" "$not_in_readme"
check "every linked entry is installed in ~/.claude/ (run make install)" "$not_installed"

unguarded=""
[ -f "$REPO_DIR/hooks/review-read-only.sh" ] || unguarded="hooks/review-read-only.sh is missing "
for f in "$REPO_DIR"/agents/review/review-*.md; do
  # shellcheck disable=SC2016  # the agent file names $HOME literally
  grep -q 'command: "bash $HOME/.claude/hooks/review-read-only.sh"' "$f" || unguarded+="${f#"$REPO_DIR"/} "
done
check "every review agent runs the read-only guard" "$unguarded"

# Each stage of the change workflow ends its replies through the away check for its own stage.
unwired=""
for stage in design-change write-plan implement validate; do
  f="$REPO_DIR/skills/$stage/SKILL.md"
  # shellcheck disable=SC2016  # the skill file names $HOME literally
  grep -q "command: \"bash \$HOME/.claude/hooks/away.sh check $stage\"" "$f" || unwired+="$stage "
done
check "every stage skill wires the away check for its own stage" "$unwired"

away_denied=""
jq -e '.permissions.deny | index("Edit(~/.claude/away/**)")' "$REPO_DIR/settings.json" >/dev/null ||
  away_denied="settings.json does not deny Edit(~/.claude/away/**)"
check "Claude's file tools are denied the away marker folder" "$away_denied"

away_hooks=""
jq -e '.hooks.UserPromptExpansion[] | select(.matcher == "away") | .hooks[]
  | select((.command // "") | endswith("away.sh switch"))' "$REPO_DIR/settings.json" >/dev/null ||
  away_hooks+="no away.sh switch on UserPromptExpansion matching away; "
jq -e '.hooks.UserPromptSubmit[].hooks[] | select((.command // "") | endswith("away.sh signal"))' \
  "$REPO_DIR/settings.json" >/dev/null || away_hooks+="no away.sh signal on UserPromptSubmit; "
jq -e '.hooks.Stop[].hooks[] | select((.command // "") | endswith("away.sh answer"))' \
  "$REPO_DIR/settings.json" >/dev/null || away_hooks+="no away.sh answer on Stop; "
jq -e '.hooks.PermissionRequest[].hooks[] | select((.command // "") | endswith("away.sh guard"))' \
  "$REPO_DIR/settings.json" >/dev/null || away_hooks+="no away.sh guard on PermissionRequest"
check "settings run the /away switch, the away line, the away answer and the away guard" "$away_hooks"

# A skill's folder is its own: only the skill and its helper agents may name a path inside it. What several modules read
# lives in shared/.
skill_names="$(for d in "$REPO_DIR"/skills/*/; do basename "$d"; done | paste -sd '|' -)"
foreign_reads=""
hits="$(git -C "$REPO_DIR" grep --untracked -InoE "(skills|\.\.)/($skill_names)/[^][:space:]\`\"'()<>]*" -- \
  skills commands agents shared rules output-styles)"
[ $? -le 1 ] || foreign_reads="git grep failed; "
[ -n "$hits" ] || foreign_reads+="the search found no path into a skill, not even a skill's own; "
while IFS=: read -r file line path; do
  [ -n "$file" ] || continue
  case "$file" in
    skills/*) owner="${file#skills/}" owner="${owner%%/*}" ;;
    agents/review/*) owner="review-changes" ;;
    agents/retro/*) owner="retro" ;;
    *) owner="" ;;
  esac
  target="${path#skills/}" target="${target#../}"
  [ "${target%%/*}" = "$owner" ] || foreign_reads+="$file:$line $path; "
done <<<"$hits"
check "no file reads inside a skill it does not belong to" "$foreign_reads"

# The guide defines a smell as a "- **Name** —" item; no other file may, bulleted or numbered. Naming one in prose is
# fine.
guide="shared/codebase-design.md"
smells="$(sed -n '/^### Design smells$/,/^### /s/^- \*\*\([^*]*\)\*\* —.*/\1/p' "$REPO_DIR/$guide")"
redefined=""
[ -n "$smells" ] || redefined="no smells found under \"### Design smells\" in $guide"
while IFS= read -r smell; do
  [ -n "$smell" ] || continue
  files="$(git -C "$REPO_DIR" grep --untracked -lE "^[[:space:]]*([-*]|[0-9]+\.) \*\*$smell\*\* —" -- \
    . ":!$guide" ':!.claude/plans' ':!retros')"
  [ $? -le 1 ] || files="git grep failed"
  [ -z "$files" ] || redefined+="$smell: ${files//$'\n'/ }; "
done <<<"$smells"
check "each design smell is defined only in $guide" "$redefined"

# A file that names the message format or the subject limit holds message rules. The brackets keep this file from
# matching itself.
message_home="rules/general.md"
message_rules=""
for phrase in 'conventional[ -]commit' '72[ -]char'; do
  grep -qi "$phrase" "$REPO_DIR/$message_home" || message_rules+="$message_home no longer says \"$phrase\"; "
  files="$(git -C "$REPO_DIR" grep --untracked -liE "$phrase" -- . ":!$message_home" ':!.claude/plans' ':!retros')"
  [ $? -le 1 ] || files="git grep failed"
  [ -z "$files" ] || message_rules+="$phrase: ${files//$'\n'/ }; "
done
check "commit message rules are defined only in $message_home" "$message_rules"

# A per-repo change-folder file name, a document name with the repo name appended, is spelled out in one section.
layout_home="shared/planning-context.md"
per_repo_names="$(git -C "$REPO_DIR" grep --untracked -lE '[a-z]+-<repo>\.md' -- . ":!$layout_home" \
  ':!.claude/plans' ':!retros')"
[ $? -le 1 ] || per_repo_names="git grep failed"
grep -qE '[a-z]+-<repo>\.md' "$REPO_DIR/$layout_home" || per_repo_names+=" $layout_home no longer spells them out"
check "per-repo change-folder file names are spelled out only in $layout_home" "${per_repo_names//$'\n'/ }"

# single_home <name> <home> <phrase> [excluded path] [home phrase] — only the home names the phrase, and it still does.
# A home phrase replaces the phrase in the home, where the phrase also matches text other than the rule. The brackets in
# each phrase keep this file from matching itself.
single_home() {
  local problems="" files
  grep -qiE "${5:-$3}" "$REPO_DIR/$2" || problems+="$2 no longer holds it; "
  files="$(git -C "$REPO_DIR" grep --untracked -liE "$3" -- . ":!$2" ':!.claude/plans' ':!retros' ${4:+":!$4"})"
  [ $? -le 1 ] || files="git grep failed"
  problems+="${files//$'\n'/ }"
  check "$1 is defined only in $2" "$problems"
}
# A file that names the skip condition holds the rule for deciding alone on sorted findings.
single_home "the rule for deciding alone on findings" shared/finding-sorts.md 'harm it remove[s]'
single_home "where project instructions live" shared/project-instructions.md '\.agent[s]/' \
  skills/plugin-browser/references/catalog.json
single_home "the default-branch lookup" shared/change-set.md 'refs/remotes/origin/HEA[D]'
single_home "when a project's instructions win" shared/project-instructions.md '(^|[^[:alpha:]])file win[s]'
single_home "what to run for a missing lint or test target" scripts/check-commands.sh \
  'build a [^ ]+ command by han[d]'
single_home "the reply length limit" output-styles/lean.md '60[ -]word[s]' '' '^Keep a reply to at most 60 word[s]'
# Text that bundles questions breaks the one-question rule, so it counts as a copy too. The retro reader is excluded
# because it looks for bundled questions in past sessions.
single_home "the one-question rule" output-styles/lean.md \
  '(one|two|three|several) question[s]?|asked togethe[r]|(one|single)( opening)? messag[e]' \
  agents/retro/retro-human.md '^- Ask at most one questio[n] per message'
# A file that uses one of these phrases holds its own list of when to ask the developer.
single_home "what the developer decides" rules/general.md 'an agreed interfac[e]|hard[ -]to[ -]und[o]' '' \
  '^- anything hard to und[o]'
single_home "which modules get tests" shared/test-picks.md 'reliably catch a brea[k]'
single_home "the shape of a finding" shared/finding-shape.md 'CRITICAL[|]HIGH|crashes, security hole[s]'
single_home "the responsibility-lines step" shared/codebase-design.md 'responsibility before the chang[e]'
single_home "how many rounds a change deserves" skills/validate/SKILL.md \
  'hard to predic[t]|to predict without runnin[g]'
single_home "the most rounds a change may get" skills/validate/SKILL.md 'five is the mos[t]'
single_home "how to choose a scenario" shared/proof-list.md 'paths a user take[s]'
single_home "what must never be run" shared/proof-list.md 'effect cannot be undon[e]'

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
