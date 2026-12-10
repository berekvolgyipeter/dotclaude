---
name: review-changes
description: Line-by-line code review of a change set — uncommitted changes against the last commit, only the unstaged work (`unstaged`), a branch against its base (`pr [base]`), or the hand edits of the latest merge against git's automatic merge (`merge`; a request to review a merge or its conflicts means this mode) — run in the background by independent reviewers, one per focus (correctness, the user's coding rules and the repo's own instructions, and security and tests when the change calls for them), at a depth sized to the change, with findings checked against the repo's glossary and ADRs afterwards; a small change gets a single reviewer. It reports findings for the caller to judge and fixes nothing. Use for every code review the user asks for, or when a workflow skill calls it; never review with a generic agent and a hand-written prompt instead. A multi-agent review is too costly to start unprompted.
argument-hint: "[repo] [pr [base] | unstaged | merge] [depth:lite|standard|full] [focus]"
allowed-tools:
  - Agent
---

# Review Changes

<arguments>
$ARGUMENTS
</arguments>

Dispatch one `general-purpose` subagent in the background with exactly this prompt, and add nothing about this
session's work — the reviewer must judge the code independently, and anything you add anchors it to your reasoning:

> Arguments: `<the arguments above, verbatim>`. Read `~/.claude/skills/review-changes/references/review-protocol.md`
> and follow it exactly: find the change set, then review it. Your final reply is the review output it specifies.

Then say the review is running and stop; continue with whatever the user asks meanwhile.

When the review arrives, relay it as is — the findings in the shape
`~/.claude/skills/review-changes/references/finding.md` defines, a list of candidates, no changes, a request to name
the base branch, no merge to review, a merge stop with its reason, or a passed review.
