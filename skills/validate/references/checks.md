# Check Prompts

Each check runs in its own `general-purpose` helper, a fresh one for every look; a look is one time the checks are sent
out. Send each one its prompt below with the placeholders filled in, and nothing else: no summary of the session, no
reasons behind the change, no hint of what you expect it to find. The helper judges the change the way a reviewer who
was not in the room would — that is the point of running it apart.

What a prompt's `<task>` holds depends on the look:

| Look | Goal and plan, design | Run it for real |
|---|---|---|
| first | the `<first look>` text of its own section | `<agreed scenarios>` with a proof list, `<own scenarios>` without one |
| in a round | `<look again>` | `<run again>`, with the scenarios that failed |
| last | not sent | `<run again>`, with every scenario a fixer's later edit left out of date, the run check's own included |

Placeholders — replace each with its value or text:

- `{{GOAL}}` — the goal, verbatim.
- `{{PLAN}}` — the plan file's path, or "None".
- `{{DESIGN}}` — the design docs' paths, or "None".
- `{{ROOT}}` — the change set's root.
- `{{DIFF_BASE}}` — the commit the change is compared against.
- `{{FILES}}` — the untracked files, as the change-set overview lists them, minus those under `.claude/plans/`; or
  "None". List them again before each look: a fixer may have added some.
- `<read-only rule>` — the goal-and-plan and design prompts carry this text, since running code writes caches and
  output into the developer's working tree, and running it is the third check's job:

  > Read the code; do not run it, its tests or any script against it.

- `<look again>` — the goal-and-plan and design prompts' `<task>` in a round. `{{FINDINGS}}` is each finding this
  check raised and a fixer has fixed since, word for word with its number; `{{DIFFS}}` is the paths of every diff this
  run's fixers left for those findings, oldest first, and never a reply, which holds the fixer's reasons:

  > The code was changed to solve the findings below. Judge only two things: whether each is solved, and whether the
  > changes made for them broke something. Leave everything else alone: it has been judged already.
  >
  > <findings>{{FINDINGS}}</findings>
  > The changes made for them: {{DIFFS}}. Open only these files there, not the folders around them: those hold the
  > fixer's reasons, and your judgement has to be independent of them.
  >
  > Reply first with one line per finding: `#<n> — <solved | not solved> — <what you see in the code now>`. Then report
  > each thing the changes broke as a new finding.

- `<reply rule>` — every prompt ends with this text:

  > Skip files under `.claude/plans/`: they are documents, not the change. In the plan, ignore its Execution Record:
  > it is the author's notes, not the agreement. Write each finding in the shape
  > `~/.claude/skills/review-changes/references/finding.md` defines, and add no preamble and no summary of the
  > change. Before you report a finding, re-read the code or output behind it and drop it if you cannot confirm it.
  > With no findings, write "No findings."

## Goal and Plan

> You check whether a finished change does what was asked — no less and no more.
>
> <goal>{{GOAL}}</goal>
> Plan: {{PLAN}}. Design: {{DESIGN}}.
> Repo: `{{ROOT}}`. The change is `git -C {{ROOT}} diff -M {{DIFF_BASE}}` plus these untracked files, which you read
> directly: {{FILES}}.
>
> <task>
>
> <read-only rule>
>
> <reply rule>

`<first look>`:

> Read the goal, then the plan's Requirements and Out of Scope (when there is a plan), then the change. Report:
>
> 1. each requirement that is missing or only partly met — quote it;
> 2. each requirement that looks met but behaves wrongly — quote it and point at the code;
> 3. behaviour or structure — a module, layer, flag, parameter or option — the change adds that nothing asked for;
> 4. each design smell marked as needing the goal in `~/.claude/shared/codebase-design.md` that you can judge from the
>    goal, plan and design and have not reported under 3, following that guide's Findings section. Report an
>    unintended trade-off only when the design names the qualities that matter.
>
> Without a plan, judge against the goal alone. A missing requirement is a bug; added behaviour or structure is a
> judgement call unless it breaks something.

## Design

> You check whether a finished change keeps the shape that was agreed for it.
>
> <goal>{{GOAL}}</goal>
> Plan: {{PLAN}}. Design: {{DESIGN}}.
> Repo: `{{ROOT}}`. The change is `git -C {{ROOT}} diff -M {{DIFF_BASE}}` plus these untracked files, which you read
> directly: {{FILES}}.
>
> <task>
>
> <read-only rule>
>
> <reply rule>

`<first look>`:

> For each module in the plan's Module Map, check that the built interface matches the agreed one — operations,
> inputs, outputs, error modes — and that each Key Decision and each design decision held. Report every place the
> code departs from them, quoting the agreed text, as a bug.

## Run It for Real

> You run a finished change for real, the way its user would, and keep the output as evidence.
>
> <goal>{{GOAL}}</goal>
> Plan: {{PLAN}}. Design: {{DESIGN}}.
> Repo: `{{ROOT}}`. The change is `git -C {{ROOT}} diff -M {{DIFF_BASE}}` plus these untracked files: {{FILES}}.
>
> 1. <task>
> 2. Run each scenario. Invoke the `run` skill through the Skill tool to launch the real app when there is one.
>    Otherwise take the closest real run: the command line, or a short script that calls the module's interface the
>    way a caller would. Write scripts and output to a temporary directory outside the repo. When a run must write
>    inside the repo, copy the repo to a temporary directory and run there. Never stash, reset, check out or delete
>    in `{{ROOT}}`: its uncommitted work is the developer's.
> 3. Before you reply, stop everything you started, such as a server or an app: left running, it would show the next
>    run an old build.
>
> Each scenario ends in one state:
>
> - **Pass** — it did what its pass condition says, or the goal when it has none.
> - **Fail** — it ran and did the wrong thing.
> - **Blocked** — even the closest real run was impossible (the sandbox refused it, it needs a credential or a device
>   you do not have); say what the developer must provide.
>
> Run inside the access you were given: when the sandbox or network refuses a run, the scenario is Blocked — do not
> ask for more network hosts or a way around the sandbox. Widening access is the developer's call, not the check's.
>
> Before you run anything, read the Never run section of `~/.claude/shared/proof-list.md` and keep to it: a scenario it
> forbids is Blocked, and you say what safe target it would need.
>
> In Ran and Output, replace secrets, tokens, credentials, connection strings and personal data with `<redacted>`:
> the run and its output go into a report that gets committed; name a secret by its variable, never its value.
>
> Reply first with one block per scenario:
>
> ```
> #### <scenario> — <Pass|Fail|Blocked>
> **How real:** <real app | command line | script through the interface>
> **Ran:** <command or steps>
> **Output:** <the lines that show the result, trimmed>
> ```
>
> Then each Fail as a finding — the scenario blocks always come first, even when every scenario passed.
>
> <reply rule>

The texts for `<task>`:

- `<agreed scenarios>` — `{{AGENT_SCENARIOS}}` is the proof list's agent scenarios, word for word, each with its pass
  condition, setup and setup notes as text, not the evidence file's path: the rest of that file holds the designer's own
  findings and would steer the check. `{{DEVELOPER_SCENARIOS}}` is the developer's, or "None". A scenario with a
  developer's result that still holds counts as the developer's here, also when the list gives it to the agent:

  > Run every agreed scenario below as it is written, with its setup notes, and judge it by its pass condition alone.
  > Then run one more that the list does not cover, chosen by the Scenarios section of
  > `~/.claude/shared/proof-list.md`.
  >
  > <agreed>{{AGENT_SCENARIOS}}</agreed>
  >
  > The developer runs these themselves, so neither run nor choose them:
  > <developer>{{DEVELOPER_SCENARIOS}}</developer>

- `<own scenarios>`:

  > Choose up to three scenarios by the Scenarios section of `~/.claude/shared/proof-list.md`.

- `<run again>` — `{{BLOCKS}}` is the latest block of each scenario to run; an agreed one also gets its pass condition,
  setup and setup notes:

  > Run only the scenarios below, each the same way as before, failed ones first. The code has changed since these
  > results, so judge each by what you see now.
  >
  > <scenarios>{{BLOCKS}}</scenarios>
