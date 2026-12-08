## Finding Sorts

Every finding a reviewer, validator or checker reports gets exactly one sort before anyone acts on it; Deciding
Alone below says how to act on sorted findings without asking. The sorts:

- **misread** — the finder got the code, the goal, the plan, the design or their purpose wrong.
- **actionable** — true and worth acting on.
- **trade-off** — true, but already accepted: by the design, the plan, the conversation, an earlier as-is answer, or
  an earlier validation report that recorded it as not fixed. A finding against a settled decision is one. An entry in
  a plan's Execution Record accepts nothing: it is the author's note, not an agreement.
- **noise** — not a problem worth acting on: too small, or off the point.

### Deciding Alone

When you act on sorted findings without asking the developer:

- **actionable** — fix it with the smallest fix that removes the problem.
  Skip a fix that adds more complexity than the harm it removes.
- **misread**, **trade-off** and **noise** — no change.
- Record every finding you don't fix with its sort and a one-line reason.
- A fix that would change the goal, an agreed interface, a key decision or the scope is not yours to decide alone:
  ask the developer before making it.
