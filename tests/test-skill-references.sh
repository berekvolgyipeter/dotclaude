#!/usr/bin/env bash
# Behavior tests for skills/plugin-browser/scripts/skill_references.py (syncs a skill's reference clones).
# Each case uses a throwaway HOME and serves github.com URLs from local bare repos, so nothing touches the network.

set -uo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/skills/plugin-browser/scripts/skill_references.py"
FAILS=0

# new_case — an empty HOME, a skill folder (SKILL_DIR) and a bare repo served as github.com/Owner/Repo
new_case() {
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/skill-references.XXXXXX")" || exit 1
  WORK="$(cd "$WORK" && pwd -P)"
  SKILL_DIR="$WORK/demo"
  CLONES="$WORK/home/.claude/skills-references"
  STAMP="$CLONES/.demo-synced"
  mkdir -p "$SKILL_DIR/references" "$CLONES/demo" "$WORK/seed"
  git -C "$WORK/seed" init -q
  touch "$WORK/seed/README.md"
  git -C "$WORK/seed" add README.md
  git -C "$WORK/seed" -c user.name=t -c user.email=t@example.com commit -qm seed
  mkdir -p "$WORK/remotes/Owner"
  git clone -q --bare "$WORK/seed" "$WORK/remotes/Owner/Repo.git"
}

# catalog <github>... — the skill's catalog with those repos
catalog() {
  jq -n '{repos: [$ARGS.positional[] | {github: .}]}' --args "$@" >"$SKILL_DIR/references/catalog.json"
}

# run_sync [command] — runs sync, or the given command, on the skill
run_sync() {
  OUT="$(HOME="$WORK/home" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.file://$WORK/remotes/.insteadOf" \
    GIT_CONFIG_VALUE_0="https://github.com/" python3 "$SCRIPT" "${1:-sync}" "$SKILL_DIR" 2>&1)"
  STATUS=$?
}

# days_ago <n> — a touch -t time n days before now (BSD date, else GNU date)
days_ago() {
  date -v-"$1"d +%Y%m%d%H%M 2>/dev/null || date -d "-$1 days" +%Y%m%d%H%M
}

# check <name> <condition...> — runs the condition after the sync
check() {
  local name="$1"
  shift
  if "$@"; then
    echo "ok   - $name"
  else
    echo "FAIL - $name"
    echo "       exit: $STATUS  output: $OUT"
    FAILS=$((FAILS + 1))
  fi
  rm -rf "${WORK:?}"
}

is_synced() { [ "$STATUS" = 0 ] && [ -f "$CLONES/demo/owner-repo/README.md" ] && [ -f "$STAMP" ]; }
lists_folders() { [ "$STATUS" = 0 ] && grep -qxF "Owner/Repo"$'\t'"$CLONES/demo/owner-repo" <<<"$OUT"; }
is_synced_and_listed() { is_synced && lists_folders; }
is_refused_uncloned() { is_refused "same clone folder" && [ -z "$(ls -A "$CLONES/demo")" ]; }
is_failed_and_listed() {
  [ "$STATUS" != 0 ] && [ ! -e "$STAMP" ] && grep -qxF "Owner/missing"$'\t'"$CLONES/demo/owner-missing" <<<"$OUT"
}
is_skipped_and_listed() { [ ! -e "$CLONES/demo/owner-repo" ] && lists_folders; }
is_refused() { [ "$STATUS" != 0 ] && [[ "$OUT" == *"$1"* ]] && [ ! -e "$STAMP" ]; }
is_unstamped() { [ "$STATUS" != 0 ] && [ ! -e "$STAMP" ]; }

# --- behaviors ---

new_case
catalog Owner/Repo
run_sync
check "a sync clones each repo into its lower-case owner-repo folder and stamps the sync time" is_synced

new_case
catalog Owner/missing
run_sync
check "a failed repo leaves the sync unstamped" is_unstamped

new_case
catalog "Owner/Repo --upload-pack=evil"
run_sync
check "a malformed github repo name is refused" is_refused "malformed github repo"

new_case
catalog a-b/c a/b-c
run_sync
check "two repos that map to one folder are refused and nothing is cloned" is_refused_uncloned

new_case
catalog Owner/Repo
run_sync
rm -rf "${CLONES:?}/demo/owner-repo"
run_sync sync-if-due
check "sync-if-due skips a fresh sync newer than the catalog and lists each repo's folder" is_skipped_and_listed

new_case
catalog Owner/Repo
mkdir -p "$CLONES" && touch -t "$(days_ago 1)" "$STAMP"
run_sync sync-if-due
check "sync-if-due syncs when the catalog is newer than the last sync, and lists each repo's folder" \
  is_synced_and_listed

new_case
catalog Owner/Repo
touch -t "$(days_ago 40)" "$SKILL_DIR/references/catalog.json"
mkdir -p "$CLONES" && touch -t "$(days_ago 31)" "$STAMP"
run_sync sync-if-due
check "sync-if-due syncs when the last sync is older than 30 days" is_synced_and_listed

new_case
catalog Owner/missing
run_sync sync-if-due
check "sync-if-due exits non-zero when the sync fails, still listing each repo's folder" is_failed_and_listed

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS failed"
  exit 1
fi
echo "all passed"
