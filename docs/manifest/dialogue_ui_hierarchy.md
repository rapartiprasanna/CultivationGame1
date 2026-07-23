# Godot 4 Dialogue UI Node Hierarchy Blueprint

This document defines the strict scene layout tree for the Visual Novel Dialogue layer. The AI assistant must construct the UI according to this hierarchy to ensure anchor scalability across various monitor resolutions. All scripts attached to this view must treat it as a "Thin View," handling presentation only.

## 1. Scene Tree Structure

- **`DialogueScene`** (`Control` Node - Root)
  - *Purpose*: Main viewport container. Set Layout to "Full Rect".
  
  - **`BackgroundView`** (`TextureRect`)
    - *Purpose*: Displays static location artwork (e.g., Sect Mountain).
    - *Settings*: Expand Mode = `Ignore (Symmetric)`, Stretch Mode = `Keep Aspect Covered`, Anchor = "Full Rect".
    
  - **`PortraitContainer`** (`Control`)
    - *Purpose*: Groups and aligns active character images.
    - *Settings*: Anchor = "Bottom Center" or "Full Rect" with margins.
    - **`LeftPortrait`** (`TextureRect`)
    - **`CenterPortrait`** (`TextureRect`)
    - **`RightPortrait`** (`TextureRect`)
      - *Portrait Settings*: Expand Mode = `Fit Centered`, Stretch Mode = `Keep Aspect Centered`. Character expressions change via instant texture swapping in code.

  - **`InvisibleAdvanceButton`** (`TextureButton`)
    - *Purpose*: Catch mouse clicks anywhere on screen to advance dialogue lines.
    - *Settings*: Anchor = "Full Rect", Texture = Null (Invisible), Focus Mode = None. Must be ordered *below* portraits but *above* choice overlays.

  - **`DialogueOverlay`** (`CanvasLayer`)
    - *Purpose*: Guarantees all user interface panels render cleanly on top of 2D character sprites and backgrounds.
    
    - **`TextBoxContainer`** (`PanelContainer`)
      - *Purpose*: The main visual box housing text. Anchored to "Bottom Wide".
      - *Settings*: Apply a `MarginContainer` inside for padding (20px to 40px inner margins) to prevent text from hitting the borders.
      - **`SpeakerNameLabel`** (`Label`)
        - *Purpose*: Displays the name of the active speaker. Placed top-left of the textbox.
      - **`DialogueRichTextLabel`** (`RichTextLabel`)
        - *Purpose*: Displays text processing line by line. 
        - *Settings*: **Must enable BBCode** (`bbcode_enabled = true`). Scroll Active = `false`.

    - **`ChoiceContainer`** (`VBoxContainer`)
      - *Purpose*: Populates interactive branching options dynamically. Hidden by default.
      - *Settings*: Anchored to "Center". Alignment = Center. Buttons are instantiated via code scripts based on story data nodes.

    - **`QuickMenu`** (`HBoxContainer`)
      - *Purpose*: Small utility row for game states. Anchored to "Bottom Right" or placed directly underneath the TextBoxContainer.
      - **`LogButton`** (`Button`) - Opens history log.
      - **`AutoButton`** (`Button`) - Toggles automatic text progression.
      - **`SkipButton`** (`Button`) - Toggles fast text skipping.
      - **`SaveButton`** (`Button`) - Opens save state manager.

## 2. Technical UI Guidelines for the AI
- **Separation of Concerns**: Never hardcode story text arrays directly inside scripts attached to these nodes. The root `DialogueScene` controller should only receive strings and choice data structures pushed by the `GameStateManager` global autoload.
- **Aspect Ratio Safety**: Use Godot 4's modern anchor layout presets to ensure that changing window scaling from 16:9 to windowed boxes never compresses the text boxes or crops off character portrait heads.
- **Input Blocking**: Ensure the `ChoiceContainer` buttons catch mouse focus properly when visible, preventing clicks on the `InvisibleAdvanceButton` behind them from advancing the text line when a choice is active.

## 3. Status vs project

**Canonical target** shipped in Phase **C2b** (see `implementation-plan.md`). Playback logic stays in `DialoguePlaybackController` (C2); this document is the presentation shell only.

| Area | C2b status | Notes |
|------|------------|-------|
| Scene tree | ✅ `dialogue_scene` + `dialogue_textbox_view` match §1 | Combat interludes embed the shared textbox/portrait/choice surface via `CombatDialogueOverlay` |
| Advance / choices | ✅ `InvisibleAdvanceButton` + choice focus blocking | Choices centered; advance ignored while choices visible |
| Text body | ✅ `bbcode_enabled = true`; scroll off | Typewriter via `visible_characters` |
| Log | ✅ QuickMenu `LogButton` → backlog | Full-scene Leave remains host chrome |
| Auto / Skip / Save | ✅ Visible stubs (disabled) | Full behavior → Phase D; combat hides Save + Log |
| Portraits | ✅ L/C/R slots; demo drives **Center** only | Multi-slot staging → Phase D |
| Background | ✅ `BackgroundView` keep-aspect-covered | Full-scene uses `sect_mountain.png`; per-script backgrounds → Phase D |

**Smoke:** `tests/dialogue/dialogue_c2b_smoke_test.gd`
