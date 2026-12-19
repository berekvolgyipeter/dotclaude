#!/usr/bin/env bash
# Shared by the tests that start stages: a throwaway HOME, a project holding one change folder, a fake `claude` on PATH
# that logs every call and answers as Claude Code does, fake link openers that log the link, a session transcript, and
# the checks on what a script printed.
# shellcheck disable=SC2034  # variables are used by the sourcing tests

FAILS=0
SESSION="1a2b3c4d-0000-4000-8000-000000000001"
# The id the fake `claude --bg` reports for the session it starts.
NEW_SESSION="9f8e7d6c"
# A design reply that is done: it ends with design's next-step line in a code block.
DONE_REPLY=$'The design is confirmed.\n\n```\n/write-plan .claude/plans/01-demo-change\n```'

# new_case — a throwaway HOME, a project holding the change folder .claude/plans/01-demo-change, the fake claude and
# link openers, and a session that runs in a terminal, wherever the tests themselves run
new_case() {
  # The folder's real path, so it compares equal to the folder the fake claude reports.
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/stages.XXXXXX")" && WORK="$(cd "$WORK" && pwd -P)" || exit 1
  PROJECT="$WORK/project"
  TRANSCRIPT="$WORK/transcript.jsonl"
  mkdir -p "$WORK/home" "$WORK/bin" "$PROJECT/.claude/plans/01-demo-change"
  CLAUDE_LOG="$WORK/claude.log"
  : >"$CLAUDE_LOG"
  cat >"$WORK/bin/claude" <<'FAKE'
#!/usr/bin/env bash
# Logs one line per call (its folder and arguments), then answers as FAKE_VERDICT / FAKE_BG say.
printf '%s\t%s\n' "$PWD" "$*" >>"$CLAUDE_LOG"
case " $* " in
  *" --bg "*)
    case "${FAKE_BG:-ok}" in
      ok) echo "backgrounded · 9f8e7d6c · session" ;;
      refused)
        printf 'Workspace not trusted.\nRun `claude` once and accept the trust prompt, then retry.\n' >&2
        exit 1 ;;
    esac
    exit 0 ;;
esac
cat >/dev/null
[ "${FAKE_VERDICT:-question}" = fail ] && exit 1
printf '{"type":"result","structured_output":{"verdict":"%s"}}\n' "${FAKE_VERDICT:-question}"
FAKE
  OPEN_LOG="$WORK/open.log"
  : >"$OPEN_LOG"
  cat >"$WORK/bin/open" <<'FAKE'
#!/usr/bin/env bash
# Logs the link, then answers as FAKE_OPEN says. Its output must not reach the hook's own.
printf '%s\n' "$1" >>"$OPEN_LOG"
echo "opener output"
[ "${FAKE_OPEN:-ok}" = ok ]
FAKE
  cp "$WORK/bin/open" "$WORK/bin/xdg-open"
  chmod +x "$WORK/bin/claude" "$WORK/bin/open" "$WORK/bin/xdg-open"
  export CLAUDE_CODE_ENTRYPOINT=cli
  unset FAKE_VERDICT FAKE_BG FAKE_OPEN MODE
}

# run <script> <stdin> [args...] — runs the script inside the case; sets OUT and STATUS
run() {
  local script="$1" input="$2"
  shift 2
  OUT="$(HOME="$WORK/home" PATH="$WORK/bin:$PATH" CLAUDE_PROJECT_DIR="$PROJECT" CLAUDE_LOG="$CLAUDE_LOG" \
    FAKE_VERDICT="${FAKE_VERDICT:-question}" FAKE_BG="${FAKE_BG:-ok}" \
    OPEN_LOG="$OPEN_LOG" FAKE_OPEN="${FAKE_OPEN:-ok}" bash "$script" "$@" <<<"$input")"
  STATUS=$?
}

# transcript <last reply> [reply id] — writes the session's record: an earlier reply, the last one, then everything that
# is not a reply of the main session
transcript() {
  {
    jq -cn '{type: "assistant", uuid: "reply-0", message: {role: "assistant", content: [
      {type: "text", text: "An earlier reply."}]}}'
    jq -cn '{type: "user", message: {role: "user", content: "ok"}}'
    jq -cn --arg t "$1" --arg id "${2:-reply-1}" '{type: "assistant", uuid: $id, message: {role: "assistant",
      model: "claude-some-model", content: [{type: "thinking", thinking: "private reasoning"},
      {type: "text", text: $t}]}}'
    jq -cn '{type: "assistant", uuid: "side-1", isSidechain: true, message: {role: "assistant", content: [
      {type: "text", text: "A subagent reply.\n\n/implement .claude/plans/01-demo-change"}]}}'
    jq -cn '{type: "assistant", uuid: "tool-1", message: {role: "assistant", content: [{type: "tool_use", id: "t1",
      name: "Bash", input: {}}]}}'
    jq -cn '{type: "assistant", uuid: "notice-1", message: {role: "assistant", model: "<synthetic>", content: [
      {type: "text", text: "You have hit your limit."}]}}'
  } >"$TRANSCRIPT"
}

# typed <command> <args> — the hook input for a typed command, in a session whose record is the transcript; MODE is the
# session's approval setting (default auto), or `none` for a session that reports none
typed() {
  jq -cn --arg s "$SESSION" --arg t "$TRANSCRIPT" --arg c "$1" --arg a "$2" --arg mode "${MODE:-auto}" \
    '{session_id: $s, transcript_path: $t, hook_event_name: "UserPromptExpansion", command_name: $c, command_args: $a}
      + if $mode == "none" then {} else {permission_mode: $mode} end'
}

block_reason() { jq -r 'select(.decision == "block") | .reason' <<<"$OUT" 2>/dev/null; }
context_text() { jq -r '.hookSpecificOutput.additionalContext // empty' <<<"$OUT" 2>/dev/null; }

bg_calls() { grep -c $'\t--bg ' "$CLAUDE_LOG"; }
# The last background start: the folder it ran in, a tab, and its arguments.
bg_line() { grep $'\t--bg ' "$CLAUDE_LOG" | tail -n 1; }

opened_links() { grep -c . "$OPEN_LOG"; }

# check <name> <1 when it passed>
check() {
  if [ "$2" = 1 ]; then
    echo "ok   - $1"
  else
    echo "FAIL - $1"
    echo "       exit: $STATUS  stdout: $OUT"
    [ -s "${CLAUDE_LOG:-}" ] && sed 's/^/       claude call: /' "$CLAUDE_LOG"
    [ -s "${OPEN_LOG:-}" ] && sed 's/^/       opened link: /' "$OPEN_LOG"
    FAILS=$((FAILS + 1))
  fi
}
