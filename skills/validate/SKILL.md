---
name: validate
description: Validate a finished change before the developer reviews the diff and commits — independent helpers check it against its goal, plan and design and run it for real; it fixes its own findings in one round, asking only when a fix would change what was agreed, and a validation report records run evidence, a risk summary and a diff reading order. Use after implement reports done, or on any change written by hand, when the user wants proof it works or asks to validate, verify or check a change against its goal.
argument-hint: "[@change-folder]"
hooks:
  Stop:
    - hooks:
        - type: command
          command: "bash $HOME/.claude/hooks/away.sh check validate"
          timeout: 60
---

# Validate

Check a finished change against what it was for, run it for real, and hand the developer a map for the diff review.

<request>
$ARGUMENTS
</request>

Read `~/.claude/shared/meet-the-user.md` and follow it whenever you ask the user something or report to them.

While away mode is on, follow `~/.claude/shared/away-mode.md`.

## 1. Resolve the Inputs

- **Change folder** — the one the request names, else the one this conversation worked in, else none.
- **Plan and design** — the change folder's plan and design, named as the Change folder section of
  `~/.claude/shared/planning-context.md` says; when the folder holds one plan per repo and the request names none, ask
  which repo before anything else.
- **Goal** — the design's Goal section, else the plan's, else what the user wants to be true as this conversation
  settled it. With none of these, ask for it in one line, with your best reading as the recommended answer.
- **Change set** — follow `~/.claude/shared/change-set.md` in delta mode, naming the plan's repo when the plan names
  one. Keep the root, branch, diff base and file list. If it stops with a list or "no changes", relay that and stop. Pass
  the root as the repo to the `review-changes` call in step 4.
- **Earlier answers** — when the folder already holds a validation report, read its as-is and not-fixed findings and
  its unticked Deferred items: those findings stay accepted and are not raised again, and all of them carry into the new
  report.

## 2. Run the Checks

Dispatch the helpers in `references/checks.md` in parallel, and wait for all of them:

- **goal and plan**, and **run it for real** — always;
- **design** — only with a plan or design, since without one there is no agreed shape to check against.

Send each exactly its prompt with the placeholders filled in. Add nothing from this session: the author's reasoning
anchors a reviewer to the author's blind spots, and an independent check is worth running only because it does not
share them.

## 3. Sort and Decide

First merge findings that point at the same problem — the checks overlap, so one bug often comes back two or three
times; keep the clearest wording and the highest severity. Then sort each finding as
`~/.claude/shared/finding-sorts.md` defines the sorts, noting for a misread whether the plan or design invited it,
and decide on each alone as its Deciding Alone section says — don't ask the developer. Keep every finding you don't fix
with its sort and a one-line reason for the report: you are sorting the work of the session that wrote the change, so
a drop the developer cannot see is where its bias slips back in.

Ask only about findings whose fix would change the goal, an agreed interface, a key decision or the scope: show them
in one message before the fix round, in the shape `~/.claude/skills/review-changes/references/finding.md` defines,
numbered once, worst first — each helper numbered its own from 1 — each with the options fix now, later or as-is and
your recommended answer, worded so a plain "yes" accepts every recommendation. Act on the answer:

- **fix now** — fixed in the round below.
- **later** — no change; it goes in the report's Deferred list.
- **as-is** — no change; record it with the developer's reason, so a later run does not raise it again.

With no such finding, don't stop: go on to step 4.

## 4. Fix

One round, with no retry; when nothing is to be fixed, run only its review step:

1. **Fix.** A behaviour change goes test-first through the `tdd` skill; anything else directly. Record each fix as
   you make it, as `<what> — <why> — <cost if wrong>`: in the plan's Execution Record when there is a plan — after
   its closing `Complete` entry, under a `Validation` entry — otherwise in the report. Leave the fixes unstaged.
2. **Test.** Run the lint and test commands `bash ~/.claude/scripts/check-commands.sh <root>` prints; for a target it
   prints as `none`, follow its instruction line. A fix whose lint or tests fail is undone — its own edit
   reversed, never the file restored through git — and goes to Deferred as `deferred, fix failed: <what is still
   wrong>`. A failure in code no fix touched was there before the fixes: it goes to Deferred as `deferred, there
   before the fixes: <failure>`, and nothing is undone for it.
3. **Recheck.** Rerun once each check that raised a fixed finding, with the same prompt; the run check also gets its
   first-run scenario blocks, with the instruction to run those scenarios again, failed ones first, so the fix is
   proven on the scenario that failed. Evidence keeps each scenario's latest result. A fixed finding that comes back
   is undone as in item 2 and goes to Deferred as `deferred, fix failed: <what is still wrong>`.
4. **Review the unstaged work.** Invoke the `review-changes` skill with `<root> unstaged`: it covers the unstaged
   fixes, or the whole change when it was never staged. When it reports no changes, there is nothing to review.

Sort and decide on the new findings the recheck and the review raise as in step 3, without asking: one whose fix would
change what was agreed goes to Deferred as `deferred, needs agreement: <what it would change>`. Follow each fix with
Test only — no further recheck or review.

## 5. Report

Write the validation report in the shape `references/report.md` gives, carrying over the earlier report's as-is and
not-fixed findings and unticked Deferred items that this run did not fix, in the change folder, named as the Change
folder section of `~/.claude/shared/planning-context.md` says. Without a change folder, create one as that section
says, named after the goal.

The checks give you the evidence and findings; Risk and the Reading Order are yours to write. Read the change set's
diff for them: what a revert undoes, who else calls or reads what changed, and the one fact the change is safe
because of.

The Reading Order spends the developer's review on risk, not on every line. Under **Read**, list only the spots a
passing test does not make safe: a one-way change (a destructive migration, deleted data, a removed public interface,
anything sent outward), a change other repos, services or stored data depend on, a change to auth, a cross-service
contract or concurrency, and whatever Risk left unproven. Everything else goes under **Skim**, one line each with what
makes it safe. Doubt your own "reversible" most: a diff often hides that a change cannot be undone. When the
project's CLAUDE.md or rules list changes it always treats as one-way, every change that matches one is one-way.

Then reply in chat with only the verdict, in one line, and the reading order, with no next-step line after it, as the
Next-step line section of `~/.claude/shared/planning-context.md` says.
