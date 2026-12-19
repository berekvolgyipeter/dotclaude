---
name: write-plan
description: Write an implementation plan from a change folder's design, the current conversation, or a short prompt, and save it in its change folder, one plan per repo. Use when a design, a settled conversation or a clear feature request is ready to become a plan for how the change is built; not for designing a change (design-change) or building one (implement).
argument-hint: "[feature description | @change-folder]"
effort: max
model: opus
hooks:
  Stop:
    - hooks:
        - type: command
          command: "bash $HOME/.claude/hooks/away.sh check write-plan"
          timeout: 60
---

# Write Plan

Turn the input below into an implementation plan: how the change is built in code.

<request>
$ARGUMENTS
</request>

Read `~/.claude/shared/meet-the-user.md` and follow it whenever you ask the user something or report to them.

While away mode is on, follow `~/.claude/shared/away-mode.md`.

## Step 1 — Pick the Input

Use the first that applies:

1. **A change folder with a design** — design docs plus evidence files, named in the request or written in this conversation. The design docs are the settled design: goals, background, decisions and what was set aside. The evidence file holds code facts to re-check, not settled fact.
2. **The conversation** — a design discussed and settled in this session. Synthesize it; don't re-interview the user for details you already have.
3. **The request alone** — a short, possibly vague feature description. Research the rest yourself.

If there is no input at all, ask what to plan and stop.

Plan one repo at a time. When the change spans several repos, plan only the repo the request names, or ask which one first, and work from that repo's design doc and evidence file.

Whatever the input, name its goal — what the user wants to be true once the work ships. Take it from the design docs' Goal section or the conversation; for a bare request, draft it and confirm it in Step 3. The plan is judged against it.

## Step 2 — Research

- Read `~/.claude/shared/planning-context.md` and follow its Glossary and ADRs and Rules sections.
- Explore the area the change targets: similar features and patterns, the modules you'll build or modify, the conventions to follow, and the test patterns already in use.
- With a design, re-check against the code every evidence fact the plan will rely on. The evidence is written mid-design; leave out any fact a later decision overtook. Re-prove a fact about what happens when something runs — what a setting, permission or code path actually allows or does — by running a harmless version of it, not by reading it; one that cannot be run safely is unproven.
- When the change involves an external library or unfamiliar API, use WebSearch and Context7 for documentation, examples and pitfalls, and note the URLs. Skip this for changes confined to existing internal code.
- Note what research cannot answer — e.g. product intent — for Step 3 rather than asking now.

## Step 3 — Design

ULTRATHINK about the design, in the vocabulary and by the principles of the clean-architecture guide, `~/.claude/shared/codebase-design.md`. Sketch the modules to build or modify, each with its responsibility, looking actively for deep modules — a lot of behaviour behind a small interface that rarely changes. Apply the deletion test to each: if deleting it would make complexity reappear across its callers, it earns its keep; if complexity just vanishes, it was a pass-through. Name seams in the glossary's language and don't re-litigate ADRs. Decide where each module lives: keep what changes together in one folder (locality) — a layout that scatters a module makes every later change harder. Follow the repo's existing folder layout where it already does this; where it doesn't (a flat folder of many files, or one concept split across folders by type), give the new module its own folder rather than adding to the problem, and leave the existing files where they are.

When no design came first, or the plan adds or reshapes modules beyond the design (whose own modules already had their architecture review), invoke the `improve-codebase-architecture` skill in scoped mode on the sketch, and fold its findings into the module split.

Then settle what is still open. How the change is built is yours to decide: the module split, the patterns to mirror, the order of work, and the tests, picked by the Which modules get tests section of `~/.claude/skills/tdd/SKILL.md`. Don't ask the user to confirm any of it; record the important choices in the plan.

What the change does is the user's to decide. Ask about it only in these cases, with everything you need to ask in one single message:

- **With design docs** — ask only when the design can't reach its goal as written (a decision that turns out impossible to build included), contradicts itself, or leaves open a behavior where a wrong guess is costly to undo: stored data, a public interface, money, security, deletion. Write the user's answer into the design doc, so it stays the one record of what was agreed. Decide any other open behavior by the design's goal and record it in the plan. When you find a better way than a design decision that works, keep the decision and report the idea in Step 6.
- **Without design docs**, even when the conversation settled the change — ask at most once, only about an unclear goal, scope or behavior. Always confirm a goal you drafted yourself.

While away mode is on, a recommended answer you take goes into the plan and the decided-while-away list, not into the design doc: only the user can change what was agreed.

## Step 4 — Write

Write the plan using the template in [plan-template.md](references/plan-template.md), folding the research into it: the real patterns you found go in Module Map, code-level reasons in Key Decisions, the tested modules with their behaviors, the untested ones with their reasons — and which modules warrant integration-style tests, and why — in Testing Strategy.

With a design, follow the template's rule for plans that build on one.

## Step 5 — Self-Review

Check the draft and fix every issue in place before saving:

1. **Goal** — the plan reaches the goal from the design or the conversation, not only the literal request.
2. **Coverage** — every requirement maps to a module or decision, and every module in the Module Map is tested or listed as untested with its reason.
3. **Layout** — each module's location keeps its pieces together, following the repo's existing layout where that layout does; new folders appear in Output Structure.
4. **Architecture** — the clean-architecture guide's questions, asked of each module in the Module Map, turn up nothing left to fix.
5. **Consistency** — TL;DR, Goal, Requirements, Module Map and Testing Strategy agree; the modules can be built in order without backtracking; nothing strays into Out of Scope.
6. **References exist** — every module, test, pattern and URL the plan names exists; verify with `grep`/`find`/Read.
7. **Rules** — nothing contradicts a rule, glossary term or ADR loaded in Step 2.
8. **No speculation** — no feature, abstraction, flag or fallback the requirements don't need, and no error path that hides a failure behind a default or empty result.
9. **Honest unknowns** — nothing only running code can answer is presented as settled; it sits in Deferred to Implementation.
10. **No repetition** — nothing restates the design docs.

## Step 6 — Save

Save the plan with the Write tool, under the plan's file name from the Change folder section of `~/.claude/shared/planning-context.md`, in the change folder of the design it builds on, or else in a new change folder named as that section says.

Report the saved path and, so the user can correct them before the build starts, whichever of these the plan has:

- each open behavior you decided;
- each better idea you found and did not follow;
- each module left untested, with its reason;
- any other choice that is costly to undo.

End the reply with the next-step line, as the Next-step line section of `~/.claude/shared/planning-context.md` says.
