---
name: update-manifest-after-slice
description: >-
  Updates CultivationGame1 manifest docs after shipping a bit-sized feature
  (implementation-plan checklists, Next Session Starter Tasks, New Session
  Context Blurb, architecture only when wiring changes). Use when updating the
  plan, after a slice, refreshing Next Session / context blurb, or marking
  checklist items done.
---

# Update Manifest After Slice

Use after a bit-sized feature ships (code + seeds done). Keep docs current for
the next session — do not invent new roadmap phases.

## Efficiency note

Prefer updating the manifest in the **current agent**. Do not spawn a nested
docs subagent unless the parent is blocked and the user asked for parallel work.

## Touch order

Update only what the slice changed, in this order:

1. **`docs/manifest/implementation-plan.md`** — checkboxes / checklist for the slice
2. **Next Session Starter Tasks** — 2–4 concrete bullets + key files
3. **New Session Context Blurb** — one pasteable block; keep it current
4. **`docs/manifest/architecture.md`** — **only** if layout / wiring / status tables changed
5. **`system-prompt.md` / `combat-directions.md` / design docs** — **only** when **rules/spec** change, not every code slice

## Rules

- **Extend** existing checklists; do **not** invent new roadmap phases
- Mark deprecated paths **explicitly** (e.g. old tile combat engine = archived seeds only)
- Keep Next Session bullets actionable (file paths + verbs), not vague themes
- Context blurb: one block someone can paste into a new chat

## Hard prohibitions

- Do not rewrite the whole plan for a small slice
- Do not touch architecture / design docs when only implementation progressed
- Do not leave Next Session / Context Blurb stale after marking checklist done
