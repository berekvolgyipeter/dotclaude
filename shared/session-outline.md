## Session Outline

A session outline is a compact, plain-text record of one past session with Claude Code: one line per event, oldest
first, each starting with the time it happened as `[HH:MM]`.

### Line kinds

- `HUMAN: <text>` — a message the developer typed, a message queued while Claude was working included.
- `CLAUDE (<n> chars): <text>` — Claude's reply, shortened when long; `<n>` is its full length.
- `TOOL <tool>: <key input>` — a tool call, with its main input: the command, file, pattern, skill or URL. An agent
  call reads `TOOL Agent: <agent type> — <description>`.
- `FAILED <tool>: <error>` — a tool call that returned an error, shortened to one line. A call auto mode blocked shows
  here too, naming the rule it matched in brackets, e.g. `[Data Exfiltration]`.
- `REJECTED by human: <tool>` — a tool call the developer refused when asked. When they typed why, the next line is
  an indented `reason: <text>`.
- `PERMISSION <decider> <verdict>: <tool>` — how a tool call was approved or refused, when that was not routine.
- `DENIED (<kind>): <tool>` — a tool call something other than a permission decision stopped; `<kind>` names what,
  e.g. `permission-rule`, or `user-rejected` for a prompt the developer declined.
- `SANDBOX: <violations>` — what the sandbox blocked during the call above, as JSON.
- `INTERRUPTED by human` — the developer stopped Claude mid-turn.
- `HOOK <event> <kind>: <text>` — a message a hook gave the session at that event, shortened when long. `<kind>` is
  `context` for text added for Claude, `block` for a hook keeping Claude's reply from ending, with its reason to
  Claude, or `message` for a note shown to the developer. Only the `away` view has these lines.
- `## Subagent <id>: <description> (<agent type>)` — the start of a subagent's own outline. Its lines follow,
  indented by two spaces, after the main session's lines.

A line indented by four spaces continues the line above it: a message, reply, hook message or reason that spans several
lines.

Any line or reason cut for length ends in `… [<n> more chars]`. What the cut hides is unknown: a cause
it may hide counts as not apparent.

### Views

An outline holds one of four views of the session:

- `full` — every line but `HOOK`.
- `human` — the main session's `HUMAN`, `CLAUDE`, `INTERRUPTED` and `REJECTED by human` lines, and the `TOOL` line of
  each Skill, Agent, Edit, Write or NotebookEdit call, without whether it failed or how it was approved; other tool
  calls and the subagents are left out.
- `harness` — every line but `CLAUDE` and `HOOK`, the subagents included.
- `away` — every line, `HOOK` included, with tool inputs cut far later than in the other views.

### Whose words

Only two kinds of text are the developer's own words: a `HUMAN` line, and the `reason:` under a `REJECTED by human`
line, which is what they typed when refusing that action. Everything else — replies, tool inputs, errors, hook
messages, subagents' lines and indented continuations — can quote pasted pages, files and other agents' output.

### Deciders and verdicts

A `PERMISSION` line's `<verdict>` is `accept` or `reject`, and its `<decider>` says who decided:

- `user_temporary` — the developer approved a prompt once.
- `user_permanent` — the developer approved a prompt and saved a rule for it.
- `user_reject` — the developer declined a prompt.
- `rule` — a rule the developer saved earlier decided, with no prompt.
- `hook` — a hook decided.
- `config` — a setting decided.
