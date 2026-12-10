#!/usr/bin/env python3
"""Syncs and audits the reference repos listed in a skill's references/catalog.json.

Usage: skill_references.py {sync|sync-if-due|audit} /path/to/skill

Each catalog entry has `github` and an optional `sparse` list of non-cone sparse-checkout
patterns; without `sparse` the repo is checked out in full. Each repo is cloned into
`<owner>-<repo>`, lower case, under the skill's clones folder.

sync-if-due syncs only when the last full sync is older than the catalog or than
SYNC_MAX_AGE_DAYS, then prints one "<github>\t<clone folder>" line per repo.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import time
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

REFERENCES_ROOT = Path("~/.claude/skills-references").expanduser()
GITHUB_REPO_PATTERN = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
SYNC_MAX_AGE_DAYS = 30
SECONDS_PER_DAY = 86400


def git(dest: Path, *args: str) -> str:
    # quotePath=false keeps non-ASCII paths unescaped in ls-files/ls-tree output.
    return subprocess.run(
        ["git", "-C", str(dest), "-c", "core.quotePath=false", *args],
        check=True,
        capture_output=True,
        text=True,
    ).stdout


@dataclass(frozen=True)
class CatalogRepo:
    github: str
    clone_dir: Path
    sparse: tuple[str, ...]


def catalog_path(skill_dir: Path) -> Path:
    return skill_dir / "references" / "catalog.json"


def load_catalog(skill_dir: Path) -> list[CatalogRepo]:
    """Exits on a catalog where two repos would share one clone folder."""
    catalog = json.loads(catalog_path(skill_dir).read_text())
    clones_root = REFERENCES_ROOT / skill_dir.resolve().name
    repos = [parse_catalog_entry(entry, clones_root) for entry in catalog["repos"]]
    folder_counts = Counter(repo.clone_dir for repo in repos)
    shared_folders = sorted(str(folder) for folder, count in folder_counts.items() if count > 1)
    if shared_folders:
        sys.exit(f"catalog repos share the same clone folder: {', '.join(shared_folders)}")
    return repos


def parse_catalog_entry(entry: dict, clones_root: Path) -> CatalogRepo:
    """Exits on an entry that would clone from a malformed repo name."""
    github = entry["github"]
    if not GITHUB_REPO_PATTERN.fullmatch(github):
        sys.exit(f"catalog entry has a malformed github repo: {github!r}")
    clone_dir = clones_root / github.replace("/", "-").lower()
    return CatalogRepo(github=github, clone_dir=clone_dir, sparse=tuple(entry.get("sparse", ())))


def sync_repo(repo: CatalogRepo) -> None:
    dest = repo.clone_dir
    url = f"https://github.com/{repo.github}.git"

    if (dest / ".git").is_dir():
        # An empty index means an earlier first sync stopped before its checkout.
        needs_checkout = not git(dest, "ls-files").strip()
        print(f"{'Resuming' if needs_checkout else 'Updating'} {repo.github}...")
        # Keeps clones working after an upstream rename.
        git(dest, "remote", "set-url", "origin", url)
        if not needs_checkout:
            git(dest, "pull", "--quiet")
    else:
        needs_checkout = True
        print(f"Cloning {repo.github}...")
        dest.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            [
                "git",
                "clone",
                "--quiet",
                "--depth=1",
                "--filter=blob:none",
                "--no-checkout",
                url,
                str(dest),
            ],
            check=True,
            capture_output=True,
            text=True,
        )

    # Reapplied on every run so pattern changes in the catalog reach existing clones.
    if repo.sparse:
        git(dest, "sparse-checkout", "set", "--no-cone", *repo.sparse)
    else:
        git(dest, "sparse-checkout", "disable")

    # Checking out after the patterns are set fetches only the blobs they select.
    if needs_checkout:
        git(dest, "checkout", "--quiet")


def sync_repos(skill_dir: Path, repos: list[CatalogRepo]) -> list[str]:
    """Syncs every repo and stamps the sync when all succeed; returns the repos that failed."""
    failed = []
    for repo in repos:
        try:
            sync_repo(repo)
        except subprocess.CalledProcessError as e:
            failed.append(repo.github)
            print(f"FAILED {repo.github}: {e.stderr.strip()}", file=sys.stderr)
    if not failed:
        locate_sync_stamp(skill_dir).touch()
        print("Done — all reference repos are synced.")
    return failed


def sync(skill_dir: Path) -> None:
    failed = sync_repos(skill_dir, load_catalog(skill_dir))
    if failed:
        sys.exit(f"Sync failed for: {', '.join(failed)}")


def is_sync_due(skill_dir: Path) -> bool:
    stamp = locate_sync_stamp(skill_dir)
    if not stamp.exists():
        return True
    synced_at = stamp.stat().st_mtime
    is_stale = time.time() - synced_at > SYNC_MAX_AGE_DAYS * SECONDS_PER_DAY
    return is_stale or catalog_path(skill_dir).stat().st_mtime > synced_at


def sync_if_due(skill_dir: Path) -> None:
    repos = load_catalog(skill_dir)
    failed = []
    if is_sync_due(skill_dir):
        failed = sync_repos(skill_dir, repos)
    else:
        print("The reference clones are current.")
    for repo in repos:
        print(f"{repo.github}\t{repo.clone_dir}")
    if failed:
        sys.exit(f"Sync failed for: {', '.join(failed)}")


def locate_sync_stamp(skill_dir: Path) -> Path:
    """Touched after every fully successful sync; its mtime is the last sync time."""
    return REFERENCES_ROOT / f".{skill_dir.resolve().name}-synced"


def pattern_regex(core: str) -> re.Pattern:
    tokens = re.split(r"(\*\*/|\*\*|\*|\?)", core)
    # `**/` also matches zero directories, as in gitignore syntax.
    wildcards = {"**/": "(?:.*/)?", "**": ".*", "*": "[^/]*", "?": "[^/]"}
    return re.compile("".join(wildcards.get(t, re.escape(t)) for t in tokens))


def pattern_matches(pattern: str, paths: list[str]) -> bool:
    """True if the sparse-checkout pattern matches at least one path in the tree."""
    pattern = pattern.lstrip("!")
    dir_only = pattern.endswith("/")
    core = pattern.strip("/")
    anchored = pattern.startswith("/") or "/" in core
    regex = pattern_regex(core)
    for path in paths:
        parts = path.split("/")
        # A directory pattern matches a proper prefix only; a file pattern may match the full path.
        last = len(parts) - 1 if dir_only else len(parts)
        if anchored:
            candidates = ["/".join(parts[:i]) for i in range(1, last + 1)]
        else:
            candidates = parts[:last]
        if any(regex.fullmatch(c) for c in candidates):
            return True
    return False


def top_level(path: str) -> str:
    head, sep, _ = path.partition("/")
    return head + "/" if sep else head


def checkout_counts(dest: Path) -> tuple[Counter[str], Counter[str]]:
    """Files per top-level entry: (checked out, excluded by the sparse checkout)."""
    included: Counter[str] = Counter()
    excluded: Counter[str] = Counter()
    # `S` marks index entries hidden by the sparse checkout.
    for line in git(dest, "ls-files", "-t").splitlines():
        tag, path = line.split(" ", 1)
        (excluded if tag == "S" else included)[top_level(path)] += 1
    return included, excluded


def print_entries(dest: Path, previous: list[str] | None) -> list[str]:
    included, excluded = checkout_counts(dest)
    entries = sorted(set(included) | set(excluded))
    print("- top-level entries (checked out / excluded files):")
    for entry in entries:
        mark = " NEW" if previous is not None and entry not in previous else ""
        print(f"  - {entry} {included[entry]}/{excluded[entry]}{mark}")
    for entry in sorted(set(previous or []) - set(entries)):
        print(f"  - {entry} REMOVED upstream")
    return entries


def audit_repo(repo: CatalogRepo, previous: list[str] | None) -> list[str] | None:
    dest = repo.clone_dir
    print(f"\n## {repo.github}")
    print(f"- clone: {dest}")
    if not (dest / ".git").is_dir():
        print("- NOT CLONED — run sync first")
        return None

    print(f"- last upstream commit: {git(dest, 'log', '-1', '--format=%cs').strip()}")
    print(f"- checkout: {'sparse' if repo.sparse else 'FULL'}")
    if repo.sparse:
        paths = git(dest, "ls-tree", "-r", "--name-only", "HEAD").splitlines()
        for pattern in repo.sparse:
            if not pattern_matches(pattern, paths):
                print(f"- STALE pattern (matches nothing): {pattern}")
    return print_entries(dest, previous)


def print_orphans(skill: str, repos: list[CatalogRepo]) -> None:
    skill_root = REFERENCES_ROOT / skill
    if not skill_root.is_dir():
        return
    known = {r.clone_dir for r in repos}
    for clone in sorted(skill_root.iterdir()):
        if clone not in known:
            print(f"\nORPHAN clone not in catalog: {clone}")


def audit(skill_dir: Path) -> None:
    skill = skill_dir.resolve().name
    snapshot_path = REFERENCES_ROOT / ".audit" / f"{skill}.json"
    snapshot = json.loads(snapshot_path.read_text()) if snapshot_path.exists() else {}

    print(f"# Reference audit — {skill}")
    if not snapshot:
        print("(no previous audit — NEW/REMOVED markers start from the next run)")

    repos = load_catalog(skill_dir)
    new_snapshot = {}
    for repo in repos:
        previous = snapshot.get(repo.github)
        try:
            entries = audit_repo(repo, previous)
        except subprocess.CalledProcessError as e:
            print(f"- FAILED: {e.stderr.strip()}")
            # Keeping the old entries stops the next audit from marking everything NEW.
            entries = previous
        if entries is not None:
            new_snapshot[repo.github] = entries
    print_orphans(skill, repos)

    snapshot_path.parent.mkdir(parents=True, exist_ok=True)
    # Written via rename so an interrupted audit never leaves a corrupt snapshot.
    tmp_path = snapshot_path.with_suffix(".tmp")
    tmp_path.write_text(json.dumps(new_snapshot, indent=2))
    tmp_path.replace(snapshot_path)


if __name__ == "__main__":
    commands = {"sync": sync, "sync-if-due": sync_if_due, "audit": audit}
    if len(sys.argv) != 3 or sys.argv[1] not in commands:
        sys.exit(__doc__)
    commands[sys.argv[1]](Path(sys.argv[2]).expanduser())
