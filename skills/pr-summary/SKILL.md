---
name: pr-summary
description: Write a brief, copyable PR or MR summary of a branch's changes against a target branch (the default branch unless one is named), with the risks from the validation reports of the branch's changes when there are any. Use when the user asks for a PR summary, PR/MR description or merge request summary. Pass on any line above its block unchanged.
model: sonnet
context: fork
background: false
argument-hint: "[repo] [target-branch] [@change-folder...]"
---

**Mode: PR.** Arguments: `$ARGUMENTS` — may name the repo to describe, a target (base) branch, and one or more change
folders.

## Step 1: Find the Change Set

A token that starts with `@`, or is a path to a folder that is not a git repo root and lies under a `.claude/plans/`
directory or holds `design*.md`, `plan*.md` or `validation*.md` files, is a **change folder**; set each aside. Then read `~/.claude/shared/change-set.md`
and follow it with the remaining arguments.

## Step 2: Find the Validation Reports

A validation report is named as the Change folder section of `~/.claude/shared/planning-context.md` says; the repo's
name is the basename of CHANGE_SET_ROOT. In a folder holding both forms, take the one with the repo's name.

- **With change folders** — the report in each for the chosen repo; a folder without one adds nothing.
- **Without one** — every report for the chosen repo in the folders under `<CHANGE_SET_ROOT>/.claude/plans/` whose
  `**Branch:**` line names CURRENT_BRANCH.
- **None found** — leave out Risk.

Order the reports by their folder's number prefix, lowest first. From each, read only its title (the H1 without
`Validation — `), its `**Date:**` and its Risk section.

## Step 3: Write the Summary

Read the commits and each changed file's diff. From them, write what changed on this branch and why.

## Output Format

Reply with a single fenced markdown code block, opened and closed with four backticks so a diff quoted inside cannot
end it early — the user copies it with one click. When finding the change set stopped (a candidate list, "no changes",
or a request to name the base branch), reply with exactly that instead.

Only when a report was used, put one line above the block, for the developer, since a report can be out of date and
only they know. It starts with the reports used:

- One report — `From the validation of <date>, <report title>`
- Several — `From the validations of <n> changes, <earliest date> to <latest date>`

It ends `: before pasting, confirm that the risk still holds.`

Nothing else stands outside the block.

Use this format, leaving out sections as the rules below say:

````markdown
# [branch-name]

1-2 sentence overview of what changed and why.

## Area/feature

summary on what was done

## Area/feature

summary on what was done

## Risk

<the reports' Risk sections merged into a few lines, worst first: anything one-way, then the widest reach>
````

<example>
From the validations of 2 changes, 2026-03-12 to 2026-03-14: before pasting, confirm that the risk still holds.

````markdown
# feat/oauth-login

Adds Google sign-in next to password login, so users without a password can create an account.

## Login

New "Sign in with Google" button on the login page; the callback creates the account on first sign-in and links it
by email when one exists.

## Sessions

OAuth sessions use the existing session store and expire like password sessions.

## Risk

Reversible by reverting the commits. Affects every login; linking by email trusts that Google returns only verified
addresses.
````
</example>

## Rules

- Keep it very short — a quick glance should tell the reader what happened
- Use short `##` sections grouped by area/feature, focused on *what* and *why* — no file lists, no editorializing or
  suggested improvements
- The block holds only what the change does and its risks — it is read by the MR's reviewers, not by the developer:
  - No test status: nothing on what was or was not tested, run by hand or is still to test, and no scenario verdicts —
    that is the MR's current status, not part of the change. A new test that is part of the diff is a
    change like any other and may be named.
  - Nothing the CI already shows: no "tests pass", "lint is clean", "the build succeeds".
  - No local-only context: no design, plan, decision or test-part numbers ("design 1", "hand tests parts 1–3"), no
    validation reports, and nothing about the developer's own machine or setup ("the Mac's Docker").
- Risk comes only from validation reports and is left out when there is none. Keep each risk as what the change could
  break and how far it reaches; drop the report's words on whether a test or a run covered it
- Name a file or folder only when it is among the changed or untracked files, or `git -C <root> ls-files -- <path>`
  prints at least one path (drop a `:line` suffix first). An error or no output means it is not part of the PR. This
  covers text taken from the report too: leave out only the path and the words that only lead into it
  ("as sketched in"), and keep the rest of the text. Leave out, too, any mention of a file or folder that is not
  part of the PR, by name or in words ("the git-ignored plans folder"), and of what happened to it
