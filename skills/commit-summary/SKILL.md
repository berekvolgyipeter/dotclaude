---
name: commit-summary
description: Summarize the uncommitted changes for the developer before they commit — a plain-language summary, a tree of the changed files, and a suggested commit message. Use only when the user asks for a commit message or a summary of their uncommitted changes before committing.
model: haiku
context: fork
background: false
argument-hint: "[repo]"
---

**Mode: delta.** Arguments: `$ARGUMENTS` — may name the repo to describe.

The reader is the developer about to commit, possibly on a phone and without the repo open: they have seen neither the
diff nor the session that made it.

## Step 1: Find the Change Set

Read `~/.claude/shared/change-set.md` and follow it with the arguments.

## Step 2: Read the Changes

Start with the changed and untracked files from the overview, and `git -C <root> diff --stat HEAD` for their size.
Read each changed file's diff and each untracked file, enough to say what it does and why. Note the change type, the
area it touches, and whether it breaks an interface. Run `git -C <root> log --oneline -20` for the style of the repo's
commit messages.

## Step 3: Write the Summary

- **Summary** — bullet points, one per topic the change touches: what changed there and why, in words a newcomer
  understands. Group related edits into one bullet; no file names.
- **Files** — a tree of the changed and untracked files only, rooted at the repo, each file with a `←` note of a few
  words on what changed in it. Mark added and untracked files `(new)`, deleted `(deleted)` and renamed `(from <old path>)`.
- **Commit message** — the subject line only, as the Commit Messages section of the general rules says, with no body:
  the summary bullets already explain the change.

## Output

Reply with exactly these three parts, in this order, and nothing else — the two blocks are separate so each copies in
one click. The one exception: if finding the change set stopped with a list or a "no changes" note, reply with that
instead.

1. The summary bullets, outside any code block.
2. The files tree, in its own fenced code block.
3. The commit message, in another fenced code block of its own.

<example>
- **Sign-in** — users can now sign in with their Google account instead of only a password.
- **Settings** — the account page shows which sign-in methods are linked.

```
shop-app/
└── src/
    ├── auth/
    │   ├── google.ts ← Google sign-in flow (new)
    │   └── routes.ts ← adds the Google callback route
    └── settings/
        └── account-page.tsx ← lists linked sign-in methods
```

```
feat(auth): add google sign-in
```
</example>

This skill only suggests a message; leave staging and committing to the user.
