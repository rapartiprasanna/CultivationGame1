class_name CombatVfxLayer
extends Control

## Procedural, asset-free technique effects rendered above CombatGridView.

signal shake_requested(duration_seconds: float, magnitude_pixels: float)

const TILE_STRIDE := 50.0
const TILE_CENTER := Vector2(24.0, 24.0)
const SWING_SECONDS := 0.18
const BEAM_SECONDS := 0.2
const IMPACT_SECONDS := 0.16
const WHIFF_SECONDS := 0.18


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func play_attack_swing(step: CombatPlaybackStep) -> Signal:
	var arc := Polygon2D.new()
	arc.polygon = _build_arc_polygon(22.0 * step.vfx_scale, 7.0 * step.vfx_scale)
	arc.color = step.vfx_color
	arc.position = _tile_center(step.origin_tile)
	arc.rotation = _direction_angle(step.origin_tile, step.tile)
	arc.scale = Vector2.ONE * 0.55
	add_child(arc)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_QUAD)
	tween.tween_property(arc, "scale", Vector2.ONE * 1.15, SWING_SECONDS)
	tween.tween_property(arc, "rotation", arc.rotation + 0.22, SWING_SECONDS)
	tween.tween_property(arc, "modulate:a", 0.0, SWING_SECONDS)
	tween.finished.connect(arc.queue_free, CONNECT_ONE_SHOT)
	return tween.finished


func play_beam_line(step: CombatPlaybackStep) -> Signal:
	var beam := Line2D.new()
	beam.points = PackedVector2Array([
		_tile_center(step.origin_tile),
		_tile_center(step.tile),
	])
	beam.width = 7.0 * step.vfx_scale
	beam.default_color = step.vfx_color
	beam.begin_cap_mode = Line2D.LINE_CAP_ROUND
	beam.end_cap_mode = Line2D.LINE_CAP_ROUND
	beam.gradient = _beam_gradient(step.vfx_color)
	beam.material = _beam_material()
	add_child(beam)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(beam, "width", 2.0, BEAM_SECONDS)
	tween.tween_property(beam, "modulate:a", 0.0, BEAM_SECONDS)
	tween.finished.connect(beam.queue_free, CONNECT_ONE_SHOT)
	return tween.finished


func play_hit_impact(step: CombatPlaybackStep) -> Signal:
	var impact_color := step.vfx_color.lerp(_channel_color(step.damage_channel), 0.25)
	_spawn_impact_particles(step.tile, impact_color, step.vfx_scale)
	_spawn_damage_floater(step.tile, step.damage, impact_color)
	shake_requested.emit(0.12, 2.5)
	return get_tree().create_timer(IMPACT_SECONDS).timeout


func play_miss_whiff(step: CombatPlaybackStep) -> Signal:
	var whiff := Line2D.new()
	var center := _tile_center(step.tile)
	var tangent := Vector2(13.0, -9.0) * step.vfx_scale
	whiff.points = PackedVector2Array([center - tangent, center + tangent])
	whiff.width = 4.0 * step.vfx_scale
	whiff.default_color = step.vfx_color.lerp(Color.WHITE, 0.35)
	whiff.modulate.a = 0.65
	whiff.begin_cap_mode = Line2D.LINE_CAP_ROUND
	whiff.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(whiff)
	_spawn_text(step.tile, "MISS", Color(0.9, 0.9, 0.9, 1.0), 14)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(whiff, "position", Vector2(10.0, -5.0), WHIFF_SECONDS)
	tween.tween_property(whiff, "modulate:a", 0.0, WHIFF_SECONDS)
	tween.finished.connect(whiff.queue_free, CONNECT_ONE_SHOT)
	return tween.finished


func _spawn_impact_particles(tile: Vector2i, color: Color, effect_scale: float) -> void:
	var particles := GPUParticles2D.new()
	particles.position = _tile_center(tile)
	particles.amount = 20
	particles.lifetime = 0.34
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.randomness = 0.35
	particles.texture = _particle_texture()

	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(1.0, 0.0, 0.0)
	process.spread = 180.0
	process.initial_velocity_min = 45.0 * effect_scale
	process.initial_velocity_max = 85.0 * effect_scale
	process.gravity = Vector3(0.0, 70.0, 0.0)
	process.scale_min = 0.7 * effect_scale
	process.scale_max = 1.35 * effect_scale
	process.color = color
	particles.process_material = process
	add_child(particles)
	particles.emitting = true
	get_tree().create_timer(particles.lifetime + 0.1).timeout.connect(
		particles.queue_free,
		CONNECT_ONE_SHOT
	)


func _spawn_damage_floater(tile: Vector2i, damage: int, color: Color) -> void:
	_spawn_text(tile, "-%d" % damage, color.lerp(Color.WHITE, 0.2), 18)


func _spawn_text(tile: Vector2i, text: String, color: Color, font_size: int) -> void:
	var label := Label.new()
	label.text = text
	label.position = _tile_center(tile) + Vector2(-22.0, -28.0)
	label.size = Vector2(44.0, 24.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 22.0, 0.42)
	tween.tween_property(label, "modulate:a", 0.0, 0.42).set_delay(0.1)
	tween.finished.connect(label.queue_free, CONNECT_ONE_SHOT)


func _tile_center(tile: Vector2i) -> Vector2:
	return Vector2(tile) * TILE_STRIDE + TILE_CENTER


func _direction_angle(from_tile: Vector2i, to_tile: Vector2i) -> float:
	var direction := Vector2(to_tile - from_tile)
	if direction.is_zero_approx():
		return 0.0
	return direction.angle()


func _build_arc_polygon(radius: float, thickness: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var segment_count := 10
	for index in segment_count + 1:
		var weight := float(index) / float(segment_count)
		var angle := lerpf(-0.75, 0.75, weight)
		points.append(Vector2.from_angle(angle) * radius)
	for index in range(segment_count, -1, -1):
		var weight := float(index) / float(segment_count)
		var angle := lerpf(-0.75, 0.75, weight)
		points.append(Vector2.from_angle(angle) * (radius - thickness))
	return points


func _beam_gradient(color: Color) -> Gradient:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(color.r, color.g, color.b, 0.15))
	gradient.set_color(1, Color(color.r, color.g, color.b, 0.15))
	gradient.add_point(0.16, color)
	gradient.add_point(0.84, color.lerp(Color.WHITE, 0.25))
	return gradient


func _beam_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode unshaded;
void fragment() {
	float pulse = 0.72 + 0.28 * sin((UV.x * 18.0) - (TIME * 28.0));
	COLOR.a *= pulse;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _particle_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 16
	texture.height = 16
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


func _channel_color(channel: CombatEnums.DamageStatChannel) -> Color:
	match channel:
		CombatEnums.DamageStatChannel.QI:
			return Color(0.25, 0.9, 1.0, 1.0)
		CombatEnums.DamageStatChannel.SOUL:
			return Color(0.78, 0.42, 1.0, 1.0)
		_:
			return Color(1.0, 0.42, 0.2, 1.0)
