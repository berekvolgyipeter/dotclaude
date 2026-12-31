## Planning Context

The project knowledge every design, planning and execution step works from. Follow only the sections your caller names; when it names none, follow them all.

### 1. Glossary and ADRs

- Read the glossary and the ADRs that touch the area, found where section 1 of `~/.claude/shared/domain-docs.md` says they live.
- Use the glossary's terms in everything you write; don't drift to synonyms.
- Treat a recorded decision as settled. If your work contradicts an ADR, say so explicitly and justify it — never override it silently.
- If none of these files exist, proceed silently.

### 2. Rules

Rules without `paths:` frontmatter are already loaded, and rules with `paths:` load when you read a file that matches them. Rules for file types the work will create or change but you have not read yet are missing — list `~/.claude/rules/` and the project's `.claude/rules/`, and read each rule whose `paths:` globs match those files.

### 3. Change folder

Each change gets one folder, even when it spans several repos. Put it in the plans location:

- **Working inside a repo or worktree the change touches** → its `.claude/plans/`.
- **Working from somewhere else** (a folder holding several repos, a home or notes folder) → wherever this workspace already keeps plans: a folder the conversation names, or one the project's instructions (`~/.claude/shared/project-instructions.md` says where they live) or its existing layout points to. If nothing points anywhere, ask once.

Name the folder with a zero-padded sequential number followed by a kebab-case slug of the goal, so changes sort in creation order — e.g. `01-add-oauth-login/`, then `02-messaging/`. The number is the highest existing `NN-` prefix in the plans location, files and folders alike, plus one, or `01` when there is none. List the plans location again right before creating the folder, not from an earlier listing: another session may have added one since. The Write tool creates the folders.

Every file in it covers exactly one repo. When the change touches one repo:

- `design.md` — the design doc
- `evidence.md` — code facts with `file:line` evidence, gathered while designing, and the setup notes of the proof list
- `plan.md` — the implementation plan
- `validation.md` — the validation report of the finished change
- `away.md` — the decided-while-away list: every assumption taken and step skipped while away mode was on
- `archived/` — documents of a dropped design

When it touches several, each file is per repo, suffixed with the repo's name: `design-<repo>.md`, `evidence-<repo>.md`, `plan-<repo>.md`, `validation-<repo>.md`, `away-<repo>.md`. The design docs link to each other.

One file covers the whole change, however many repos it touches: `AWAY-HANDOVER.md`, the short summary the developer reads after an away run.

### 4. Next-step line

A stage that is done ends its final reply with its next-step line: the command that starts the next stage on the same change, alone in a fenced code block so the developer can copy it, with nothing after the block. Leave it out while the stage is not done — a question, a wait or a dead end ends without it.

| Stage | Its next-step line |
| :- | :- |
| `design-change` | `/write-plan <change folder>` |
| `write-plan` | `/implement <change folder>` |
| `implement` | `/validate <change folder>` (just `/validate` when there is no change folder) |
| `validate` | none — the developer reviews the diff |
| `retro` | `/design-change <report>` |

`<change folder>` is the change folder's path, relative to the repo root. When the change spans several repos, end instead with one line per repo, each in its own code block and naming the repo after the folder — `/write-plan <change folder> <repo>`.
