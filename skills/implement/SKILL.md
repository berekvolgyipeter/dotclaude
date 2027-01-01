---
name: implement
description: Implement a plan, a change settled in the conversation, or a short instruction test-first — load the context, sequence the work, build via the tdd red-green loop, test, and have it reviewed. Use for a change that warrants a review; for a single behavior or bug, use tdd.
argument-hint: "[@plan-file | @change-folder | instruction]"
hooks:
  Stop:
    - hooks:
        - type: command
          command: "bash $HOME/.claude/hooks/away.sh check implement"
          timeout: 60
---

# Implement

Build the change below in code.

<request>
$ARGUMENTS
</request>

Read `~/.claude/shared/meet-the-user.md` and follow it whenever you ask the user something or report to them.

While away mode is on, follow `~/.claude/shared/away-mode.md`.

## 1. Pick the Input

Use the first that applies:

1. **A plan** — a plan file, or a change folder holding one, named in the request. When the folder holds one plan per repo, build only the one the request names; if it names none, ask which before anything else, since nothing can start without it. Work inside that plan's repo: test, lint and review all run there. Follow its Requirements and Module Map, and whichever of Before You Start, Output Structure, Key Decisions, Testing Strategy, Deferred to Implementation and Out of Scope it includes. Its interfaces (Module Map) and tests (Testing Strategy) are the plan's own choices: build to them without asking the user to confirm them. When the plan's Execution Record has entries but no `Complete` entry, an earlier run was cut short: read the record and the uncommitted changes, work out what is already built, and continue from there rather than starting over.
2. **The conversation** — a change discussed and settled in this session. Build from it; don't re-interview the user for what you already have.
3. **The request alone** — a short instruction.

If there is no input at all, ask what to build and stop.

Size a bare instruction before building: scan the area it touches, then pick its route. Whether behavior changes decides it, not the file count.

- **Trivial** — no behavior change (a typo, a rename, config that changes no behavior). Build it directly without asking anything, run step 5, stage everything (`git -C <root> add -A`), and report as in step 7; skip the todo list, `tdd` and the review.
- **Large** — cross-cutting, architectural decisions, or touching auth, payments or migrations. Recommend planning it with `write-plan` first, at the end of step 2; if the user chooses to plan, stop there.
- **Anything between** — go on as below.

Name the goal — what the user wants to be true once the work ships. Take it from the plan's Goal section or the conversation. It helps you build sensibly and judge the review's findings; give no verdict on whether it is reached.

## 2. Load

- If the plan has an Origin line, read the design docs it links — they hold the goal and what was set aside.
- Read `~/.claude/shared/planning-context.md` and follow its Glossary and ADRs and Rules sections.
- Explore the codebase: the modules and interfaces the change touches — a plan names each module's folder but no file paths, so map it onto the real files — and the existing tests and patterns to mirror, starting with the prior art a plan names.
- Fetch the documentation URLs a plan references, and research further if the context is still not enough to start.

Before building, ask the user at most:

- for a large instruction, whether to plan it first;
- the goal, confirmed in one line, when it comes from a bare instruction or the conversation left it vague.

When neither a plan nor the conversation picked the tests, pick them by `~/.claude/shared/test-picks.md`.

## 3. Sequence

ULTRATHINK about dependencies and order:

- Order the modules so each builds on what it depends on — no backtracking. Where the dependencies leave a choice, take the riskiest work first, so a wrong assumption surfaces before much is built on it.
- For each seam to test, list the behaviors to drive out, smallest first.
- Create a TodoWrite list: one item per behavior at a tested seam, one per change for the rest.

## 4. Build

Invoke the `tdd` skill and drive each seam to test through its red-green loop, one behavior at a time. Build the rest directly. Throughout, mirror the existing tests and patterns rather than inventing new ones, and run the type checker and the test files you touched regularly; the full suite runs in step 5. A module that appears mid-build gets its tests by `~/.claude/shared/test-picks.md` too.

**Scope.** Build only what was asked. Add a guard, retry, fallback, option or abstraction that neither the plan nor the request names only when leaving it out lets real harm through, or when adding it later would be expensive — stored data or its format, a public interface, money, security. Record each one you weigh and leave out as considered, not built. When you replace code whose callers are all in this repo, update the callers and delete the old version rather than keeping it as a wrapper.

**Side effects.** Before marking a todo complete, trace what the change touches beyond its own files: callbacks, middleware, observers and hooks up to two levels out, and any other entry point that already exposes the changed behavior. Read the code, not the docs. What worked through those paths must still work, so run or update the tests that cover them. When no test goes through the real chain rather than mocks, add one by the same rule. A change that touches none of them passes at once.

**Stuck.** When two fixes for the same failing check have not worked, stop patching: name the assumption both relied on and check it. If a third fails too, size the way out as a mismatch, below, and try it once; if there is no way out or it fails, stop and report the failed check.

**Mismatch.** When the code contradicts the plan or the settled input, size the mismatch:

- **Large** — the Deciding Alone section of `~/.claude/shared/finding-sorts.md` says to ask first. Stop and ask the user before going on.
- **Small** — any other, also one that changes an interface or a Key Decision of the plan. Adapt, and record it as a deviation.

**Record.** Record each call you make for the user the moment you make it — a deviation, the answer to a deferred item, a skipped review finding, a module left untested, something considered and not built — as `<what> — <why> — <cost if wrong>`: in the plan's Execution Record when there is a plan, otherwise in a list you give when the user asks. Record an answer the user gives during the build too, marked as theirs. With a plan, writing it straight away also keeps the record if the session is cut short.

## 5. Test and Lint

- Get the commands with `bash ~/.claude/scripts/check-commands.sh <repo root>`: a `lint:` and a `test:` line, each with the command to run or `none`; for `none`, follow that target's instruction line.
- Run the full test suite with the `test` command. Fix failures by fixing code, never by weakening or deleting tests.
- Run the linter with the `lint` command, and fix every error.
- Re-run until both pass clean.
- A failure that also happens without your change is pre-existing: record it and leave it alone. Check it at the base in a separate worktree, or by confirming it touches nothing you changed — never stash, reset or switch branches, since the uncommitted work is the user's to review.
- When the project has neither a test runner nor a linter, record that.

## 6. Review

Review at most twice, so the review cannot loop.

1. **Stage.** Once lint and tests pass, stage everything: `git -C <root> add -A`. The review's fixes then stay unstaged until item 6, so item 5 can review them alone.
2. **Review.** Invoke the `review-changes` skill with the repo's root — it reviews all uncommitted work against the last commit — and wait for its findings; it runs in the background.
3. **Sort and decide.** Judge each finding against the goal, the plan, the design and the conversation, sort it as `~/.claude/shared/finding-sorts.md` defines the sorts, and decide alone as its Deciding Alone section says — don't ask the user. A fix that section says to ask about first is a large mismatch: stop and ask, as in step 4.
4. **Recheck.** When item 3 fixed something, rerun Test and Lint (step 5).
5. **Review the fixes** — only when item 3 fixed something. Invoke `review-changes` with `<root> unstaged`, sort and decide as in item 3, and rerun Test and Lint (step 5) after any fix; don't review again.
6. **Stage the fixes:** `git -C <root> add -A`.

## 7. Check and Report

- Check the work against the plan, or without one against what the conversation settled or the request asks: every requirement is built, and nothing out of scope crept in.
- Confirm every module the change touches has tests for the behaviors that matter, or its reason in writing.
- Confirm each item the plan deferred to implementation got an answer.
- With a plan, close its Execution Record with a `Complete` entry: the final test and lint results, and any requirement not built.
- Report to the user that the change is built. Beyond that, name only a requirement not built, a failed test, a module left untested and why, a real problem left unfixed, and a step only they can do; the other recorded calls stay in the record: say in one line where it is, or that you keep the list for when they ask. End the report with the next-step line, as the Next-step line section of `~/.claude/shared/planning-context.md` says, without explaining it.
