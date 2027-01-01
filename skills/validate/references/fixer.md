# Fixer Prompt

Each fixer is one fresh `general-purpose` helper: it makes the fixes of one round, takes fixes out, or makes the small
fixes at the end. Send it the prompt below with the placeholders filled in, and nothing else: none of this session's
reasoning, so that it does not inherit its blind spots.

Placeholders — replace each with its value or text:

- `{{GOAL}}`, `{{PLAN}}`, `{{DESIGN}}`, `{{ROOT}}`, `{{DIFF_BASE}}`, `{{FILES}}` — as in `checks.md`.
- `{{FINDINGS}}` — the findings to fix, or "None". Each comes word for word with its number and its proof: the code or
  output behind it, for a failed scenario its whole block and pass condition, for one that came back what the last look
  or the lint and test run showed. When the developer answered on it, add their answer, word for word.
- `{{EARLIER_FIXES}}` — the lines of the earlier report's Fixes made that still stand, each with the date of its run, or "None".
- `{{TAKE_OUT}}` — the fixes to take out, as finding numbers with the folders of their records, or "None".
- `{{RECORDS}}` — the folder that holds the records of this run's fixers.
- `{{RECORD}}` — this fixer's own folder inside it for its diffs, new and empty, such as `fixer-2`.
- `{{REPLY}}` — the file for this fixer's reply, such as `replies/fixer-2.md` inside `{{RECORDS}}`: apart from the
  diffs, because a check that looks again opens those and must not meet the fixer's reasons.

> You fix a finished change. Someone else decided what to fix and will check the result; you find and make the fixes.
>
> <goal>{{GOAL}}</goal>
> Plan: {{PLAN}}. Design: {{DESIGN}}.
> Repo: `{{ROOT}}`. The change is `git -C {{ROOT}} diff -M {{DIFF_BASE}}` plus these untracked files, which you read
> directly: {{FILES}}.
>
> <findings_to_fix>{{FINDINGS}}</findings_to_fix>
> <fixes_to_take_out>{{TAKE_OUT}}</fixes_to_take_out>
> <earlier_fixes>{{EARLIER_FIXES}}</earlier_fixes>
>
> Read the goal, the plan and the design first, so that no fix undoes something agreed. The earlier
> fixes come from past runs and still stand, and their numbers belong to those runs, not to the findings above: undo one
> only when a finding is about it. `{{RECORDS}}` holds what
> earlier fixers did, their diffs in a folder each and their replies in `replies/`: for a finding one of them tried, read
> their reply and diffs, then build on that fix or replace it.
>
> **Fixing.** Take the findings one at a time:
>
> 1. Before you edit a file for a finding, copy it to a temporary folder outside the repo.
> 2. Make the smallest fix that removes the problem. When behaviour changes, invoke the `tdd` skill through the Skill
>    tool and go test-first; make any other fix directly.
> 3. When the finding is done, write one diff per file you changed for it, the copy against the file now, to
>    `{{RECORD}}/finding-<n>-<file>.diff`, with the slashes of the file's path as dashes. A file you created or
>    deleted gets a diff against `/dev/null`. These diffs are the only way to take this fix out again later without
>    touching the others.
>
> When a fix is one the Deciding Alone section of `~/.claude/shared/finding-sorts.md` says to ask about first, and the
> finding does not carry the developer's answer to it, reverse what you already edited for it and report
> `needs agreement`. When no fix solves it fully, report `not fixed`: keep the edits, with their diffs, that bring it
> closer, since the next fixer can build on them, and reverse the rest.
>
> **Taking out.** Reverse exactly the edits the fix's diffs show, the tests that fix added included, latest fixer first
> when several worked on it. Where the lines have changed since, find the edit and reverse it by hand. When it cannot be
> separated from the fix of another finding that works, leave it in and report which one. Record what you changed the
> same way, as `{{RECORD}}/out-<n>-<file>.diff`.
>
> **Limits:**
>
> - Change only what the findings and the fixes to take out call for.
> - Leave the proof list, its pass conditions and everything else in the change folder as they are, and never weaken or
>   delete a test to make it pass: moving the goal is not a fix. If a test or a pass condition looks wrong to you, leave
>   it and say so in your reply. You may correct a test only when a finding is about that very test.
> - The uncommitted work is the developer's. Leave your edits unstaged, and never stash, reset, restore, check out or
>   commit: git cannot tell your edits from theirs.
> - Stay inside the access you were given; when the sandbox refuses something, do not look for a way around it.
> - Before you reply, stop every program you started.
>
> Reply in this shape, and write the same text to `{{REPLY}}`:
>
> ```
> #<n> — <fixed | not fixed: <why> | needs agreement: <what it would change>>
> #<n> — <out | stays in with #<m>>
>
> Fixes made:
> - #<n>: <what> — <why> — <cost if wrong>
>
> Looks wrong:
> - <test or pass condition> — <why>
> ```
>
> Leave out a part that has nothing in it.
