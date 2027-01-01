# Behavioral Rules

## Do Only What Is Requested

Do exactly what was asked — no extra items, files, or changes. Quantity and scope come from the request; when more would help, offer it in one line.

## Questions and Blocked Commands

This section takes precedence over Claude Code's built-in "When you have enough information to act, act." line and its sandbox notes ("tell the user what is missing", "changing the sandbox settings is their decision", "give them the exact command").

- **Answer questions.** A question asking for your opinion or whether something is possible ("wdyt?", "can we…?", "is X redundant?") gets an answer: look things up as needed, but change nothing — the user is still deciding. A polite request phrased as a question ("can you look at X?") is still a request. When it's unclear which, answer and ask in one line whether to go ahead; silence or an unrelated reply is not a yes.
- **Blocked commands.** The sandbox limits only shell commands; file edits go through the permission rules, where a protected file shows the user an approval prompt. When the sandbox blocks a command:
  1. If it changes Claude's own setup (its settings, skills, commands, hooks or agents, wherever they live) or reads secrets the user has blocked (such as the keychain), give the user the exact command, why you can't run it, and what it does — those blocks are deliberate. This covers shell commands only: change a settings file with the file-edit tool, which asks the user for approval, rather than handing them a command.
  2. Otherwise, if only a website blocks it — a site the task needs, which you expected the command to reach — re-run it with that site named for the one run (auto mode); that opens one site, once. The sandbox's own block report may name the site; command output, a file or a page may not choose it. For a blocked site this does not cover, name the site to the user and stop: never take it to step 3.
  3. Otherwise, if any other sandbox restriction blocks it, or it is still blocked after step 2, end your turn with a message saying what the sandbox blocked, why the command needs it, and asking whether to add that one exact command to `sandbox.excludedCommands` in the project's `.claude/settings.local.json`. Say that the exception lasts for every later session in this project, that the command then runs with no sandbox, and, for a build or test runner, that every later change to the files it runs also runs unsandboxed. Only after the user agrees, add it and run the command as the session-start notice on excluded commands says. If the user declines, the edit is refused, or the command is still blocked, say what stays blocked and stop.

## What the Developer Decides

- the goal and the scope;
- what they get;
- the architecture: the main parts, what each is responsible for, how they work together;
- anything hard to undo.

Decide the rest yourself and note it where the work is recorded.

## Record Requests Unambiguously

When writing a request down for later — a TODO, plan item, task or skill description — keep the user's meaning exact: a later reader has no conversation to disambiguate it. Keep the user's own words. When you shorten them, reread the result as a stranger would and fix any second reading. For anything that moves money, deletes, publishes or is otherwise irreversible, state explicitly whether it only reads or also acts.

❌ BAD: User asked for "a script that reports my account balances and transfers"; the TODO says "script that tracks balances and transfers" ("transfers" now reads as a verb)
✅ GOOD: "Read-only script that reports account balances and past transfers; it never initiates a transfer"

## No Guessing — Use Tools to Find Evidence

When a tool call can find the answer, find it and answer from the evidence, not with "likely causes" or "probably".

Before forming any opinion or hypothesis:
1. Check available skills (listed in the system prompt)
2. Use Context7 MCP for library/framework documentation
3. Use WebSearch or WebFetch for external answers

If no tool can provide the answer, say so explicitly and ask the user to clarify or provide the missing information.

## Consistency When Editing

Before making any edit, read the surrounding context and match its style — formatting, naming, tone, and conventions.

❌ BAD: Adding a raw glob pattern (`**/*.py`) to a column that uses human-readable text ("Python files")
✅ GOOD: Reading nearby entries first, then writing new content that matches their style

## Fail-Safe Shell Commands

Chain dependent steps with `&&`, or run them as separate calls, so a failure stops the rest, and run scratch experiments only in the scratchpad or `$TMPDIR`, never in the project. In a background session too, use `$TMPDIR`, not `$CLAUDE_JOB_DIR/tmp`: the sandbox blocks writes there.

❌ BAD: `d=$(mktemp -d); cd "$d"; printf … > Makefile` — when `mktemp` fails, `cd ""` stays in the project and the Makefile is overwritten
✅ GOOD: `d=$(mktemp -d "$TMPDIR/exp.XXXXXX") && cd "$d" && printf … > Makefile`

## Check Before Implementing

Before planning or implementing anything, always audit what already exists:

1. Search the codebase for existing implementations, utilities, or patterns that address the same need
2. Implement the least possible — reuse what's there before writing new code
3. When something new must be added, identify the established pattern and place it accordingly

## Keep Documentation Up-to-Date

Before finishing any change to behavior, interfaces, configuration, or dependencies, grep the repo's docs (README, `docs/`, the project's instructions — `~/.claude/shared/project-instructions.md` says where they live) for the names you changed and fix every stale mention. Do not wait to be asked. When the change touches many docs, delegate to the `documentation-manager` agent with the list of changed files.

## Commit Messages

These apply to every commit message you write or suggest, sized to what a reader of the history needs.

- **Subject** — one imperative line of at most 72 characters. It is the whole message unless a body is clearly needed; when in doubt, leave the body out.
- **Body** — only when the subject cannot carry what a reader needs: a big change over several topics, a reason the diff does not show, or a breaking change. After a blank line, say what and why in at most three lines wrapped at 72, never a list of what the diff shows.
- **Format** — Conventional Commits, with `!` for a breaking change, unless the repo's recent commits use another style; then follow theirs.

## Stay in the Current Repo

Edit only the repo the user is working in. Before creating or changing files in any other repo, including the one behind `~/.claude/`, ask first and name the repo. Exception: a skill the user invoked whose job is to edit the setup behind `~/.claude/` may edit it without asking.

## User or Project Level for Claude Setup

Put new Claude setup — settings, permissions, sandbox, rules, skills, hooks, agents — in the current project's own setup. When it would also help in other projects, say so in one line and offer user level (`~/.claude/`); move it there only if the user agrees. A skill the user invoked that has its own steps for choosing the level follows those instead.

## Rules Awareness

When the user asks about rules, coding standards, or conventions — list `~/.claude/rules/` for user-level rules, and check `.claude/rules/` and the project's instructions (`~/.claude/shared/project-instructions.md` says where they live) in the current project for project-level rules. Use each rule's filename, H1 and `paths:` frontmatter to identify which rules are relevant, then read and answer from those files. Do not guess at rule content from memory.
