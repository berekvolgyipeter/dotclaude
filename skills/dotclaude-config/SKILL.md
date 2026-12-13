---
name: dotclaude-config
description: Answer questions about dotclaude, the shared Claude Code setup behind ~/.claude/, and help configure it — its DOTCLAUDE_* variables, hooks, settings and where a setting belongs. Use when the user asks how dotclaude works, or wants to turn one of its hooks on or off or change its settings.
argument-hint: "[question or setting]"
---

# dotclaude config

Read `README.md` in the dotclaude repo, the folder that `readlink ~/.claude/settings.json` points into, and answer from it. Open a file it links to only when the README doesn't settle the question.

Change a setting only when the user asks. Unless they want it in every project, put it in the current project's `.claude/settings.local.json`. `autoMode` works only in `~/.claude/settings.json`; check that any other setting is honored at project level before putting it there.

$ARGUMENTS
