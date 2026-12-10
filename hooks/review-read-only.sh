#!/bin/bash
# PreToolUse hook in the reviewer agents' frontmatter (agents/review/review-*.md): lets a Bash call through only when it
# is one of the read commands their tool lists name — alone, or piped into grep — and blocks anything else with exit 2.
# Keep its read commands in step with those tool lists.
# Rather than parse the shell, it refuses what it cannot read for sure: only single quotes, whose text is literal.

set -uo pipefail

RULE="Review agents only read: run \`git -C <dir> diff …\`, \`git -C <dir> show …\`, \`grep …\` or \`find …\` \
(without -exec, -delete or another find action that runs or writes), one per call, optionally piped into grep. \
Quote with single quotes only; no double quotes, backslashes, \$, backticks, braces, redirects, ;, & or cd. \
No scratch repos, nothing that writes."

block() {
  echo "$RULE" >&2
  exit 2
}

command=$(jq -r '.tool_input.command // empty') || { echo "review-read-only: cannot read the call (jq)" >&2; exit 2; }
[ -n "$command" ] || exit 0

# Split at each | outside single quotes. `masked` has quoted text replaced, `plain` has the quotes removed, as bash
# reads the words.
masked_segments=() plain_segments=() masked="" plain="" quoted=0
for ((i = 0; i < ${#command}; i++)); do
  c=${command:i:1}
  if [ "$c" = "'" ]; then
    quoted=$((1 - quoted))
  elif [ "$quoted" = 0 ] && [ "$c" = "|" ]; then
    masked_segments+=("$masked") plain_segments+=("$plain") masked="" plain=""
  elif [ "$quoted" = 1 ]; then
    masked+=x plain+=$c
  else
    masked+=$c plain+=$c
  fi
done
[ "$quoted" = 0 ] || block
masked_segments+=("$masked") plain_segments+=("$plain")

# The first command may be any of the read commands; a command piped from it, only grep.
READ="^(git[[:space:]]+-C[[:space:]]+[^[:space:]]+[[:space:]]+(diff|show)|find|grep)([[:space:]]|$)"
FIND_ACTION="(^|[[:space:]])-(exec|execdir|ok|okdir|delete|fprint|fprint0|fprintf|fls)([[:space:]]|$)"
for i in "${!masked_segments[@]}"; do
  segment=$(sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"${masked_segments[i]}")
  [[ $segment =~ [\"\\\$\`{}\;\&\<\>\(\)] || $segment == *$'\n'* ]] && block
  if [ "$i" = 0 ]; then
    [[ $segment =~ $READ ]] || block
  else
    [[ $segment =~ ^grep([[:space:]]|$) ]] || block
  fi
  [[ $segment == find* && ${plain_segments[i]} =~ $FIND_ACTION ]] && block
  # git accepts an abbreviated long option, so --outp=f would write as --output=f does.
  [[ $segment == git* && ${plain_segments[i]} =~ (^|[[:space:]])--out ]] && block
done
exit 0
