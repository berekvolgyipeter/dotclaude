## Find the Change Set

Work on exactly one change set: the changes in one git repo or worktree. The working directory may be a repo, a worktree, or a folder whose direct children are repos, so find the candidates yourself — never assume the working directory is the repo.

### 1. Collect candidates

- The working directory's git root: `git rev-parse --show-toplevel` (skip if not in a repo).
- Each direct child of the working directory that is a git repo (has a `.git` file or directory).

Deduplicate by path.

### 2. Read the arguments

Split the arguments into tokens:

- A token matching a candidate's path or directory name → the **repo** to use.
- In PR mode, a token naming a branch that exists on origin (`git -C <root> rev-parse --verify --quiet origin/<token>`) → the **base** branch.
- All remaining text → the **focus hint** (only callers that use one).

### 3. Keep candidates with changes

- **Delta mode:** `git -C <root> status --porcelain` is non-empty.
- **PR mode:** the root is on a branch with commits ahead of its base: `git -C <root> rev-list --count origin/<base>..HEAD` is above 0. The base is the one from the arguments, else the root's default branch (see Default Branch). If neither exists, stop and ask the user to name the base branch.
- **Unstaged mode:** `git -C <root> status --porcelain` shows a line whose second column is not a space — an unstaged edit, or `??` for an untracked file.
- **Merge mode:** a merge is in progress (`git -C <root> rev-parse -q --verify MERGE_HEAD` succeeds), or the last commit is a merge of two sides (`git -C <root> rev-list --parents -n1 HEAD` prints exactly three ids).

### 4. Pick one

- If the arguments name a candidate, use it.
- Otherwise, one candidate left → use it.
- Several → stop. Reply only with a numbered list of their paths (and branch), and ask the user to re-run with the path or name of the one they want.
- None → say there are no changes to work on (in merge mode: no merge to review), and stop.

### 5. Gather the overview

Address the chosen root with `git -C <root>`; never `cd`.

- **CHANGE_SET_ROOT** — the chosen root path.
- **CURRENT_BRANCH** — `git -C <root> branch --show-current`.
- **DIFF_BASE**:
  - Delta mode: `HEAD`.
  - PR mode: `git -C <root> merge-base HEAD origin/<base>`.
  - Unstaged mode: empty — the working tree is compared against the index, so staged work is left out. Every command that names `<DIFF_BASE>` works with its place left blank, and a file's old content, `git -C <root> show <DIFF_BASE>:<file>`, is then its staged version.
  - Merge mode: git's automatic merge of the two sides, before anyone touched it, so the diff shows only what a person changed by hand — conflict resolutions and other edits, uncommitted ones included. It is a tree, not a commit; every command that names `<DIFF_BASE>` works with it the same way.
    - Merge in progress: `AUTO_MERGE`, if `git -C <root> rev-parse -q --verify AUTO_MERGE` succeeds. Otherwise stop and say git kept no record of the automatic merge, as for a merge with a non-default strategy or of three or more sides.
    - Merge committed: the first line `git -C <root> merge-tree --write-tree HEAD^1 HEAD^2` prints. Exit 0 (clean) and exit 1 (conflicts) are both success; on any other exit, stop and say the rebuild failed, with git's error.
- **Changed files** — `git -C <root> diff --name-status -M <DIFF_BASE>`, so each file's status (added, modified, deleted, renamed) is known. In PR mode this compares the working tree, so uncommitted edits are included — the change set covers what the commits will contain once they are made.
- **Untracked files** — `git -C <root> ls-files --others --exclude-standard`.
- **Commits** (PR mode) — `git -C <root> log --oneline <DIFF_BASE>..HEAD`.

Read per-file diffs on demand with `git -C <root> diff -M <DIFF_BASE> -- <file>`; read untracked files directly. A deleted file has no current content — its diff is all there is.

## Default Branch

A repo's default branch is origin's HEAD branch (`git -C <root> symbolic-ref --short refs/remotes/origin/HEAD`, minus `origin/`), else whichever of `main` and `master` exists on origin (`git -C <root> rev-parse --verify --quiet origin/<name>`), else none. The caller decides what none means.
