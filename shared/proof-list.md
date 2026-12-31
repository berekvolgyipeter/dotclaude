## Proof List

What proves that a change works, settled before it is built: the scenarios to run for real. Follow only the sections
your caller names; when it names none, follow them all.

- **Scenario** — one thing tried for real, with a pass condition anyone could judge.
- **Setup** — what must be there for a scenario to run: a program, a running app, an account, test data, a permission.

### 1. Shape

The proof list stands under "How we prove it" in the design doc:

```markdown
| Scenario | Passes when | Setup | Who |
|---|---|---|---|
| <what is tried> | <pass condition> | <what must be there> | <agent or developer> |
```

A change over several repos has one list per repo, each in that repo's own design doc, and a stage uses only the list of
the repo it works in. When a repo's scenarios all stand in another repo's list, its design doc says so.

A change with one obvious scenario puts the same facts in one line instead. A setup nobody could try yet starts with
"Untried:".

The **setup notes** are the exact commands that were tried and what happened, with secrets by name only, never their
value. They stand under a "Setup" heading in the evidence file.

### 2. Scenarios

- Pick the ones that show the goal is reached, a handful at most, the most important first.
- Prefer the paths a user takes over edge cases, which the tests already cover.
- Write a pass condition that two people would judge the same way: "no sideways scrolling at phone width", not "looks
  good". Where only taste can judge, the scenario is the developer's.
- Give the agent only scenarios it may run. When one breaks the Never run section, make a safe target part of its
  setup, or give it to the developer.
- When a scenario needs several repos, put it in the list of the repo built last, with the others as its setup: only
  then is everything there.

### 3. Setup

Have the setup of every agent scenario tried before anyone relies on it: a setup nobody tried is a guess.

1. Send one fresh `general-purpose` helper the scenarios, their setups and the repo's path. A helper is what runs them
   later, and it can have less access than your session. Tell it to:
   - try each setup in a harmless way — does the app start, does the browser open it, is the test data there? —
     without running the scenario itself;
   - stay inside the access it has: install nothing, change no setting, and look for no way around a refusal;
   - write any files outside the repo, and stop everything it started;
   - reply with the exact commands, what happened, and what is missing.
2. Write its result into the setup notes.
3. For each setup where something is missing, the developer chooses: add it (install a tool, allow one thing for this
   project), or run that scenario themselves. Recommend one. Have whatever they add tried again. While away mode is on, give
   the scenario to the developer without asking.

When a setup cannot be tried yet because the change itself builds what it needs, mark it "Untried:", and list what it
needs, such as test data, among the things the design says the change will build.

### 4. Never run

Never run a scenario whose effect cannot be undone or reaches beyond this machine: a migration or deletion against a
store that is not throwaway, sending messages, publishing, deploying, or calling paid or production services.
