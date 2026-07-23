extends SceneTree

## Headless runtime smoke test for procedural VFX node construction and tweens.
## Run: godot --headless -s res://tests/combat/combat_vfx_seed_test.gd

const VFX_SCENE: PackedScene = preload("res://combat/vfx/combat_vfx_layer.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var layer := VFX_SCENE.instantiate()
	root.add_child(layer)

	var punch := ActionLibrary.create_punch()
	var beam := ActionLibrary.create_beam()
	layer.play_attack_swing(
		CombatPlaybackStep.make_attack_swing(
			"player",
			"enemy",
			Vector2i(1, 1),
			Vector2i(2, 1),
			punch
		)
	)
	layer.play_beam_line(
		CombatPlaybackStep.make_beam_line(
			"player",
			Vector2i(1, 1),
			Vector2i(5, 1),
			beam
		)
	)
	layer.play_hit_impact(
		CombatPlaybackStep.make_hit_impact(
			"enemy",
			Vector2i(2, 1),
			12,
			CombatEnums.DamageStatChannel.PHYSICAL,
			punch,
			"hit"
		)
	)
	layer.play_miss_whiff(
		CombatPlaybackStep.make_miss_whiff(
			"player",
			Vector2i(1, 1),
			Vector2i(2, 1),
			punch,
			"miss"
		)
	)

	await create_timer(0.55).timeout
	print("combat_vfx_seed_test: PASS")
	quit(0)
