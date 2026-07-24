# Cultivation Game — Manifest

Design docs and AI context for CultivationGame1. The playable Godot project is the **repo root** (`../../`).

| Doc | Role |
|-----|------|
| [system-prompt.md](system-prompt.md) | Full project manifest, architecture rules, combat spec (§4), calendar (§6) |
| [architecture.md](architecture.md) | Godot layout, patterns, wired vs stub |
| [implementation-plan.md](implementation-plan.md) | Completed work, phased roadmap, next tasks |
| [dialogue_ui_hierarchy.md](dialogue_ui_hierarchy.md) | Canonical VN dialogue scene tree (thin view); C2b target |
| [combat-directions.md](combat-directions.md) | Combat redesign decision record: Direction 1/C5b, Direction 2 spec, §4.11 grid-vs-open reassessment, archived alternatives |
| [combat-battle-map-design.md](combat-battle-map-design.md) | Size-agnostic battle map + drag-pan design (viewport ≠ map); rooms/pathways; phased S/M/L — design only |
| [expansion-guide.md](expansion-guide.md) | How to add dialogue, characters, hub spots, techniques, flags |
| [cultivation_progression_system.md](cultivation_progression_system.md) | Realm curve + damage mitigation design |

## Local Godot executable

On the current development Mac, Godot 4.6.3 is installed outside `PATH` at:

```text
/Users/prasannaraparti/Downloads/Godot.app/Contents/MacOS/Godot
```

Use the absolute path for headless seeds, for example:

```bash
"/Users/prasannaraparti/Downloads/Godot.app/Contents/MacOS/Godot" --headless -s res://tests/combat/combat_resolution_seed_test.gd
```

This is machine-local tooling information, not a portable project requirement.
