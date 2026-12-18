# Report Format

A retro's report, written into `~/.claude/retros/` and read by the developer and by the design session that designs
the fixes.

`<YYYY-MM-DD>-<scope>.md`, where scope is `task`, `session`, `change` or `full`; when that file exists, add `-2`,
`-3`… before `.md`. Write it for a glance: plain words, no file-internal jargon in the TL;DR. Quote only the
developer's own short phrases from their feedback and questions — never a whole message, pasted text or anything that
looks like a secret — and paraphrase everything else.

<report-template>

# Retro — <scope in words> — <YYYY-MM-DD>

**Scope:** <scope> · **Window:** <start ISO time, or "every retained session"> to now · **Sessions up to:** <ISO time
the sessions were looked up>
**Read:** <n> sessions · **Signals:** <n> prompts, <n> denials, <n> hook rejections, <n> failures, <n> sandbox blocks,
<n> interrupts (per session: <averages, same order>)

## TL;DR

Three lines: how the sessions went for the developer, the worst agreed problem — or the worst away problem when it is
worse — and how many problems were agreed, rejected and not gone through, and how many away problems were reported.

## Away runs

- <change folder, or "session <id>, no change"> — <stages seen, in order> — last: <how it ended> — away
  reader's verdicts: too strict <n>, too loose <n>

## Problems

### 1. <the problem, in a few words> — [away ]<high | medium | low>

**Their words:** <the developer's short phrases, quoted> — feedback only; friction has **Cost:** <what it cost, added
up across sessions> instead
**Decision:** <the choice the session made alone> — away decision problems only
**Verdict:** <too strict | too loose> — the away reader's, away decision problems only
**Instead:** <what it could have done> — away decision problems only
**What happened:** <paraphrased>
**The record shows:** <what the agent answered or did that disproves the problem>
**Cause:** <the owner — the skill, agent, rule, setting or Claude Code itself — then why it fails at its job, as today's
text and the saved instructions show it; when the owner is Claude Code, that the harness cannot change it, only work
with it; end with "Not proven: <what is missing>" when the evidence does not fully prove it>
**Tried before:** <what an earlier fix tried, when, and that it did not work; or a commit that deliberately removed
text a fix would put back>
**Sessions:** <session ids and times>
**Developer's correction:** <what the developer corrected when agreeing>

## Rejected

- <the problem, in a few words> — <the developer's reason>

## Not gone through

- #<n> <the problem, in a few words> — [away ]<high | medium | low>

## Dropped

- <one line> — <below the bar | cause already gone | rejected in an earlier report and not seen since>

/design-change <this report's path>

</report-template>

Write **Away runs** only when away sessions were read, one line per run. Its counts are the away reader's verdicts on
the run's decision problems. Away problems go straight under Problems, as the away reader judged them, never under
Not gone through or Rejected. Mark an away problem `away` before its criticality, and give an away decision problem its
**Decision**, **Verdict** and **Instead**.

Write **Window** only for a full scope. Write **The record shows** only for a problem the session record disproves,
**Tried before** only when the history shows one, and **Developer's correction** only when they made one. Leave out
Rejected, Not gone through or Dropped when it has nothing. "Below the bar" applies to friction only. Each problem keeps
the number it got at ranking, in Problems, Not gone through and chat alike; never renumber. When the retro kept no
problems at all — none agreed, rejected, not gone through or reported as away problems — write "No problems found."
under Problems; otherwise Problems holds only the away problems until one is agreed. Leave out the last line when no
problem is listed under Problems or Not gone through. A full retro whose window holds no sessions writes the header
lines, with `Read: 0 sessions` and no Signals, and "No sessions in the window." in place of the sections.
