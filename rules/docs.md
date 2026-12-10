---
paths:
  - "**/*.md"
---

# Documentation Rules

Best practices for writing and maintaining project documentation.

## Core Principles

Documentation should be **timeless and high-level**, focusing on architecture and patterns rather than implementation details.

1. **No Code Examples in Architecture Docs** - Architecture docs describe a project's structure, component relationships, and data flow. Code changes frequently, making embedded examples outdated.
   - ✅ GOOD: "The file handler calls `prepare_output_directory()` before writing"
   - ❌ BAD: Including the full function implementation in `CLAUDE.md`
   - **Exception**: Best-practice and guideline docs (e.g., rule files, style guides) — generalized code examples ARE allowed and encouraged to illustrate patterns and conventions
   - **Exception**: Operational docs (READMEs, setup/install/usage guides) — runnable shell commands and CLI invocations ARE allowed. A setup/run command is stable operational guidance, not a volatile implementation detail like a source reference with a line number

2. **Avoid Volatile Details** - Magic numbers and specifics that frequently change
   - ✅ GOOD: "OpenAI Vision API"
   - ❌ BAD: "OpenAI GPT-5-mini Vision API" or "10 scrapers" or "version 3.2.1"
   - **Examples of volatile details**: Model names, file counts, version numbers, specific URLs
   - **Exception**: Plan documents — volatile details ARE allowed because these are point-in-time artifacts, not living documentation
   - **Rationale**: These change frequently, breaking documentation accuracy

3. **Current State Only** - When what a document describes changes, rewrite it to how things are now; never append the story of the change. Record status only at the scale of the work: a large task does not list its trivial steps
   - ✅ GOOD: "Exports run nightly"
   - ❌ BAD: "Exports used to run hourly; this was changed, and they now run nightly"
   - **Exception**: Records kept as history (changelogs, ADRs, a plan's Execution Record) — appending what changed IS their purpose

**Remember**: Outdated documentation is worse than no documentation. Keep docs high-level, architectural, and resistant to code changes.
