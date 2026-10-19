# .dev/

Persistent working context shared by humans and agents across sessions: quick
notes, drafts, plans, research, decisions. It is **not** a source of truth and is
**not** auto-injected into sessions. Link the specific file that matters from a
task prompt, or from `AGENTS.md` when the reference is durable and broadly useful.

By default `.dev/` is not merged or committed to `master`, unless the repository
defines a different policy. Here it lives on its own orphaned `dev-notes`
branch/worktree.

## Layout contract

One note per concern, in the directory for its kind. The root of `.dev/` holds
only control files and long-lived aggregators; no other note belongs there. This
is the contract a layout check enforces (`Templates/tools/check-dev-layout.sh`).

| Path | Kind it holds | Naming |
|------|---------------|--------|
| `plans/` | Implementation plans, one per non-trivial change | `plan-<slug>.md` |
| `reports/` | Audits, reviews, verification records, spikes, council/investigation output | `<kind>-<slug>-<YYYY-MM-DD>.<ext>` with `kind` in `report` `audit` `verification` `spike` `council` `investigation` |
| `references/` | Cached external material, research notes, derived captures, fixtures | `<origin>-<topic>[-<YYYY-MM-DD>].<ext>` with `origin` in `retrieved` `research` `capture` `fixture` |
| `assets/` | Local-only binary fixtures, ignored by `.gitignore` | — |
| `archive/` | Finished or superseded material, mirroring the kind directories | `archive/<kind>/<YYYY-MM-DD>_<original-name>` |
| `architecture/` | Semantic architecture map; begin at `architecture/README.md` and `architecture/index.yaml` | — |

Control files (never treated as notes): `INDEX.md` (this file), `cleaning.md`
(local-only consolidation procedure), `archmap.log` (architecture-map defect log).

Aggregators are the deliberate multi-concern exceptions allowed at the root:
`TODO.md` (open follow-ups; persistent actionable work belongs in Beads),
`ideas.md` (unvetted backlog), `decisions.md` (decision log), and optionally
`specs.md` and `not-planned.md`.

Naming: lowercase kebab-case, prefixed by kind so a file can be found without
reading the whole directory. Exceptions: `TODO.md`, `INDEX.md`, and `README.md`.
An active dated artifact is kind-first with the date last; an archived file is
date-first, and the original date suffix is not repeated after the archive prefix.

### Per-directory indexes

`INDEX.md` describes categories, not files. When a kind directory grows past a
few active entries, give it its own `README.md` or `INDEX.md` that lists the
active files and their one-line purpose, so file-level drift stays local instead
of aging the root index.

## Lifecycle

Keep active files current. When a note is finished, superseded, or no longer
actionable, delete it, or move it under `archive/<kind>/` with a date-first name.
If the move is in Git, use `git mv`. Don't let archived material look active.
`cleaning.md` defines the full cleanup and promotion procedure.

Cached external material records its source URL or document ID, retrieval date,
and relevant product/API/version. Refresh it before relying on it for
freshness-sensitive decisions.

## Conventions

- Put current state at the top of long-lived files, not buried in chronology.
- Don't promote `.dev/` content to `AGENTS.md` automatically. Only verified,
  durable, repo-specific facts qualify (see `cleaning.md`).
- Validate architecture changes with `python .dev/architecture/tools/validate.py --strict` from the repository root.

## Beads task state

The shared agent-task workspace lives only in the `dev-notes` branch's
`.beads/` (normally `.dev/.beads/` in the primary checkout). The primary
checkout provides automatic discovery through a native `br` redirect:
`.beads/redirect` contains the absolute path of `.dev/.beads/`, so a plain
`br` invocation from any worktree of this repository resolves to the shared
database — no `BEADS_DB` export, wrapper, or per-harness configuration.
Verify with:

```sh
br where --json
br ready --json
```

One-time setup (run once from the primary checkout root; repeat only if the
redirect is missing or the checkout moved — `pwd -P` is used instead of a
`cd` subshell so shell directory hooks cannot pollute the file):

```sh
mkdir -p .beads
printf '%s\n' "$(pwd -P)/.dev/.beads" > .beads/redirect
exclude="$(git rev-parse --git-path info/exclude)"
grep -qxF '/.beads/redirect' "$exclude" ||
  printf '\n/.beads/redirect\n' >> "$exclude"
br where --json
```

The redirect path is absolute on purpose: helpers that copy ignored files
into new worktrees keep a valid pointer. `.beads/redirect` is
worktree-local (kept in `info/exclude`, not `.gitignore`) and never
committed. The checked-out `dev-notes` worktree must exist for
read/write operations; a `git show` of `issues.jsonl` is only a read-only
fallback, not an active Beads workspace. If the worktree is absent, do not
create a second `.beads/` under `master` or a feature worktree. If a
worktree already has its own `.beads/` database, inspect it before replacing
it with a redirect.

`br init --prefix serp` was run here once to bootstrap the workspace.
The tracked files are `.beads/config.yaml`, `.beads/metadata.json`,
`.beads/.gitignore`, and `.beads/issues.jsonl`. SQLite, lock, sync, and
recovery files are local-only and ignored. A new checkout/worktree
reconstructs its database from versioned JSONL on first access; if needed,
explicitly run `br sync --import-only`.

Before sharing task updates, run `br sync --flush-only`, review the changed
JSONL, and commit it on `dev-notes` separately from implementation
branches. `br` does not commit, push, pull, or merge Git revisions.
Synchronize the `dev-notes` Git branch between machines before
importing fresh JSONL; claims are atomic only for agents sharing the same
SQLite database, not across machines.
