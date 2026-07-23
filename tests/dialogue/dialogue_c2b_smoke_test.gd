extends SceneTree

## Headless smoke for C2b dialogue UI hierarchy (scene structure only).
## Avoids typed class_name refs that pull GameStateManager into -s compile order.
## Run: godot --headless -s res://tests/dialogue/dialogue_c2b_smoke_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_textbox_hierarchy())
	failures.append_array(_test_dialogue_scene_shell())
	failures.append_array(_test_combat_overlay_embed())
	if failures.is_empty():
		print("dialogue_c2b_smoke_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("dialogue_c2b_smoke_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_textbox_hierarchy() -> PackedStringArray:
	var failures: PackedStringArray = []
	var packed: PackedScene = load("res://ui/dialogue/dialogue_textbox_view.tscn")
	if packed == null:
		failures.append("dialogue_textbox_view.tscn failed to load")
		return failures

	var textbox: Node = packed.instantiate()
	root.add_child(textbox)

	var center: Node = textbox.find_child("CenterPortrait", true, false)
	var left: Node = textbox.find_child("LeftPortrait", true, false)
	var right: Node = textbox.find_child("RightPortrait", true, false)
	var advance: Node = textbox.find_child("InvisibleAdvanceButton", true, false)
	var body: Node = textbox.find_child("DialogueRichTextLabel", true, false)
	var choices: Node = textbox.find_child("ChoiceContainer", true, false)
	var log_btn: Node = textbox.find_child("LogButton", true, false)
	var auto_btn: Node = textbox.find_child("AutoButton", true, false)
	var skip_btn: Node = textbox.find_child("SkipButton", true, false)
	var save_btn: Node = textbox.find_child("SaveButton", true, false)
	var overlay: Node = textbox.find_child("DialogueOverlay", true, false)

	if center == null or not (center is TextureRect):
		failures.append("CenterPortrait missing")
	if left == null or right == null:
		failures.append("Left/Right portrait slots missing")
	elif left.visible or right.visible:
		failures.append("Left/Right portraits should start hidden")
	if advance == null or not (advance is TextureButton):
		failures.append("InvisibleAdvanceButton missing")
	elif (advance as TextureButton).focus_mode != Control.FOCUS_NONE:
		failures.append("InvisibleAdvanceButton focus_mode should be NONE")
	if body == null or not (body is RichTextLabel):
		failures.append("DialogueRichTextLabel missing")
	elif not (body as RichTextLabel).bbcode_enabled:
		failures.append("DialogueRichTextLabel must have bbcode_enabled")
	if choices == null:
		failures.append("ChoiceContainer missing")
	if log_btn == null or auto_btn == null or skip_btn == null or save_btn == null:
		failures.append("QuickMenu buttons missing")
	elif not (auto_btn as BaseButton).disabled or not (skip_btn as BaseButton).disabled or not (save_btn as BaseButton).disabled:
		failures.append("Auto/Skip/Save stubs must be disabled")
	if overlay == null or not (overlay is CanvasLayer):
		failures.append("DialogueOverlay CanvasLayer missing")
	else:
		## Nested CanvasLayers ignore ancestor hide; hosts must toggle this node directly.
		(overlay as CanvasLayer).visible = false
		if (overlay as CanvasLayer).visible:
			failures.append("DialogueOverlay CanvasLayer.visible should be assignable")
		(overlay as CanvasLayer).visible = true

	textbox.queue_free()
	return failures


func _test_dialogue_scene_shell() -> PackedStringArray:
	var failures: PackedStringArray = []
	var packed: PackedScene = load("res://scenes/dialogue/dialogue_scene.tscn")
	if packed == null:
		failures.append("dialogue_scene.tscn failed to load")
		return failures

	var host: Node = packed.instantiate()
	# Inspect tree without entering tree/_ready (avoids dialogue start).
	var background := host.find_child("BackgroundView", true, false)
	if background == null or not (background is TextureRect):
		failures.append("BackgroundView TextureRect missing")
	elif (background as TextureRect).stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_COVERED:
		failures.append("BackgroundView stretch_mode should be keep aspect covered")

	var view := host.find_child("DialogueTextboxView", true, false)
	if view == null:
		failures.append("DialogueTextboxView instance missing")

	var title := host.find_child("TitleLabel", true, false)
	var leave := host.find_child("LeaveButton", true, false)
	if title == null or leave == null:
		failures.append("Host chrome TitleLabel/LeaveButton missing")

	host.free()
	return failures


func _test_combat_overlay_embed() -> PackedStringArray:
	var failures: PackedStringArray = []
	var packed: PackedScene = load("res://combat/ui/combat_dialogue_overlay.tscn")
	if packed == null:
		failures.append("combat_dialogue_overlay.tscn failed to load")
		return failures

	var overlay: Node = packed.instantiate()
	# Structure-only: do not enter tree (CombatDialogueOverlay._ready needs compiled view script + GSM).
	var view := overlay.find_child("DialogueTextboxView", true, false)
	if view == null:
		failures.append("CombatDialogueOverlay missing DialogueTextboxView")
	var dim := overlay.find_child("Dim", true, false)
	if dim == null:
		failures.append("CombatDialogueOverlay missing Dim")
	var nested := overlay.find_child("DialogueOverlay", true, false)
	if nested == null or not (nested is CanvasLayer):
		failures.append("Combat embed missing nested DialogueOverlay CanvasLayer")

	overlay.free()

	var arena_packed: PackedScene = load("res://combat/scenes/combat_arena.tscn")
	if arena_packed == null:
		failures.append("combat_arena.tscn failed to load")
		return failures
	var arena: Node = arena_packed.instantiate()
	var undo := arena.find_child("UndoButton", true, false)
	var lock_in := arena.find_child("LockInButton", true, false)
	var scroll := arena.find_child("SidebarScroll", true, false)
	if undo == null or lock_in == null:
		failures.append("Combat sidebar missing Undo/Lock In buttons")
	elif scroll != null and scroll.is_ancestor_of(undo):
		failures.append("Undo/Clear must be pinned outside SidebarScroll with Lock In")
	elif lock_in.get_parent() == null or not lock_in.get_parent().is_ancestor_of(undo):
		failures.append("Undo/Clear should be pinned under the same sidebar column as Lock In")
	arena.free()
	return failures
