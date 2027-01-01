## Which Modules Get Tests

Picks already made for this work, as in a plan's Testing Strategy, stand for the modules they cover. For any other module decide yourself, without asking the user:

- Test every module the change adds or touches, through its interface, also one found while building. Cover the behaviors that matter — critical paths and complex logic — not every edge case.
- Leave a module out only when no automated test could reliably catch a break, as with instruction text for an AI. Slow or tedious is not enough. Write the reason down where the work is recorded.
