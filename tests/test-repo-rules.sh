#!/usr/bin/env bash
# Checks this repo's own rules that a script can verify: every command opts out of model invocation, every linked
# entry is named in README.md, every linked entry is installed in ~/.claude/, each design smell is defined in one file,
# the commit message rules are defined in one file, and so are the per-repo change-folder file names and the rule for
# deciding alone on sorted findings.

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

# A file that names the skip condition holds the rule for deciding alone on sorted findings. The brackets keep this
# file from matching itself.
deciding_home="shared/finding-sorts.md"
deciding_phrase='harm it remove[s]'
deciding_rule=""
grep -qi "$deciding_phrase" "$REPO_DIR/$deciding_home" || deciding_rule+="$deciding_home no longer holds the rule; "
files="$(git -C "$REPO_DIR" grep --untracked -liE "$deciding_phrase" -- . ":!$deciding_home" ':!.claude/plans' \
  ':!retros')"
[ $? -le 1 ] || files="git grep failed"
[ -z "$files" ] || deciding_rule+="${files//$'\n'/ }"
check "the rule for deciding alone on findings is defined only in $deciding_home" "$deciding_rule"

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
