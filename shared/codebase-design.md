## Clean Architecture

What clean architecture means here, for designing, planning and reviewing: the vocabulary, the principles, the smells that show one is broken, and what a finding must rest on. Use these terms exactly — don't substitute "component," "service," "API," or "boundary." Consistent language is the whole point.

### Terms

**Module**
Anything with an interface and an implementation. Deliberately scale-agnostic — applies equally to a function, class, package, or tier-spanning slice.
_Avoid_: unit, component, service.

**Interface**
Everything a caller must know to use the module correctly. Includes the type signature, but also invariants, ordering constraints, error modes, required configuration, and performance characteristics.
_Avoid_: API, signature (too narrow — those refer only to the type-level surface).

**Implementation**
What's inside a module — its body of code. Distinct from **Adapter**: a thing can be a small adapter with a large implementation (a Postgres repo) or a large adapter with a small implementation (an in-memory fake). Reach for "adapter" when the seam is the topic; "implementation" otherwise.

**Depth**
Leverage at the interface — the amount of behaviour a caller (or test) can exercise per unit of interface they have to learn. A module is **deep** when a large amount of behaviour sits behind a small interface. A module is **shallow** when the interface is nearly as complex as the implementation.

**Seam** _(from Michael Feathers)_
A place where you can alter behaviour without editing in that place. The *location* at which a module's interface lives. Choosing where to put the seam is its own design decision, distinct from what goes behind it.
_Avoid_: boundary (overloaded with DDD's bounded context).

**Adapter**
A concrete thing that satisfies an interface at a seam. Describes *role* (what slot it fills), not substance (what's inside).

**Leverage**
What callers get from depth. More capability per unit of interface they have to learn. One implementation pays back across N call sites and M tests.

**Locality**
What maintainers get from depth. Change, bugs, knowledge, and verification concentrate at one place rather than spreading across callers. Fix once, fixed everywhere.

**Responsibility**
What a module owns: the decisions it makes, and the knowledge those decisions need.

**Smell**
A concrete condition that suggests a design or its code is not clean. Its name labels a finding; the stated condition decides it.

### Principles

Each principle carries the questions to ask of a design, a plan or a change. Ask those your inputs can answer: some need the goal or the history of changes.

**1. It serves the goal and the qualities that matter, as the smallest version that works.**
- _Ask:_ Which part of the goal fails without this part? Which quality the goal names does it help or hurt?

**2. Each module hides one decision likely to change behind a simple interface.**
- **Depth is a property of the interface, not the implementation.** A deep module can be internally composed of small, mockable, swappable parts — they just aren't part of the interface. A module can have **internal seams** (private to its implementation, used by its own tests) as well as the **external seam** at its interface.
- **Depth does not depend on how many files the module has.** How files and functions are sized inside it is clean code, set by coding rules and linters.
- **A responsibility goes to the module that holds the knowledge it needs.** Decisions that change for different reasons are different responsibilities. If a module needs knowledge only its caller has, the decision belongs to the caller: the module returns its result and the caller acts on it. One decision lives in one module.
- _Ask:_ Which decision does this module hide, and can it change without the interface changing? Does it hold the knowledge its responsibility needs? Does it do or prepare work that is another module's responsibility?

**3. A change stays local.**
- _Ask:_ For the next likely change, how many modules need an edit? Must any two be kept in agreement by hand?

**4. Modules that change often depend on modules that change rarely, not the reverse.**
- _Ask:_ Which way does each dependency point? Does a core rule know about a tool, format or vendor that could be swapped? For each dependency: which part of the module's own responsibility fails without it?

**5. Every module and seam earns its place.**
- **The deletion test.** Imagine deleting the module. If complexity vanishes, the module wasn't hiding anything (it was a pass-through). If complexity reappears across N callers, the module was earning its keep.
- **One adapter means a hypothetical seam. Two adapters means a real one.** Don't introduce a seam unless something actually varies across it.
- _Ask:_ Does each module hide a decision or translate between abstractions, rather than pass calls on?

**6. Names and structure show intent in the domain's language and follow the repo's existing patterns.**
- _Ask:_ Can each module's responsibility be said in one sentence, in the glossary's terms? How do the closest existing modules of the same kind do it, and what justifies any departure?

**7. It is tested through its interface, and structural rules are checked automatically.**
- **The interface is the test surface.** Callers and tests cross the same seam. If you want to test *past* the interface, the module is probably the wrong shape.
- _Ask:_ Which structural rule here would erode unless a check failed when it is broken?

**8. Error and special cases are designed away where possible.**
- _Ask:_ Could a different interface make this error impossible, or this special case the ordinary one?

**9. Alternatives were weighed and the trade-off written down.**
- **A breaking change is weighed, not avoided.** Its cost is how big it is and whom it affects; set that against how much simpler the design gets.
- _Ask:_ What else was considered, and what does this choice give up? For a breaking change: how big is it, whom does it affect, and how much simpler does the design get?

### Design smells

Conditions about module shape, not the code inside a module. Each reads `**Name** — condition → fix`. Report one marked _needs the goal_ or _needs the glossary_ only when you have been given that input.

- **Pass-Through** — a module that mostly delegates onward, or whose interface is nearly as complex as its implementation, and that fails the deletion test → cut it and use the real target, or move behaviour into it.
- **Pass-Through Variable** — an input a module forwards without using → let the module that needs it get it directly.
- **Duplicated Code** — one decision kept in agreement by hand in two places; name both, or there is no finding. Code that only looks alike is not one: duplication beats the wrong abstraction → give the decision one home both use.
- **Feature Envy** — logic working mostly on another module's data → move it to the module that holds the data.
- **Overreach** — a module does or prepares work that is another module's responsibility, or writes into what that module owns; name both modules and whose responsibility it is → leave it to its owner, and pass on only results.
- **Divergent Change** — one module changed for different reasons → split it so each part changes for one reason.
- **Shotgun Surgery** — one change spread over many modules → gather what changes together into one module.
- **Temporal Decomposition** — modules split by the order of steps, so one decision shows up in several steps → split by the knowledge each module hides.
- **Conjoined Modules** — pieces that cannot be understood without reading each other → merge them, or move the shared knowledge behind one interface.
- **Special-General Mixture** — general code branching on one caller's case → move the case to that caller.
- **Unstable Dependency** — a module that changes rarely depending on one that changes often → turn the dependency around, with a seam owned by the module that changes rarely.
- **Missing Seam** — an external dependency reached directly, with no seam where a test can replace it → put a seam there.
- **Hypothetical Seam** — a seam with only one adapter, or a module nothing uses → inline the seam, delete the module.
- **Hard to Describe** — no honest short name or one-sentence responsibility comes → redraw what the module owns.
- **Speculative Generality** — _needs the goal:_ structure, parameters or hooks built for a need nobody has → delete it until a real need shows.
- **Misplaced Decision** — _needs the goal:_ a module deciding with knowledge only its caller has → return the result and let the caller decide.
- **Unintended Trade-Off** — _needs the goal, with the qualities it names:_ a choice that hurts a named quality without saying so → choose again, or write the trade-off down.
- **Overloaded Term** — _needs the glossary:_ one term with two meanings → give each meaning its own term.

### Responsibility lines

Only for a check whose instructions name this section. Do it first, and put the lines at the top of your reply: one for each module the design, plan or change adds or changes, an instruction file such as a skill included.

`<module> — <its responsibility before the change> — <each thing the change makes it do: whose responsibility that work is> — <each thing it now writes into: which module owns that>`

- A module's responsibility is what the repo says it is for today. Only a new module takes it from the work under review.
- Find the owner of each thing by reading what the repo's other modules say they are for. The module itself is the owner only where its responsibility before the change covers the thing; otherwise it is the module whose responsibility the thing serves.
- Judge who should do the work apart from who owns what it writes into: moving the result elsewhere leaves misplaced work misplaced.
- Where the owner is another module, report Overreach, also when the work under review assigns it there itself: text that agrees with itself is not a reason. Give each misplaced job a finding of its own, apart from one on writing into what another module owns. Its fix is to take the job out of this module and leave it to its owner, not to document it better, time it better or record its result elsewhere.

### Findings

A finding without a ground is a preference, and acting on preferences adds complexity. So:

- **Cite what it rests on:** a principle or smell from this guide, a written rule or the repo's instructions, or — where your step may read them — a recorded decision. A finding that cites nothing is taste: leave it out.
- **A finding that cites this guide is a judgement call** ("possible Feature Envy") unless a written rule makes it binding. Where a written rule forbids what a smell flags, report a bug against the rule; where one endorses it, drop the smell.
- **Report a smell only when its whole condition holds, and each problem once**, however many smells it matches.
- **The repo's own instructions win over this guide.**

### Relationships

- A **Module** has exactly one **Interface** (the surface it presents to callers and tests).
- **Depth** is a property of a **Module**, measured against its **Interface**.
- A **Seam** is where a **Module**'s **Interface** lives.
- An **Adapter** sits at a **Seam** and satisfies the **Interface**.
- **Depth** produces **Leverage** for callers and **Locality** for maintainers.
- A **Responsibility** belongs to exactly one **Module**.

### Rejected framings

- **Depth as ratio of implementation-lines to interface-lines** (Ousterhout): rewards padding the implementation. We use depth-as-leverage instead.
- **"Interface" as the TypeScript `interface` keyword or a class's public methods**: too narrow — interface here includes every fact a caller must know.
- **"Boundary"**: overloaded with DDD's bounded context. Say **seam** or **interface**.
