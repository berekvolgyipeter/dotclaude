---
name: pr-summary
description: Write a brief, copyable PR or MR summary of a branch's changes against a target branch (the default branch unless one is named), with the evidence, risk and deferred items from the change's validation report when one exists. Use when the user asks for a PR summary, PR/MR description or merge request summary, or accepts validate's offer to write one. Pass on any line above its block unchanged.
model: haiku
context: fork
background: false
argument-hint: "[repo] [target-branch] [@change-folder]"
---

**Mode: PR.** Arguments: `$ARGUMENTS` — may name the repo to describe, a target (base) branch, and a change folder.

## Step 1: Find the Change Set

A token that starts with `@`, or is a path to a folder that is not a git repo root and lies under a `.claude/plans/`
directory or holds `design*.md`, `plan*.md` or `validation*.md` files, is the **change folder**; set it aside. Then read `~/.claude/shared/change-set.md`
and follow it with the remaining arguments.

## Step 2: Find the Validation Report

A validation report is named as the Change folder section of `~/.claude/shared/planning-context.md` says; the repo's
name is the basename of CHANGE_SET_ROOT. In a folder holding both forms, take the one with the repo's name.

- **With a change folder** — its report for the chosen repo; none in it → as **None found**.
- **Without one** — among the repo's validation reports in the folders under `<CHANGE_SET_ROOT>/.claude/plans/`, the
  reports whose `**Branch:**` line names CURRENT_BRANCH; take the report in the folder with the highest number prefix.
  A change spanning several repos keeps its folder outside them, so its report is found only when the change folder
  is passed.
- **None found** — leave out Evidence, Risk and Deferred.

Remember the report's `**Date:**` and its title, the H1 without `Validation — `: they tell the reader which change was
validated and when.

## Step 3: Write the Summary

Read the commits and each changed file's diff. From them, write what changed on this branch and why. From the
validation report, if any, take the scenario results, the Risk section and the unticked Deferred items
(`- [ ]`); ticked ones are done.

## Output Format

Reply with a single fenced markdown code block, opened and closed with four backticks so a diff quoted inside cannot
end it early — the user copies it with one click. When finding the change set stopped (a candidate list, "no changes",
or a request to name the base branch), reply with exactly that instead.

Only when a report was used, put one line above the block, for the developer, since a report can be out of date and
only they know:

- The block shows a Blocked scenario or a Deferred item — `From the validation of <date>, <report title>: before pasting, confirm that the <Blocked scenarios and/or Deferred items> are still open and that the risk resting on them still holds.`
- Otherwise — `From the validation of <date>, <report title>.`

Nothing else stands outside the block.

Use this format, leaving out sections as the rules below say:

````markdown
# [branch-name]

1-2 sentence overview of what changed and why.

## Area/feature

summary on what was done

## Area/feature

summary on what was done

## Evidence

- <scenario> — <Pass|Fail|Blocked> (<how real>)

Validated <date>: <report title>.

## Risk

<the report's Risk section, condensed to a few lines>

## Deferred

- [ ] <deferred finding>
````

<example>
From the validation of 2026-03-14, Google sign-in: before pasting, confirm that the Deferred items are still open and that the risk resting on them still holds.

````markdown
# feat/oauth-login

Adds Google sign-in next to password login, so users without a password can create an account.

## Login

New "Sign in with Google" button on the login page; the callback creates the account on first sign-in and links it
by email when one exists.

## Sessions

OAuth sessions use the existing session store and expire like password sessions.

## Evidence

- Sign in with a new Google account — Pass (real app)

Validated 2026-03-14: Google sign-in.

## Risk

Reversible by reverting the commit. Affects only login; linking by email is safe because Google returns verified
addresses — proven by a test.

## Deferred

- [ ] Show an error when Google sign-in is cancelled
````
</example>

## Rules

- Keep it very short — a quick glance should tell the reader what happened
- Use short `##` sections grouped by area/feature, focused on *what* and *why* — no file lists, no editorializing or
  suggested improvements
- Evidence, Risk and Deferred come only from a validation report: leave all three out when there is none, and leave out
  Deferred when it has no unticked item
- Name a file or folder only when it is among the changed or untracked files, or `git -C <root> ls-files -- <path>`
  prints at least one path (drop a `:line` suffix first). An error or no output means it is not part of the PR. This
  covers text taken from the report too: leave out only the path and the words that only lead into it
  ("as sketched in"), and keep the rest of the text
