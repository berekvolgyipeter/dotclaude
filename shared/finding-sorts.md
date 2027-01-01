## Finding Sorts

Every finding a reviewer, validator or checker reports gets exactly one sort before anyone acts on it; Deciding
Alone below says how to act on sorted findings without asking. The sorts:

- **misread** — the finder got the code, the goal, the plan, the design or their purpose wrong.
- **actionable** — true and worth acting on.
- **trade-off** — true, but already accepted, as What Counts as Accepted below says.
- **noise** — not a problem worth acting on: too small, or off the point.

### What Counts as Accepted

- **The developer's own answer on that point** — given in this conversation, as an as-is in an earlier validation
  report, or recorded as theirs in the plan's Key Decisions or Execution Record. One taken for them while away mode was
  on is not theirs.
- **A settled decision of the design, the plan or the conversation** — a finding against one is accepted. A flaw of
  module shape, one that rests on the clean-architecture guide (`~/.claude/shared/codebase-design.md`), is accepted only
  where that decision names it as a cost: a decision that does not mention the flaw may have missed it. A plan's
  departure from its design counts as settled only when it is recorded as the developer's.
- **An earlier validation report** that recorded the finding as not fixed or, in a later validate run only, still lists
  it as an unticked Deferred item.

Nothing else accepts a finding by itself. Any other entry in a plan's Execution Record, and a fix listed in an earlier
validation report, is its author's note, not an agreement. A departure it explains is a trade-off only when the reason
holds against the code and Deciding Alone does not keep it for the developer.

### Deciding Alone

When you act on sorted findings without asking the developer:

- **actionable** — fix it with the smallest fix that removes the problem.
  Skip a fix that adds more complexity than the harm it removes.
- **misread**, **trade-off** and **noise** — no change.
- Record every finding you don't fix with its sort and a one-line reason.
- A fix, or a departure from the plan, that changes something the developer decides — the list under "What the
  Developer Decides" in `~/.claude/rules/general.md` — is not yours to make alone: ask first.
