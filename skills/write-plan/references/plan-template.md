# Plan Template

The shape of a plan saved in a change folder — one plan per repo.

Two rules govern the whole document:

- **Sections earn their place.** Keep a section only if this plan has real content for it. A section padded with placeholder prose is worse than an absent one. Every plan opens with TL;DR, Goal, Requirements, and Module Map — these are the floor; the rest appear when material.
- **No file paths, no stale code.** Paths and snippets rot fast. Three exceptions: the origin line below, the folders in Module Map and Output Structure (folders outlive files), and a snippet that pins a decision more precisely than prose can (a schema, type shape, state machine, or reducer). Inline such a snippet, trimmed to the decision-rich part.

Use the glossary's vocabulary throughout, and respect the ADRs in the area being touched.

When the plan builds on a design, it links the design docs for the goal, background and set-aside options instead of restating them, and carries what they don't: modules, code-level decisions, testable requirements, tests to mirror, and what the executor needs to start.

<plan-template>

**Origin:** <links to the design docs next to this plan — only when the plan builds on a design>

## TL;DR

A fast, human-first digest of the whole plan — written so a reader grasps it at a glance. Three or four tight bullets, leading with the outcome and dropping the jargon:

- **What** — what's being built, in one line.
- **Why** — the outcome it unlocks or the problem it kills.
- **How** — the shape of the approach, not the steps.
- **Scope/risk** — anything a reader must know up front (a big trade-off, a blast radius, a hard dependency). Include only when material.

## Goal

The problem and the solution in 1–3 lines, from the user's perspective. What does this let someone do that they couldn't before?

## Before You Start

Include when material. What the executor must know before writing code: constraints on rollout such as older clients that must keep working or a deploy order.

## Requirements

A short, numbered checklist of what must be true once the work ships — observable outcomes, not implementation steps. Keep each item testable and keep the list tight (cover the feature, don't enumerate every conceivable case).

1. <As an actor, I can …> / <The system does … when …>

## Module Map

The heart of the plan: the modules to build or modify, each described by its **interface** — everything a caller must know to use it (operations, key types, invariants, error modes, ordering). The interface is the test surface; design it before the implementation.

For each module:

- **Module** — its name, in domain-glossary vocabulary.
- **Responsibility** — what it owns, in one line: the decisions it makes and the knowledge they need.
- **Interface** — what callers depend on. Describe the contract, not the code.
- **Depth** — one line on the deletion test: if this module vanished, what complexity reappears across its callers? A deep module concentrates a lot behind a small interface. If a module is deliberately shallow, say why it still earns its seam.
- **Location** — the repo-relative folder it lives in, chosen so the module's pieces stay together.

## Output Structure

Include only when the plan creates new folders. A folder tree of the new layout, so a reader sees its shape before the per-module details. The tree shows the intended shape; the implementer may adjust it if the code reveals a better one, and records why.

## Key Decisions

The load-bearing choices that constrain implementation, each as `<decision>: <rationale>`. Include only what shapes the work: schema changes, API contracts, architectural decisions, a developer's clarification, a behavior the design left open, an existing pattern being mirrored. Respect documented ADRs; flag and justify any decision that reopens one. Link an ADR recorded for this change instead of restating it.

## Testing Strategy

Pick the modules to test by the Which modules get tests section of `~/.claude/skills/tdd/SKILL.md`. For each tested module, name the behaviors to verify *through its interface* — a good test reads like a specification and survives an internal refactor — what its tests miss, and the prior art: similar tests already in the codebase to mirror. Then list each untested module with its reason.

When a design decision is a structural rule (which module may depend on which, what is defined in one place), add an automated check for it, and say which real or deliberately introduced mistake proves it fails: a check never seen failing may check nothing. Add any other new lint check only when the design or the request calls for it, since it binds all later work.

## Deferred to Implementation

Include when material. What the plan can't answer until code runs — runtime behavior, the exact shape of a helper, whether a refactor turns out necessary — each with why it waits. Never settle one on paper to make the plan look complete.

## Out of Scope

Include when scope is contested or there are tempting non-goals worth pinning. What this plan deliberately does not do.

## Notes & Sources

Include when material. Research URLs and library gotchas (the *why*, not just the *what*).

## Execution Record

Left out when planning; written during execution. Each call made for the user as it happens — a deviation, a deferred item's answer, a skipped review finding, something considered and not built — as `<what> — <why> — <cost if wrong>`, then a closing `Complete` entry with the final test and lint results and whether the goal is reached.

</plan-template>
