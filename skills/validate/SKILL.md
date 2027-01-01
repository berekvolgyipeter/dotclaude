---
name: validate
description: Validate a finished change before the developer reviews the diff and commits — independent helpers check it against its goal, plan and design and run it for real; a fresh helper fixes what they find, in as many rounds as the change deserves, asking only when a fix changes something the developer decides or the rounds run out, and a validation report records run evidence, a risk summary and a diff reading order. Use after implement reports done, or on any change written by hand, when the user wants proof it works or asks to validate, verify or check a change against its goal, and when the user gives the result of a scenario that was left to them.
argument-hint: "[@change-folder] [result of a scenario you ran]"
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

**A developer's result.** When the request gives the result of a scenario the developer ran, one the report shows as
Open or Blocked, only record it: run nothing and skip the steps below. Take the change folder the request names. When it
names none, take the one this conversation worked in, if its report has such a scenario the result fits; otherwise look
through the other validation reports in the plans location (the Change folder section of
`~/.claude/shared/planning-context.md` says where that is) for one, and ask which change folder when several fit or none
does. When the folder the request names or the developer picks holds no report, say that validate has to run first, and
stop; when its report has no such scenario the result fits, name those it has, ask which one is meant, and stop if there
are none.

Then read the current date and time, find the scenario in the report, turn its block into the developer's result as
`references/report.md` says, and update the Verdict. A result that could belong to several scenarios needs one short
question first. Reply with the new verdict, the scenarios still open, and for a Fail that the next validate run takes it
as a finding.

## 1. Resolve the Inputs

- **Change folder** — the one the request names, else the one this conversation worked in, else none.
- **Plan and design** — the change folder's plan and design, named as the Change folder section of
  `~/.claude/shared/planning-context.md` says; when the folder holds one plan per repo and the request names none, ask
  which repo before anything else.
- **Goal** — the design's Goal section, else the plan's, else what the user wants to be true as this conversation
  settled it. With none of these, ask for it in one line, with your best reading as the recommended answer.
- **Proof list** — where the Shape section of `~/.claude/shared/proof-list.md` says it stands, with its setup notes.
- **Change set** — follow `~/.claude/shared/change-set.md` in delta mode, naming the plan's repo when the plan names
  one. Keep the root, branch, diff base and file list. If it stops with a list or "no changes", relay that and stop. Pass
  the root as the repo to the `review-changes` call in step 4.
- **Earlier answers** — when the folder already holds a validation report, read its as-is and not-fixed findings and
  its unticked Deferred items: those findings stay accepted and are not raised again, and all of them carry into the new
  report. Its Fixes made carry over too, except a fix that was taken out or replaced since: check each against the code.
  Its results of scenarios the developer ran carry over too, unless a file the scenario goes through was
  modified after the time noted with the result: then the scenario is open again, or back with the run check when the
  proof list gives it to the agent. A Fail that carries over is a finding of this run, unless one of those accepted
  findings covers it; once it is fixed, its result no longer holds: the scenario is open again, or goes to the run
  check in the last look when the proof list gives it to the agent.
- **Fix records** — make one empty folder for this run outside the repo:
  `mktemp -d "${TMPDIR:-/tmp}/validate-fixes.XXXXXX"`.

## 2. Run the Checks

Dispatch the helpers in `references/checks.md` in parallel, with the texts for the first look, and wait for all of them:

- **goal and plan**, and **run it for real** — always;
- **design** — only with a plan or design, since without one there is no agreed shape to check against.

Send each exactly its prompt with the placeholders filled in. Add nothing from this session: the author's reasoning
anchors a reviewer to the author's blind spots, and an independent check is worth running only because it does not
share them.

## 3. Sort and Decide

First merge findings that point at the same problem — the checks overlap, so one bug often comes back two or three
times; keep the clearest wording and the highest severity, and number them once, worst first.
Findings keep their numbers for the whole run, and later ones count on. Then sort each finding as
`~/.claude/shared/finding-sorts.md` defines the sorts, noting for a misread whether the plan or design invited it,
and decide on each alone as its Deciding Alone section says — don't ask the developer. Keep every finding you don't fix
with its sort and a one-line reason for the report: you are sorting the work of the session that wrote the change, so
a drop the developer cannot see is where its bias slips back in.

Ask only about the findings Deciding Alone keeps for the developer, before the rounds. Put each in plain words, not
in the shape the checks report it in, with the options fix now, later or as-is. Act on the answer:

- **fix now** — fixed in the rounds below; the fixer gets the answer word for word.
- **later** — no change; it goes in the report's Deferred list.
- **as-is** — no change; record it with the developer's reason, so a later run does not raise it again.

With no such finding, don't stop: go on to step 4.

## 4. Fix in Rounds

You decide, a fixer edits: whoever decides and whoever fixes check each other, so edit no file of the change yourself.
A fixer is one fresh helper with the prompt in `references/fixer.md`; send one at a time, since two would edit the same
files. Hold back the report until the last fix is done.

**Test** below means: run the lint and test commands `bash ~/.claude/scripts/check-commands.sh <root>` prints yourself,
also when the fixer says it ran them; for a target it prints as `none`, follow its instruction line. A failure in code
no fix touched was there before the fixes: it goes to Deferred as `deferred, there before the fixes: <failure>`.

### The limit

A round is one pass of deciding, fixing, and looking again at what failed. Before the first one, set the most rounds
this run may take, from the change itself and not from its type of app:

- How hard is the result to predict without running it?
- How many parts must work together?
- What does one round cost?

One round is the default, three is usual for work that needs several looks, and five is the most you may set. Only the
developer's own yes, when you ask at the limit, takes a run past it.

### The rounds

While anything is to fix:

1. **Fix.** Send one fixer everything to fix: new findings, and those whose fix still fails, with what is still wrong. A
   finding it reports as `needs agreement` goes to Deferred as `deferred, needs agreement: <what it would change>`. A
   test it says looks wrong is a new finding; a pass condition it says looks wrong goes to Deferred for the developer.
2. **Test.** A finding whose fix breaks lint or tests still fails, as does one the fixer reports as `not fixed`.
3. **Look again.** For the other findings, send the checks that raised them, in parallel, with the texts for a round and
   the untracked files listed again. A finding is solved when its check says so, or when its scenario passes. When its fix
   broke something else, sort that breakage, but don't number it as a new finding: unless it is noise or a trade-off, the
   finding still fails, with the breakage as what is still wrong. A finding that no check raised — a Fail the developer
   reported, a test a fixer called wrong — is solved once its fix passes lint and tests.
4. **Decide.** Sort and decide on new findings as in step 3, but without asking: one that Deciding Alone keeps for the
   developer goes to Deferred as `deferred, needs agreement: <what it would change>`. To fix is now what still fails,
   plus the new findings decided as fix.
5. **Go on or stop.** Stop when nothing is left to fix, or when two rounds in a row solved no finding. At the limit:
   - A tried fix still fails, but this round solved a finding → ask the developer whether to go on, before anything is
     taken out. Say what works, what still fails and how many more rounds you recommend; a "yes" raises the limit by
     that many. While away mode is on, neither ask nor take your own recommendation: stop, and record it.
   - Anything else, or a "no" → stop.

### After the rounds

Do these in order, also when no round ran:

1. **Take out what failed.** When unsolved findings still have a fixer's edits in place, send one fixer those fixes to
   take out, then Test. Every unsolved finding goes to Deferred, unless it is there already as needing agreement, as
   `deferred, fix failed: <what is still wrong>`, with `; stays in with #<n>` when its fix could not be separated from
   one that works. A failure this causes is a finding for item 4.
2. **Last look.** When a fixer edited the change after a scenario's latest run, that result is out of date: send the run
   check once more with every such scenario and the texts for the last look. When a fix made one fail, its finding is
   unsolved again: take the fix out as in item 1. Don't look again after that.
3. **Review the unstaged work.** Invoke the `review-changes` skill with `<root> unstaged`: it covers the unstaged
   fixes, or the whole change when it was never staged. When it reports no changes, there is nothing to review.
4. **Small fixes.** Sort and decide on what items 1 to 3 found as in item 4 of the rounds; nothing found here opens a
   new round. Send one fixer the small ones, together with small findings no fixer has tried yet, then Test. Small means one
   edit in one place that changes nothing other code relies on. When a fix breaks lint or tests, take it out as in item
   1. Everything not small goes to Deferred.

Then list each fix that stayed in for the report's Fixes made, as the fixers' replies give it (`<what> — <why> — <cost
if wrong>`). Record them only in the report: leave the plan and the design as they are.

## 5. Report

Write the validation report in the shape `references/report.md` gives, carrying over the earlier report's as-is and
not-fixed findings, unticked Deferred items that this run did not fix, the fixes that still stand and the developer's
results that still hold, in the change folder, named as the Change folder section of
`~/.claude/shared/planning-context.md` says. Without a change folder, create one as that section says, named after the
goal.

The checks give you the evidence and findings; Risk and the Reading Order are yours to write. Read the change set's
diff for them: what a revert undoes, who else calls or reads what changed, and the one fact the change is safe
because of.

The Reading Order spends the developer's review on risk, not on every line. Under **Read**, list only the spots a
passing test does not make safe: a one-way change (a destructive migration, deleted data, a removed public interface,
anything sent outward), a change other repos, services or stored data depend on, a change to auth, a cross-service
contract or concurrency, and whatever Risk left unproven. Everything else goes under **Skim**, one line each with what
makes it safe. Doubt your own "reversible" most: a diff often hides that a change cannot be undone. When the
project's CLAUDE.md or rules list changes it always treats as one-way, every change that matches one is one-way.

Then reply in chat with only the verdict, the spots under Read, whatever failed, was blocked or stays deferred, each
open scenario with what to do and when it passes, and a link to the report; what is safe to skim stays in the report.
With a scenario open, say once that its result can be given in any session with `/validate <change folder> <result>`.
Add no next-step line, as the Next-step line section of `~/.claude/shared/planning-context.md` says.
