"""Reads one Claude Code transcript's entries: the outline lines they make, how each tool call was decided, the friction
signals they hold, the files they edited, and the instructions Claude Code put in front of the agent.

Two kinds of user entry are kept apart: a human message is what the human typed, a message queued mid-turn included;
a turn start is any non-meta user entry that is not only tool results — a typed prompt or a slash command, say — and
never a queued message, which arrives as an attachment.

Runs on Python 3.9+ with the standard library only.
"""

from __future__ import annotations

import json
import re
from collections import Counter
from dataclasses import dataclass, field
from enum import Enum
from pathlib import Path

KEY_INPUT_FIELDS = ("command", "file_path", "notebook_path", "pattern", "skill", "url", "query")
MAX_HUMAN_CHARS = 4000
MAX_REPLY_CHARS = 2000
MAX_TOOL_INPUT_CHARS = 200
AWAY_VIEW_MAX_TOOL_INPUT_CHARS = 4000
MAX_FAILURE_CHARS = 300
EDITING_TOOLS = ("Edit", "Write", "NotebookEdit")
USER_ENTRY = "user"
ASSISTANT_ENTRY = "assistant"
ATTACHMENT_ENTRY = "attachment"
QUEUED_COMMAND_ATTACHMENT = "queued_command"
PROMPT_SNAPSHOT_ATTACHMENT = "prompt_snapshot"
REQUEST_SHAPE_ENTRY = "api-request-shape"
DYNAMIC_BOUNDARY_MARKER = "__SYSTEM_PROMPT_DYNAMIC_BOUNDARY__"
SYSTEM_PROMPT_SOURCE = "system-prompt"
TOOLS_SOURCE = "tools"
CONVERSATION_ATTACHMENTS = (
    QUEUED_COMMAND_ATTACHMENT,
    "file",
    "edited_text_file",
    "compact_file_reference",
    "already_read_file",
    "directory",
)
# Left out of the instructions output: they hold the user's email and organization id.
PERSONAL_ATTACHMENTS = ("session_context", "credential_org")
INTERRUPTION_PREFIX = "[Request interrupted by user"
HUMAN_ORIGIN = "human"
TEXT_BLOCK = "text"
TOOL_USE_BLOCK = "tool_use"
TOOL_RESULT_BLOCK = "tool_result"
UNKNOWN_TOOL_LABEL = "unknown tool"
ACCEPT_VERDICT = "accept"
REJECT_VERDICT = "reject"
HOOK_SOURCE = "hook"
CONFIG_SOURCE = "config"
RULE_REASON = "rule"
ROUTINE_PERMISSION = (CONFIG_SOURCE, ACCEPT_VERDICT)
USER_REJECT_SOURCE = "user_reject"
USER_PERMISSION_SOURCES = ("user_temporary", "user_permanent", USER_REJECT_SOURCE)
USER_REJECTED_DENIAL = "user-rejected"
REJECTION_REASON_MARKER = "The user provided the following reason for the rejection:"
CUSTOM_TITLE_ENTRY = "custom-title"
COMMAND_ARGS_PATTERN = re.compile(r"<command-args>(.*?)</command-args>", re.DOTALL)
HOOK_ATTACHMENT_KINDS = {
    "hook_additional_context": "context",
    "hook_blocking_error": "block",
    "hook_system_message": "message",
}


class LineKind(str, Enum):
    HUMAN = "human"
    REPLY = "reply"
    TOOL = "tool"
    FAILED = "failed"
    REJECTED = "rejected"
    PERMISSION = "permission"
    DENIED = "denied"
    SANDBOX = "sandbox"
    INTERRUPTED = "interrupted"
    HOOK = "hook"


class HookMessageKind(str, Enum):
    """What a hook's message is, keyed by the attachment type Claude Code stores it as."""

    CONTEXT = "context"
    BLOCK = "block"
    MESSAGE = "message"

    @classmethod
    def from_attachment(cls, attachment_type: str) -> HookMessageKind | None:
        kind = HOOK_ATTACHMENT_KINDS.get(attachment_type)
        return cls(kind) if kind else None


class Signal(str, Enum):
    """A sign of friction in a session; each value is the signals column it counts toward."""

    PROMPT = "prompts"
    DENIAL = "denials"
    HOOK_REJECTION = "hook_rejections"
    FAILURE = "failures"
    SANDBOX_BLOCK = "sandbox_blocks"
    INTERRUPT = "interrupts"


@dataclass(frozen=True)
class PermissionDecision:
    """How a tool call was approved; a rule match means a rule the user saved earlier decided, with no prompt."""

    source: str
    verdict: str
    is_rule_match: bool
    denial_kind: str

    @classmethod
    def from_entry(cls, entry: dict) -> PermissionDecision:
        decision = entry.get("permissionDecision") or {}
        return cls(
            source=decision.get("source", ""),
            verdict=decision.get("decision", ""),
            is_rule_match=decision.get("reasonType") == RULE_REASON,
            denial_kind=entry.get("toolDenialKind") or "",
        )

    @property
    def is_shown(self) -> bool:
        is_routine = (self.source, self.verdict) == ROUTINE_PERMISSION
        return bool(self.source) and not is_routine and not (self.is_rule_match and self.verdict == ACCEPT_VERDICT)

    @property
    def is_human_answer(self) -> bool:
        return self.source in USER_PERMISSION_SOURCES and not self.is_rule_match

    @property
    def is_human_refusal(self) -> bool:
        """Whether the human refused the call when asked, read from who decided it, never from the result text."""
        is_refused_prompt = self.source == USER_REJECT_SOURCE and not self.is_rule_match
        return is_refused_prompt or self.denial_kind == USER_REJECTED_DENIAL

    @property
    def decider(self) -> str:
        return RULE_REASON if self.is_rule_match else self.source


@dataclass(frozen=True)
class OutlineLine:
    kind: LineKind
    text: str
    tool_name: str = ""


@dataclass(frozen=True)
class HookMessage:
    """A hook's message to the session: text added for Claude, a block of its reply's end, or a note to the human."""

    event: str
    kind: HookMessageKind
    text: str


@dataclass(frozen=True)
class InstructionVersion:
    text: str
    first_seen: str


@dataclass
class SessionOutliner:
    """Turns one transcript's entries into outline lines, remembering each tool call to label its result."""

    max_tool_input_chars: int = MAX_TOOL_INPUT_CHARS
    tool_labels: dict[str, str] = field(default_factory=dict)
    lines: list[OutlineLine] = field(default_factory=list)
    signals: list[Signal] = field(default_factory=list)

    def outline(self, entries: list[dict]) -> list[OutlineLine]:
        for entry in entries:
            self._add_entry(entry)
        return self.lines

    def _add_entry(self, entry: dict) -> None:
        time = clock_time(entry)
        content = content_of(entry)
        message = human_text(entry)
        hook = hook_message(entry)
        if hook is not None:
            hook_text = indent_continuation(shorten(hook.text, MAX_REPLY_CHARS))
            text = f"[{time}] HOOK {hook.event} {hook.kind.value}: {hook_text}"
            self.lines.append(OutlineLine(LineKind.HOOK, text))
        elif message is not None:
            text = f"[{time}] HUMAN: {indent_continuation(shorten(message, MAX_HUMAN_CHARS))}"
            self.lines.append(OutlineLine(LineKind.HUMAN, text))
        elif is_interruption(entry):
            self.lines.append(OutlineLine(LineKind.INTERRUPTED, f"[{time}] INTERRUPTED by human"))
            self.signals.append(Signal.INTERRUPT)
        elif entry.get("type") == ASSISTANT_ENTRY:
            self._add_assistant_content(time, content)
        elif entry.get("type") == USER_ENTRY and isinstance(content, list):
            self._add_tool_results(time, entry, content)

    def _add_assistant_content(self, time: str, content: str | list) -> None:
        reply = extract_text(content)
        if reply:
            text = f"[{time}] CLAUDE ({len(reply)} chars): {indent_continuation(shorten(reply, MAX_REPLY_CHARS))}"
            self.lines.append(OutlineLine(LineKind.REPLY, text))
        for block in tool_use_blocks(content):
            label = label_tool_call(block, self.max_tool_input_chars)
            self.tool_labels[block.get("id", "")] = label
            self.lines.append(OutlineLine(LineKind.TOOL, f"[{time}] TOOL {label}", tool_name=block.get("name", "")))

    def _add_tool_results(self, time: str, entry: dict, content: list) -> None:
        for block in content:
            if block.get("type") != TOOL_RESULT_BLOCK:
                continue
            label = self.tool_labels.get(block.get("tool_use_id", ""), UNKNOWN_TOOL_LABEL)
            if PermissionDecision.from_entry(entry).is_human_refusal:
                self._add_refusal(time, label, extract_text(block.get("content") or ""))
            elif block.get("is_error"):
                failure = shorten(single_line(extract_text(block.get("content") or "")), MAX_FAILURE_CHARS)
                self.lines.append(OutlineLine(LineKind.FAILED, f"[{time}] FAILED {label}: {failure}"))
            self._add_permission(time, entry, label)
            signal = classify_tool_signal(entry, block)
            if signal is not None:
                self.signals.append(signal)
        if entry.get("sandboxViolations"):
            text = f"[{time}] SANDBOX: {json.dumps(entry['sandboxViolations'])}"
            self.lines.append(OutlineLine(LineKind.SANDBOX, text))
            self.signals.append(Signal.SANDBOX_BLOCK)

    def _add_refusal(self, time: str, label: str, result_text: str) -> None:
        text = f"[{time}] REJECTED by human: {label}"
        reason = result_text.partition(REJECTION_REASON_MARKER)[2].strip()
        if reason:
            text += f"\n    reason: {indent_continuation(shorten(reason, MAX_HUMAN_CHARS))}"
        self.lines.append(OutlineLine(LineKind.REJECTED, text))

    def _add_permission(self, time: str, entry: dict, label: str) -> None:
        decision = PermissionDecision.from_entry(entry)
        if decision.is_shown:
            text = f"[{time}] PERMISSION {decision.decider} {decision.verdict}: {label}"
            self.lines.append(OutlineLine(LineKind.PERMISSION, text))
        elif entry.get("toolDenialKind"):
            text = f"[{time}] DENIED ({entry['toolDenialKind']}): {label}"
            self.lines.append(OutlineLine(LineKind.DENIED, text))


def classify_tool_signal(entry: dict, result_block: dict) -> Signal | None:
    """Classifies a tool result by who decided on the call, never by its text, which can quote anything."""
    decision = PermissionDecision.from_entry(entry)
    if decision.verdict == REJECT_VERDICT and decision.source == HOOK_SOURCE:
        return Signal.HOOK_REJECTION
    if decision.verdict == REJECT_VERDICT and (decision.source == CONFIG_SOURCE or decision.is_rule_match):
        return Signal.DENIAL
    if decision.is_human_answer or decision.is_human_refusal:
        return Signal.PROMPT
    return Signal.FAILURE if result_block.get("is_error") else None


def count_signals(entries: list[dict]) -> Counter[Signal]:
    outliner = SessionOutliner()
    outliner.outline(entries)
    return Counter(outliner.signals)


def read_entries(transcript: Path) -> list[dict]:
    # Split on newlines only: JSON lines may hold raw U+2028 or U+2029, which str.splitlines() would split on.
    entries = (
        parse_entry(line)
        for line in transcript.read_text(encoding="utf-8", errors="replace").split("\n")
        if line.strip()
    )
    return [entry for entry in entries if entry is not None]


def parse_entry(line: str) -> dict | None:
    # A live session's transcript can end in a line still being written.
    try:
        return json.loads(line)
    except json.JSONDecodeError:
        return None


def human_text(entry: dict) -> str | None:
    """The text of a message the human typed — including one queued while Claude was working — else None."""
    if entry.get("type") == USER_ENTRY and not entry.get("isMeta"):
        is_human = (entry.get("origin") or {}).get("kind") == HUMAN_ORIGIN
        return extract_text(content_of(entry)) if is_human else None
    attachment = entry.get("attachment") or {}
    is_queued_human = attachment.get("type") == QUEUED_COMMAND_ATTACHMENT and (
        (attachment.get("origin") or {}).get("kind") == HUMAN_ORIGIN
    )
    return (
        extract_text(attachment.get("prompt") or "")
        if entry.get("type") == ATTACHMENT_ENTRY and is_queued_human
        else None
    )


def hook_message(entry: dict) -> HookMessage | None:
    """The hook message an attachment entry holds, else None."""
    attachment = entry.get("attachment") or {}
    kind = HookMessageKind.from_attachment(str(attachment.get("type", "")))
    if entry.get("type") != ATTACHMENT_ENTRY or kind is None:
        return None
    if kind is HookMessageKind.BLOCK:
        text = str((attachment.get("blockingError") or {}).get("blockingError", ""))
    else:
        content = attachment.get("content") or ""
        text = content if isinstance(content, str) else "\n".join(str(part) for part in content)
    return HookMessage(event=str(attachment.get("hookEvent", "")), kind=kind, text=text)


def slash_command_args(entry: dict) -> str | None:
    """The arguments of a slash command the human typed, else None."""
    match = COMMAND_ARGS_PATTERN.search(human_text(entry) or "")
    return match.group(1) if match else None


def custom_title(entries: list[dict]) -> str:
    """The session's latest custom name, empty when nobody named it."""
    titles = [str(entry.get("customTitle", "")) for entry in entries if entry.get("type") == CUSTOM_TITLE_ENTRY]
    return titles[-1] if titles else ""


def is_turn_start(entry: dict) -> bool:
    """Whether the entry starts a turn: a non-meta user entry that is not only tool results."""
    if entry.get("type") != USER_ENTRY or entry.get("isMeta"):
        return False
    content = (entry.get("message") or {}).get("content")
    return isinstance(content, str) or any(block.get("type") != TOOL_RESULT_BLOCK for block in content or [])


def is_interruption(entry: dict) -> bool:
    return entry.get("type") == USER_ENTRY and extract_text(content_of(entry)).startswith(INTERRUPTION_PREFIX)


def clock_time(entry: dict) -> str:
    """The HH:MM part of an entry's ISO timestamp."""
    return str(entry.get("timestamp", ""))[11:16]


def content_of(entry: dict) -> str | list:
    return (entry.get("message") or {}).get("content") or ""


def tool_use_blocks(content: str | list) -> list[dict]:
    return [block for block in content if block.get("type") == TOOL_USE_BLOCK] if isinstance(content, list) else []


def extract_text(content: str | list) -> str:
    if isinstance(content, str):
        return content
    return "\n".join(block.get("text", "") for block in content if block.get("type") == TEXT_BLOCK)


def shorten(text: str, limit: int) -> str:
    return text if len(text) <= limit else f"{text[:limit]}… [{len(text) - limit} more chars]"


def indent_continuation(text: str) -> str:
    """Indents every line after the first, so quoted text can never pose as an outline line of its own."""
    return text.replace("\n", "\n    ")


def single_line(text: str) -> str:
    return " ".join(text.split())


def label_tool_call(block: dict, max_input_chars: int) -> str:
    name = block.get("name", "?")
    tool_input = block.get("input") or {}
    if name == "Agent":
        agent_type = tool_input.get("subagent_type", "general-purpose")
        return f"Agent: {single_line(agent_type)} — {single_line(tool_input.get('description', ''))}"
    key_input = next((tool_input[key] for key in KEY_INPUT_FIELDS if key in tool_input), None)
    detail = str(key_input) if key_input is not None else json.dumps(tool_input)
    return f"{name}: {shorten(single_line(detail), max_input_chars)}"


def edited_paths(entries: list[dict]) -> list[str]:
    paths = []
    for entry in entries:
        if entry.get("type") != ASSISTANT_ENTRY:
            continue
        for block in tool_use_blocks(content_of(entry)):
            if block.get("name") in EDITING_TOOLS:
                tool_input = block.get("input") or {}
                paths.append(str(tool_input.get("file_path") or tool_input.get("notebook_path") or ""))
    return paths


def turn_edited_paths(entries: list[dict]) -> list[str]:
    """The files the agent changed since the last turn start, each once, in first-edit order."""
    turn_start = max((index for index, entry in enumerate(entries) if is_turn_start(entry)), default=-1)
    return list(dict.fromkeys(path for path in edited_paths(entries[turn_start + 1 :]) if path))


def read_instructions(entries: list[dict]) -> dict[str, list[InstructionVersion]]:
    """Per source, the distinct texts put in front of the agent besides the conversation, in first-seen order."""
    instructions: dict[str, list[InstructionVersion]] = {}
    for entry in entries:
        for source, text in instruction_texts(entry):
            if not text.strip():
                continue
            versions = instructions.setdefault(source, [])
            if all(version.text != text for version in versions):
                versions.append(InstructionVersion(text=text, first_seen=str(entry.get("timestamp", ""))))
    return instructions


def instruction_texts(entry: dict) -> list[tuple[str, str]]:
    """The (source, text) pairs one entry put in front of the agent."""
    if entry.get("type") == REQUEST_SHAPE_ENTRY:
        return [(TOOLS_SOURCE, describe_tool(tool)) for tool in (entry.get("shape") or {}).get("tools") or []]
    if entry.get("type") != ATTACHMENT_ENTRY:
        return []
    attachment = entry.get("attachment") or {}
    if attachment.get("type") == PROMPT_SNAPSHOT_ATTACHMENT:
        parts = attachment.get("systemPrompt") or []
        return [(SYSTEM_PROMPT_SOURCE, "\n".join(part for part in parts if part != DYNAMIC_BOUNDARY_MARKER))]
    if attachment.get("type") in CONVERSATION_ATTACHMENTS + PERSONAL_ATTACHMENTS:
        return []
    text = "\n".join(extract_text(block.get("content") or "") for block in entry.get("rendered") or [])
    return [(str(attachment.get("type", "")).replace("_", "-"), text)]


def describe_tool(tool: dict) -> str:
    """The tool's name, description and input schema; a tool without a schema shows its other fields instead."""
    details = tool.get("input_schema") or {
        key: value for key, value in tool.items() if key not in ("name", "description")
    }
    body = json.dumps(details, indent=2)
    return f"## {tool.get('name', '')}\n\n{tool.get('description', '')}\n\n```json\n{body}\n```"
