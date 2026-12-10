# Validation Report Template

The shape of the validation report, read by the developer before the diff review. Keep exactly as shown: the Branch
line, the Verdict's opening words, the Evidence, Risk and Deferred headings, and each scenario heading's
`#### <scenario> — <result>` form.

<report-template>

# Validation — <goal in a few words>

**Branch:** `<branch>` · **Base:** `<diff base commit>` · **Date:** <YYYY-MM-DD>

## Verdict

<Goal reached | Goal partly reached | Goal not reached> — one or two sentences on why, naming any scenario that failed
or was blocked.

## Evidence

One block per scenario, as the run check reported it:

#### <scenario> — <Pass|Fail|Blocked>
**How real:** <real app | command line | script through the interface>
**Ran:** <command or steps, secrets and personal data `<redacted>`>
**Output:** <trimmed output, secrets and personal data `<redacted>`>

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

- #<n> <one line> — <fixed | deferred | deferred, fix failed: <what is still wrong> | deferred, needs agreement: <what
  it would change> | deferred, there before the fixes: <failure> | not fixed: <reason> | as-is: <the developer's
  reason>>

Every finding dropped in sorting, with its reason:

- <one line> — <misread: … | trade-off: <what accepted it> | noise: …>

## Deferred

- [ ] <finding> — `<path>:<line> | <failing command>`

</report-template>

Leave out Deferred when nothing was deferred. When nothing needs a careful read, replace the Read list with
"Nothing needs a careful read."
