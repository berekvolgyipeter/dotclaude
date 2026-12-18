#!/usr/bin/env python3
"""Finds Claude Code session transcripts for a scope, writes compact outlines of them, counts their friction, lists the
files edited in the current turn and writes the instructions their agents were given.

Usage:
  sessions.py find --session ID | --root DIR --branch NAME | --folder DIR | --since ISO_TIME
      one "<id>\t<start time>\t<start folder>\t<transcript>\t<mark>" line per session, oldest first, the mark
      normal, away or background-away
  sessions.py outline --out DIR [--view full|human|harness|away] TRANSCRIPT...
      one "<outline path>\t<size in bytes>" line per transcript, in the view shared/session-outline.md describes
  sessions.py signals TRANSCRIPT...
      a tab-separated header, one row per session (its subagents included), then total and average rows
  sessions.py turn-edits TRANSCRIPT
      one path per line: the files the session's own agent changed with Edit, Write or NotebookEdit since the turn
      started
  sessions.py instructions --out DIR [--agent ID] TRANSCRIPT
      one "<file path>\t<size in bytes>" line per source of what Claude Code put in front of the session's agent, or
      the subagent's with --agent, besides the conversation: the built-in instructions, the tools and each kind of
      attachment, each distinct text headed by when it was first seen

Runs on Python 3.9+ with the standard library only.
"""

from __future__ import annotations

import argparse
import json
import sys
from collections import Counter
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum
from pathlib import Path

from transcript import (
    AWAY_VIEW_MAX_TOOL_INPUT_CHARS,
    EDITING_TOOLS,
    MAX_TOOL_INPUT_CHARS,
    HookMessageKind,
    InstructionVersion,
    LineKind,
    OutlineLine,
    SessionOutliner,
    Signal,
    count_signals,
    custom_title,
    edited_paths,
    hook_message,
    human_text,
    read_entries,
    read_instructions,
    single_line,
    slash_command_args,
    turn_edited_paths,
)

MIN_HUMAN_MESSAGES = 2
# The away hook (hooks/away.sh) writes the note and names the sessions it starts; keep these in step with it.
AWAY_NOTE_EVENT = "UserPromptSubmit"
AWAY_NOTE_TEXT = "Away mode is on"
AWAY_NAME_PREFIX = "Away:"
MAX_BACKGROUND_HUMAN_MESSAGES = 1
HUMAN_VIEW_TOOLS = ("Skill", "Agent", *EDITING_TOOLS)


class SessionReaderError(Exception):
    pass


class SessionNotFoundError(SessionReaderError):
    pass


class SubagentNotFoundError(SessionReaderError):
    pass


class NoInstructionsError(SessionReaderError):
    pass


class OutlineView(str, Enum):
    """Which outline lines a reader gets: all of them, the human side, the harness side, or all of them with the
    hooks' messages and longer tool inputs."""

    FULL = "full"
    HUMAN = "human"
    HARNESS = "harness"
    AWAY = "away"

    def keeps(self, line: OutlineLine) -> bool:
        if line.kind is LineKind.HOOK:
            return self is OutlineView.AWAY
        if self is OutlineView.HUMAN:
            is_human_side = line.kind in (LineKind.HUMAN, LineKind.REPLY, LineKind.INTERRUPTED, LineKind.REJECTED)
            return is_human_side or line.tool_name in HUMAN_VIEW_TOOLS
        return self in (OutlineView.FULL, OutlineView.AWAY) or line.kind is not LineKind.REPLY

    @property
    def keeps_subagents(self) -> bool:
        return self is not OutlineView.HUMAN

    @property
    def max_tool_input_chars(self) -> int:
        return AWAY_VIEW_MAX_TOOL_INPUT_CHARS if self is OutlineView.AWAY else MAX_TOOL_INPUT_CHARS


class SessionMark(str, Enum):
    """Whether away mode was ever on in a session, and whether away mode started it with nobody typing in it since."""

    NORMAL = "normal"
    AWAY = "away"
    BACKGROUND_AWAY = "background-away"


@dataclass
class Session:
    """One top-level session: its transcript, its entries and its subagents' entries."""

    transcript: Path
    entries: list[dict]
    subagent_entries: list[dict]

    @classmethod
    def load(cls, transcript: Path) -> Session:
        subagent_entries = [entry for path in subagent_transcripts(transcript) for entry in read_entries(path)]
        return cls(transcript=transcript, entries=read_entries(transcript), subagent_entries=subagent_entries)

    @property
    def start(self) -> str:
        return next((str(entry["timestamp"]) for entry in self.entries if entry.get("timestamp")), "")

    @property
    def start_folder(self) -> str:
        return next((str(entry["cwd"]) for entry in self.entries if entry.get("cwd")), "")

    def has_worked_in(self, root: str, branch: str) -> bool:
        return any(
            entry.get("gitBranch") == branch and is_under(str(entry.get("cwd", "")), root) for entry in self.entries
        )

    def has_edited_under(self, folder: str) -> bool:
        return any(is_under(path, folder) for path in edited_paths(self.entries + self.subagent_entries))

    def has_command_naming(self, folder: str) -> bool:
        """Whether a typed slash command names the folder or a path in it, relative to its own working folder."""
        return any(
            is_under(str(Path(str(entry.get("cwd", ""))) / token.removeprefix("@")), folder)
            for entry in self.entries
            for token in (slash_command_args(entry) or "").split()
        )

    def has_activity_after(self, cutoff: datetime) -> bool:
        return any(parse_time(str(entry["timestamp"])) > cutoff for entry in self.entries if entry.get("timestamp"))

    @property
    def human_message_count(self) -> int:
        return sum(1 for entry in self.entries if human_text(entry) is not None)

    @property
    def is_trivial(self) -> bool:
        return self.human_message_count < MIN_HUMAN_MESSAGES

    @property
    def has_away_note(self) -> bool:
        """Whether away mode's own note came with a prompt; text that only quotes the note never counts."""
        messages = (hook_message(entry) for entry in self.entries)
        return any(
            message is not None
            and message.kind is HookMessageKind.CONTEXT
            and message.event == AWAY_NOTE_EVENT
            and AWAY_NOTE_TEXT in message.text
            for message in messages
        )

    @property
    def mark(self) -> SessionMark:
        if not self.has_away_note:
            return SessionMark.NORMAL
        is_background = custom_title(self.entries).startswith(AWAY_NAME_PREFIX)
        if is_background and self.human_message_count <= MAX_BACKGROUND_HUMAN_MESSAGES:
            return SessionMark.BACKGROUND_AWAY
        return SessionMark.AWAY


def subagent_transcripts(transcript: Path) -> list[Path]:
    return sorted((transcript.parent / transcript.stem / "subagents").glob("agent-*.jsonl"))


def describe_subagent(subagent: Path) -> str:
    metadata_path = subagent.with_name(f"{subagent.stem}.meta.json")
    metadata = json.loads(metadata_path.read_text()) if metadata_path.exists() else {}
    agent_id = subagent.stem.removeprefix("agent-")
    description = single_line(metadata.get("description", ""))
    return f"## Subagent {agent_id}: {description} ({single_line(metadata.get('agentType', 'unknown type'))})"


def outline_lines(transcript: Path, view: OutlineView) -> list[str]:
    outliner = SessionOutliner(max_tool_input_chars=view.max_tool_input_chars)
    return [line.text for line in outliner.outline(read_entries(transcript)) if view.keeps(line)]


def indent_subagent_line(text: str) -> str:
    return "\n".join(f"  {part}" for part in text.split("\n"))


def outline_session(transcript: Path, view: OutlineView) -> list[str]:
    lines = outline_lines(transcript, view)
    if not view.keeps_subagents:
        return lines
    for subagent in subagent_transcripts(transcript):
        lines += ["", describe_subagent(subagent)]
        lines += [indent_subagent_line(text) for text in outline_lines(subagent, view)]
    return lines


def write_outlines(transcripts: list[Path], out_dir: Path, view: OutlineView) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    for transcript in transcripts:
        outline_path = out_dir / f"{transcript.stem}.md"
        outline_path.write_text("\n".join(outline_session(transcript, view)) + "\n")
        print(f"{outline_path}\t{outline_path.stat().st_size}")


def format_instruction_versions(versions: list[InstructionVersion]) -> str:
    """Each text headed by when it was first seen; texts first seen together share one heading."""
    parts = []
    last_first_seen: str | None = None
    for version in versions:
        if version.first_seen != last_first_seen:
            parts.append(f"# First seen {version.first_seen}\n")
            last_first_seen = version.first_seen
        parts.append(f"{version.text}\n")
    return "\n".join(parts)


def agent_transcript(transcript: Path, agent_id: str | None) -> Path:
    """The session's own transcript, or with an agent id that subagent's."""
    if agent_id is None:
        return transcript
    subagent = next((path for path in subagent_transcripts(transcript) if path.stem == f"agent-{agent_id}"), None)
    if subagent is None:
        raise SubagentNotFoundError(f"no subagent with id {agent_id} in session {transcript.stem}")
    return subagent


def write_instructions(transcript: Path, out_dir: Path, agent_id: str | None) -> None:
    agent_log = agent_transcript(transcript, agent_id)
    instructions = read_instructions(read_entries(agent_log))
    if not instructions:
        raise NoInstructionsError(f"no saved instructions in {agent_log}")
    out_dir.mkdir(parents=True, exist_ok=True)
    for source, versions in instructions.items():
        instructions_path = out_dir / f"{source}.md"
        instructions_path.write_text(format_instruction_versions(versions))
        print(f"{instructions_path}\t{instructions_path.stat().st_size}")


def count_session_signals(transcript: Path) -> Counter[Signal]:
    """The session's signals, its subagents' included."""
    counts: Counter[Signal] = Counter()
    for path in [transcript, *subagent_transcripts(transcript)]:
        counts.update(count_signals(read_entries(path)))
    return counts


def print_signals(transcripts: list[Path]) -> None:
    print("\t".join(["session", *(signal.value for signal in Signal)]))
    total: Counter[Signal] = Counter()
    for transcript in transcripts:
        counts = count_session_signals(transcript)
        total.update(counts)
        print("\t".join([transcript.stem, *(str(counts[signal]) for signal in Signal)]))
    print("\t".join(["total", *(str(total[signal]) for signal in Signal)]))
    print("\t".join(["average", *(f"{total[signal] / len(transcripts):.1f}" for signal in Signal)]))


def print_turn_edits(transcript: Path) -> None:
    for path in turn_edited_paths(read_entries(transcript)):
        print(path)


def session_transcripts() -> list[Path]:
    return sorted((Path.home() / ".claude" / "projects").glob("*/*.jsonl"))


def load_sessions() -> list[Session]:
    sessions = [Session.load(transcript) for transcript in session_transcripts()]
    return sorted(sessions, key=lambda session: session.start)


def is_under(path: str, root: str) -> bool:
    # Resolving folds `..` segments and symlinks, such as `~/.claude/` links into the repo they point at.
    if not Path(path).is_absolute():
        return False
    resolved_path, resolved_root = Path(path).resolve(), Path(root).resolve()
    return resolved_path.is_relative_to(resolved_root)


def parse_time(text: str) -> datetime:
    moment = datetime.fromisoformat(text.replace("Z", "+00:00"))
    return moment if moment.tzinfo else moment.replace(tzinfo=timezone.utc)


def find_sessions_by_id(session_id: str) -> list[Session]:
    matches = [Session.load(transcript) for transcript in session_transcripts() if transcript.stem == session_id]
    if not matches:
        raise SessionNotFoundError(f"no session with id {session_id}")
    return matches


def find_task_sessions(root: str, branch: str) -> list[Session]:
    return [
        session
        for session in load_sessions()
        if session.has_worked_in(root, branch)
        or (not is_under(session.start_folder, root) and session.has_edited_under(root))
    ]


def find_change_sessions(folder: str) -> list[Session]:
    return [
        session for session in load_sessions() if session.has_edited_under(folder) or session.has_command_naming(folder)
    ]


def find_recent_sessions(cutoff: datetime) -> list[Session]:
    recent_transcripts = [transcript for transcript in session_transcripts() if last_written(transcript) > cutoff]
    sessions = sorted(
        (Session.load(transcript) for transcript in recent_transcripts), key=lambda session: session.start
    )
    return [
        session
        for session in sessions
        if session.has_activity_after(cutoff) and (session.mark is not SessionMark.NORMAL or not session.is_trivial)
    ]


def last_written(transcript: Path) -> datetime:
    """When the session or one of its subagents last wrote to disk — an upper bound on its last activity."""
    newest_write_time = max(path.stat().st_mtime for path in [transcript, *subagent_transcripts(transcript)])
    return datetime.fromtimestamp(newest_write_time, tz=timezone.utc)


def non_empty_text(value: str) -> str:
    if not value.strip():
        raise argparse.ArgumentTypeError("must not be empty")
    return value


def absolute_path(value: str) -> str:
    return str(Path(non_empty_text(value)).expanduser().absolute())


def print_sessions(sessions: list[Session]) -> None:
    for session in sessions:
        fields = [session.transcript.stem, session.start, session.start_folder, str(session.transcript), session.mark]
        print("\t".join(fields))


def parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    commands = parser.add_subparsers(dest="command", required=True)
    find_parser = commands.add_parser("find")
    scope = find_parser.add_mutually_exclusive_group(required=True)
    scope.add_argument("--session", type=non_empty_text)
    scope.add_argument("--root", type=absolute_path)
    scope.add_argument("--folder", type=absolute_path)
    scope.add_argument("--since", type=parse_time)
    find_parser.add_argument("--branch", type=non_empty_text)
    outline_parser = commands.add_parser("outline")
    outline_parser.add_argument("--out", type=Path, required=True)
    outline_parser.add_argument(
        "--view",
        type=OutlineView,
        choices=list(OutlineView),
        default=OutlineView.FULL,
        metavar="{full,human,harness,away}",
    )
    outline_parser.add_argument("transcripts", type=Path, nargs="+")
    signals_parser = commands.add_parser("signals")
    signals_parser.add_argument("transcripts", type=Path, nargs="+")
    turn_edits_parser = commands.add_parser("turn-edits")
    turn_edits_parser.add_argument("transcript", type=Path)
    instructions_parser = commands.add_parser("instructions")
    instructions_parser.add_argument("--out", type=Path, required=True)
    instructions_parser.add_argument("--agent", type=non_empty_text)
    instructions_parser.add_argument("transcript", type=Path)
    arguments = parser.parse_args()
    if arguments.command == "find" and (arguments.root is None) != (arguments.branch is None):
        find_parser.error("--root and --branch go together")
    return arguments


def find_sessions(arguments: argparse.Namespace) -> list[Session]:
    if arguments.session is not None:
        return find_sessions_by_id(arguments.session)
    if arguments.folder is not None:
        return find_change_sessions(arguments.folder)
    if arguments.since is not None:
        return find_recent_sessions(arguments.since)
    return find_task_sessions(arguments.root, arguments.branch)


def main() -> int:
    arguments = parse_arguments()
    try:
        if arguments.command == "find":
            print_sessions(find_sessions(arguments))
        elif arguments.command == "outline":
            write_outlines(arguments.transcripts, arguments.out, arguments.view)
        elif arguments.command == "instructions":
            write_instructions(arguments.transcript, arguments.out, arguments.agent)
        elif arguments.command == "turn-edits":
            print_turn_edits(arguments.transcript)
        else:
            print_signals(arguments.transcripts)
    except SessionReaderError as error:
        print(f"sessions.py: {error}", file=sys.stderr)
        return 1
    except OSError as error:
        where = f" {error.filename}:" if error.filename else ""
        print(f"sessions.py:{where} {error.strerror or error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
