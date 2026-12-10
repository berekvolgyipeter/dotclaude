#!/usr/bin/env bash
# Print the command that runs each of a project's lint and test targets. Every line starts with its target's name:
#   lint: make lint | task lint | none
#   test near match: make go-test           (for `none`: a real target with the word as a whole part of its name)
#   test near match: task test:unit — desc  (a task's description, when it has one)
#   test instruction: <what to run instead> (for every `none`)
# The Makefile wins over the Taskfile; `none` means neither defines the target.
# Usage: check-commands.sh <project dir>

set -uo pipefail

root="${1:-}"
if [ -z "$root" ] || [ ! -d "$root" ]; then
  echo "usage: check-commands.sh <project dir>" >&2
  exit 1
fi

# The real make targets, one per line: the rule section (`# Files`) of make's database, minus what it marks "not a
# target" and special names starting with `.`. A dry run would also succeed for a mere file or dir of that name, and
# fail for a real target whose prerequisites are missing.
make_targets() {
  command -v make >/dev/null 2>&1 || return 0
  # -q exits non-zero by design; only the printed database matters.
  (cd "$root" && make -pRrq : 2>/dev/null || true) | awk '
    /^# Files/ { in_files = 1 }
    /^# Not a target/ { skip = 1; next }
    in_files && !skip && /^[^#.[:space:]][^:=[:space:]]*:/ && !/^[^:]*:=/ { sub(/:.*/, ""); print }
    { skip = 0 }' | LC_ALL=C sort -u
}

# The Taskfile's tasks, one JSON object per line.
task_list() {
  command -v task >/dev/null 2>&1 && compgen -G "$root/[Tt]askfile*.y*ml" >/dev/null || return 0
  (cd "$root" && task --list-all --json 2>/dev/null) | jq -c '.tasks[]?' 2>/dev/null
}

MAKE_TARGETS="$(make_targets)"
TASKS="$(task_list)"

defines_make() {
  grep -qxF -- "$1" <<<"$MAKE_TARGETS"
}

# A task counts by its name or any alias.
defines_task() {
  jq -en --arg t "$1" 'any(inputs; .name == $t or any(.aliases[]?; . == $t))' <<<"$TASKS" >/dev/null 2>&1
}

# The commands of the real targets with the word, or its plural, as a whole part of their name, sorted.
near_matches() {
  {
    awk -v w="$1" '{ n = split($0, parts, /[^[:alnum:]]+/)
      for (i = 1; i <= n; i++) if (parts[i] == w || parts[i] == w "s") { print "make " $0; next } }' \
      <<<"$MAKE_TARGETS"
    jq -rn --arg w "$1" 'inputs
      | select(any(([.name] + (.aliases // []))[] | splits("[^A-Za-z0-9]+"); . == $w or . == $w + "s"))
      | "task \(.name)" + (if (.desc // "") != "" then " — \(.desc | gsub("\\s+"; " "))" else "" end)' \
      <<<"$TASKS" 2>/dev/null
  } | LC_ALL=C sort -u
}

for target in lint test; do
  if defines_make "$target"; then
    echo "$target: make $target"
  elif defines_task "$target"; then
    echo "$target: task $target"
  else
    echo "$target: none"
    near_matches "$target" | sed "s/^/$target near match: /"
    echo "$target instruction: run the near matches above that the repo's own docs name for this; if they name none," \
      "run the $target command the docs give; if they give none, say so. Never build a $target command by hand."
  fi
done
