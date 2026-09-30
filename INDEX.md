# .dev/

Persistent working context shared by humans and agents. It is not authoritative and is not injected automatically; production code and project documentation take precedence.

## File map

| File | Purpose |
|------|---------|
| `cleaning.md` | Required consolidation and cleanup procedure for this workspace |
| `architecture/index.yaml` | Entry point and catalogue for the selective architecture map |
| `architecture/README.md` | Archmap format, navigation, validation, and rendering instructions |
| `architecture/units/` | Subsystem boundaries, components, invariants, and owned relations |
| `architecture/flows/` | Ordered end-to-end scenarios and failure modes |
| `architecture/views/` | Small named projections of the architecture model |
| `architecture/notes/` | Rationale that does not fit the structured graph |
| `architecture/tools/` | Archmap validator, renderer, tests, and fixtures |

## Lifecycle

Keep active files current. Delete completed or superseded scratch material unless its rationale has expected future value; archive only that useful history. Follow `cleaning.md` when consolidating this directory.

## Conventions

- Use descriptive lowercase kebab-case names, prefixed by kind where useful (`plan-`, `retrieved-`).
- Put current state at the top of long-lived files.
- Promote only verified, durable, repository-specific facts to `AGENTS.md`.
- Validate architecture changes with `python .dev/architecture/tools/validate.py --strict` from the repository root.
