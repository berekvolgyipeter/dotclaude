#!/usr/bin/env bash
# Checks this repo's own rules that a script can verify: every command opts out of model invocation, every linked
# entry is named in README.md, every linked entry is installed in ~/.claude/, every review agent runs the read-only
# guard, each design smell is defined in one file, the commit message rules are defined in one file, and so are the
# per-repo change-folder file names, the rule for deciding alone on sorted findings, the project-instruction folders,
# the default-branch lookup, the rule for when a project's instructions win and what to run for a missing lint or test
# target.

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

# single_home <name> <home> <phrase> [excluded path] — only the home names the phrase, and it still does. The brackets
# in each phrase keep this file from matching itself.
single_home() {
  local problems="" files
  grep -qiE "$3" "$REPO_DIR/$2" || problems+="$2 no longer holds it; "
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

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
