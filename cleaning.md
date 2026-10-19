# `.dev/` cleanup

Procedure for consolidating `.dev/`. This file is control metadata: never edit, move, archive, merge, or promote it during a cleanup.

`.dev/` is deliberately messy scratch space. Cleanup isn't about making it pristine: cut noise, keep useful unresolved context, and move mature knowledge to where it belongs.

Each note also belongs in the directory for its kind, per the layout contract in `INDEX.md`: plans in `plans/`, dated outputs in `reports/`, cached or derived material in `references/`. Only control files and aggregators stay at the root.

## Procedure

1. Read the notes first. Don't assume any are current, correct, or independent.
1. Move any stray file into its kind directory and give it a canonical name — `plans/plan-<slug>.md`, `reports/<kind>-<slug>-<YYYY-MM-DD>.<ext>`, `references/<origin>-<topic>.<ext>` — before sorting its content.
1. Merge duplicates, keeping the clearest, best-supported wording.
1. Drop superseded conclusions. If a disagreement or uncertainty is still open, say so explicitly.
1. Sort each durable item into a destination below.
1. After promoting an item, delete the scratch copy, or leave a one-line pointer if it's still useful.
1. Update `INDEX.md` and any affected per-directory `README.md`/`INDEX.md` after changes

The result should be smaller and easier to navigate, not necessarily empty.

## Destinations

- **Stay in `.dev/`**: anything temporary, incomplete, uncertain, task-specific, or exploratory (active TODOs, tentative findings, partial plans, debug notes, open questions), placed in the kind directory that matches it.
- **`docs/` (specs, ADRs)**: durable shared knowledge that needs explanation, rationale, or examples. Follow the repo's existing docs layout; don't invent a new one.
- **`AGENTS.md`**: short, verified, repo-specific facts that change future decisions (non-obvious invariants, operational constraints, gotchas). If the full explanation belongs in docs, put only the consequence or a pointer here. Consolidating an already-established fact is fine to do autonomously; creating new policy, conventions, or architecture decisions is not.
- **`AGENTS.local.md`**: my personal preferences, project-local overrides, and tooling. Never a private copy of project docs.
- **Discard**: duplicated, obsolete, disproven, finished, or cheaper to rediscover than to maintain. Move under `.dev/archive/<kind>/` (date-first filename, mirroring the active kind directory) only if the history itself has expected future value.

## Verify before promoting

Notes are claims, not authority. Check against code, tests, config, docs, or history before promoting anything. If you can't confirm it, keep it in `.dev/` and record the uncertainty. If the evidence contradicts existing docs, surface the conflict; don't quietly rewrite one side.

Each fact gets one authoritative home.
