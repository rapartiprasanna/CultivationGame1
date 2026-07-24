---
name: manifest-bit-slice
description: >-
  Runs CultivationGame1 explore→plan→implement discipline for one bit-sized
  vertical slice from the implementation plan (code + headless seed + manifest
  update). Use when taking the next step, continuing a phase, cutting a
  bit-sized slice, working a Direction/Phase checklist, or parallel
  explore/implement.
---

# Manifest Bit Slice

One vertical slice at a time: **code + headless seed + manifest update**, then
**stop** before the next numbered step.

## Efficiency note

When the slice is already clear, prefer **skill-in-parent** over nested
meta-agents. Spawn explore/implement subagents only for parallel work or when
the parent needs ranked options first.

## Source of work (do not invent scope)

1. `docs/manifest/implementation-plan.md` → **Next Session Starter Tasks**
2. Relevant checklist: `combat-directions.md`, `combat-battle-map-design.md` phases, C-checklists

Pick the next unfinished item. Do not invent scope outside those lists.

## Slice definition

One bit-sized vertical slice includes:

1. **Code** — constrained to the files for that step
2. **Headless seed** — use skill `godot-headless-seeds`
3. **Manifest update** — use skill `update-manifest-after-slice`

**Stop** before the next numbered checklist step.

## Agent modes

| Mode | Behavior |
|------|----------|
| **Explore** | Read-only. Return ranked bit-sized options with key files/seeds. No implementation. |
| **Implement** | Constrained file list. Verify seed before claiming done. |
| **Design-doc-only** | Edit `docs/manifest/*.md` only unless the user asks for code. |

## Protocol

1. Read Next Session + the relevant checklist section
2. State the single slice (one checklist item / numbered step)
3. Implement within the constrained file list
4. Run touched seed + closest regression (`godot-headless-seeds`)
5. Update manifest (`update-manifest-after-slice`)
6. Stop — do not continue to the next numbered step unless asked

## Hard prohibitions

- Do not invent roadmap scope outside the plan / direction docs
- Do not claim done without a passing seed (when code changed)
- Do not start the next numbered step in the same turn unless the user asked
- Explore agents must not write code
