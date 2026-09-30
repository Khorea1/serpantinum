# archmap — architecture working model

Machine-checked notes for selective architectural reading. The codebase is
authoritative; YAML is the source for derived views, not a replacement for code,
ADRs, or product documentation. See [archmap.schema.json](archmap.schema.json)
for the v2 data contract.

## Layout

```
index.yaml          project, scope, external actors, catalogues, glossary
units/<id>.yaml     subsystems or runtime/deployable units, ownership and invariants
flows/<id>.yaml     ordered scenarios and failure modes
views/<id>.yaml     named selections for diagrams, without layout details
notes/<id>.md       rationale and trade-offs the graph cannot express
tools/              validator, DOT/SVG renderer, tests and fixtures
```

A unit can be a subsystem spanning several paths. Model meaningful boundaries,
relations and invariants, rather than duplicating every package, import or symbol.
The map can be selective: `scope.exhaustive: false` means an omitted capability
may still exist in code. Follow `scope.fallback` before concluding otherwise.

## Reading and maintaining the model

1. Read `index.yaml` and its one-line catalogue summaries. Open only the units,
   flows and views relevant to the task.
2. Use `symbols` as narrow starting points for symbol-aware navigation when
   available. Search code when an anchor is absent. Anchors are not evidence or
   an inventory of declarations.
3. Treat `confidence: inferred` as a lead. Verify consequential claims against
   code, tests and documentation. `confirmed` relations, flow steps and
   invariants require evidence at that document's `verified.revision`.
4. Keep IDs stable and references explicit: `unit` or `unit.component`; `.component`
   works only inside its owning unit. Store each relation with its source.
5. Keep catalogue summaries only in `index.yaml`, and prose rationale in `notes/`.
   Views select content; the renderer controls layout.
6. Re-verify and bump only documents actually checked. The validator checks
   paths, evidence and symbol-anchor paths against each document's Git revision,
   and warns when relevant code paths changed since then.

## Instantiate in another project

Copy this directory to the project's `.dev/architecture/`. The shipped YAML is
a valid minimal example. Replace `TODO`, `placeholder-*` IDs and zeroed revisions;
rename example files together with their IDs and index keys, and delete irrelevant
examples. Start with one real unit and one useful flow. Add views only when they
help explain a task or boundary. Set `scope.exhaustive` honestly and provide a
code-search fallback for a selective map.

Set each document's `verified.revision` to a commit that contains its evidence,
paths and symbol anchors, with a quoted ISO `verified_on` date. Active paths must
exist at that revision; planned paths may be future locations. Use `inferred`
until a claim has been checked. Do not copy example domain names into a real map.

## Commands

From the project root after installing Python dependencies:

```sh
python -m pip install -r .dev/architecture/tools/requirements.txt
python .dev/architecture/tools/validate.py
python .dev/architecture/tools/validate.py --repo .
python .dev/architecture/tools/validate.py --strict --repo .
python .dev/architecture/tools/validate.py --json
python .dev/architecture/tools/render.py <view-id>
python .dev/architecture/tools/render.py <view-id> --format svg -o /tmp/view.svg
python -m pytest .dev/architecture/tools/tests
```

The first validation checks schema and graph semantics and reports placeholders
as warnings. `--repo` also checks Git evidence and freshness. `--strict` turns
warnings into failures, so use it after replacing the placeholders. DOT rendering
needs only Python dependencies; SVG additionally needs the Graphviz `dot` command.
The tests use their own fixture, so a project's real map can evolve independently.

Keep the model close to its code where possible. If `.dev/` lives in a separate
branch or worktree, pass the code checkout with `--repo`; promote the map into the
normal code branch if it becomes release critical or enforced by CI.
