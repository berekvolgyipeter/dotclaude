# Validation Report Template

The shape of the validation report, read by the developer before the diff review. Keep exactly as shown: the Branch
line, the Verdict's opening words, the Rounds used line, the Evidence, Risk and Deferred headings, and each scenario
heading's `#### <scenario> — <result>` form.

<report-template>

# Validation — <goal in a few words>

**Branch:** `<branch>` · **Base:** `<diff base commit>` · **Date:** <YYYY-MM-DD>

## Verdict

<Goal reached | Goal partly reached | Goal not reached> — one or two sentences on why, naming any scenario that failed,
was blocked or is still open. At most "Goal partly reached" while an agreed scenario is open, blocked or failed.

**Rounds used:** <n> of <limit>, <why this limit> — <why they ended>

## Evidence

One block per scenario that ran, as the run check last reported it:

#### <scenario> — <Pass|Fail|Blocked>
**How real:** <real app | command line | script through the interface>
**Ran:** <command or steps, secrets and personal data `<redacted>`>
**Output:** <trimmed output, secrets and personal data `<redacted>`>

One block per scenario left to the developer, until they give its result:

#### <scenario> — Open
**Do:** <steps>
**Passes when:** <pass condition>

**Not run again after the last fix:** <scenarios, or "none">

## Risk

- **Reversible?** <reversible by reverting the commit | one-way, because …>
- **Who else it affects:** <other callers, users, teams, stored data — or "only this repo's own users of X">
- **Safe because:** <the one fact the change is safe because of> — <how far that was proven: a scenario, a test, a
  read of the code, or not proven>

## Reading Order

**Read**

1. `<path>:<line>` — ⚠ <why a passing test does not make this safe>

**Skim**

- `<path>` — <what it changed> — safe because <the test or scenario that covers it>

## Findings

Every actionable finding, with its outcome:

- #<n> <one line> — <fixed | deferred | deferred, fix failed: <what is still wrong> | deferred, fix failed: <what is
  still wrong>; stays in with #<n> | deferred, needs agreement: <what it would change> | deferred, there before the
  fixes: <failure> | not fixed: <reason> | as-is: <the developer's reason>>

Every finding dropped in sorting, with its reason:

- <one line> — <misread: … | trade-off: <what accepted it> | noise: …>

## Fixes made

Every fix that stands, this run's first, then those of earlier runs with the date of their run:

- #<n>: <what> — <why> — <cost if wrong>
- <YYYY-MM-DD> #<n>: <what> — <why> — <cost if wrong>

## Deferred

- [ ] <finding> — `<path>:<line> | <failing command>`
- [ ] The pass condition of <scenario> looks wrong — <why>

</report-template>

A result the developer gives turns its scenario's Open or Blocked block into a Pass or Fail block in the usual form, with "run by
the developer, <YYYY-MM-DD HH:MM>" as How real, the steps as Ran, and their own words as Output.

"Not run again after the last fix" names every agent scenario whose latest run came before a fixer's last edit, whether
that edit made a fix or took one out.

A fix carried over from an earlier report keeps its date; one that has none yet gets that report's Date. Leave out Fixes
made when no fix stands. Leave out Deferred when nothing was deferred. When nothing needs a careful read, replace the
Read list with "Nothing needs a careful read."
