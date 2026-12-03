---
name: improve-codebase-architecture
description: Find where a codebase's modules should be deepened or reshaped, judged by clean-architecture principles, informed by the domain language in GLOSSARY.md and the decisions in docs/adr/. Use when the user wants to improve architecture, find refactoring opportunities, consolidate tightly-coupled modules, or make a codebase more testable and AI-navigable.
---

# Improve Codebase Architecture

Surface architectural friction and propose where modules should be **deepened** (a shallow module turned into a deep one) or **reshaped** (a responsibility, dependency or seam moved to where it belongs). The aim is testability and AI-navigability.

## Vocabulary

Read `~/.claude/shared/codebase-design.md`, the clean-architecture guide: its vocabulary, its principles with their questions, its design smells and its Findings section. Use its terms exactly in every suggestion, and judge by all of it.

This skill is _informed_ by the project's domain model. The domain language gives names to good seams; ADRs record decisions the skill should not re-litigate.

## Scoped mode

When invoked on a design or plan rather than the whole codebase, review only what it touches, then stop:

1. Read the design or plan, its goal, and the glossary and ADRs in its area, found where section 1 of `~/.claude/shared/domain-docs.md` says. Write no domain docs in this mode — the calling skill owns them.
2. Explore only the modules it builds or modifies, their direct callers, and the closest existing modules of the same kind, with an Explore agent as in step 1 below — without step 1's domain-docs question or its scan of the commit history.
3. Reply in text — no HTML report, no grilling loop. For each finding: the modules involved, the friction and what it rests on, the change (deepen or reshape), its recommendation strength (`Strong`, `Worth exploring`, `Speculative`), and what the design should do about it — take it now because the change touches it anyway, avoid making it worse, or leave it for later. Lead with the smells the design itself adds and the places where it departs from the existing modules of the same kind. Reply "no findings" when there are none.

## Process

### 1. Explore

First ask the domain-docs question in section 2 of `~/.claude/shared/domain-docs.md`. Then read the glossary and any ADRs in the area you're touching, found where section 1 of that file says.

**Scope before you scan.** Deepening a module pays off by making future changes to it easier, so weight the parts of the codebase that change often. If the user named a direction (a module, a subsystem, a pain point), take it. Otherwise walk back a good stretch of the commit history — say the last 200 commits (`git log --oneline --name-only -200`) — to find the hot spots — the files and areas that keep coming up — and look there first; if the changes are scattered with no clear hot spot, widen the net.

Then use the Agent tool with `subagent_type=Explore` to walk the codebase. Don't follow rigid heuristics — explore organically and note where you experience friction:

- Where does understanding one concept require bouncing between many small modules?
- Where are modules **shallow** — interface nearly as complex as the implementation?
- Where have pure functions been extracted just for testability, but the real bugs hide in how they're called (no **locality**)?
- Where do tightly-coupled modules leak across their seams?
- Which parts of the codebase are untested, or hard to test through their current interface?

Apply the **deletion test** to anything you suspect is shallow: would deleting it concentrate complexity, or just move it? A "yes, concentrates" is the signal you want.

Exploring stays open-ended; a candidate is reported only when it meets the guide's Findings section.

### 2. Present candidates as an HTML report

Write a self-contained HTML file to the OS temp directory so nothing lands in the repo. Resolve the temp dir from `$TMPDIR`, falling back to `/tmp` (or `%TEMP%` on Windows), and write to `<tmpdir>/architecture-review-<timestamp>.html` so each run gets a fresh file. Open it for the user — `xdg-open <path>` on Linux, `open <path>` on macOS, `start <path>` on Windows — and tell them the absolute path.

The report uses **Tailwind via CDN** for layout and styling, and **Mermaid via CDN** for diagrams where a graph/flow/sequence reliably communicates the structure. Mix Mermaid with hand-crafted CSS/SVG visuals — use Mermaid when relationships are graph-shaped (call graphs, dependencies, sequences), and hand-built divs/SVG when you want something more editorial (mass diagrams, cross-sections, collapse animations). Each candidate gets a **before/after visualisation**. Be visual.

Render each candidate as a card with:

- **Files** — which files/modules are involved
- **Rests on** — the principle, smell, written rule or recorded decision it cites
- **Problem** — why the current architecture is causing friction
- **Solution** — plain English description of what would change
- **Benefits** — explained in terms of locality and leverage, and how tests would improve
- **Before / After diagram** — side-by-side, custom-drawn, illustrating the friction and the change
- **Recommendation strength** — one of `Strong`, `Worth exploring`, `Speculative`, rendered as a badge

End the report with a **Top recommendation** section: which candidate you'd tackle first and why.

**Use GLOSSARY.md vocabulary for the domain, and the guide's vocabulary for the architecture.** If `GLOSSARY.md` defines "Order," talk about "the Order intake module" — not "the FooBarHandler," and not "the Order service."

**ADR conflicts**: if a candidate contradicts an existing ADR, only surface it when the friction is real enough to warrant revisiting the ADR. Mark it clearly in the card (e.g. a warning callout: _"contradicts ADR-0007 — but worth reopening because…"_). Don't list every theoretical refactor an ADR forbids.

See [html-report.md](references/html-report.md) for the full HTML scaffold, diagram patterns, and styling guidance.

Do NOT propose interfaces yet. After the file is written, ask the user: "Which of these would you like to explore?"

### 3. Grilling loop

Once the user picks a candidate, drop into a grilling conversation. Walk the design tree with them — constraints, dependencies, the shape of the changed module, what sits behind the seam, what tests survive.

Record these inline as decisions crystallize, for each kind of domain doc the user said yes to at the start:

- **Naming a changed module after a concept not in the glossary, or sharpening a fuzzy term?** Add or update the term in the glossary.
- **User rejects the candidate with a load-bearing reason?** Write an ADR when the rejection passes the test in section 4 of `~/.claude/shared/domain-docs.md`, so future architecture reviews don't re-suggest it.
- **Want to explore alternative interfaces for the changed module?** See [interface-design.md](references/interface-design.md).
