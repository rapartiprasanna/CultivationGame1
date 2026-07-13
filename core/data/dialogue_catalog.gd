class_name DialogueCatalog
extends RefCounted

## Factory for demo dialogue scripts keyed by narrative_trigger_id.


static func get_script_by_trigger(trigger_id: String) -> DialogueScript:
	match trigger_id:
		"training_grounds_intro":
			return _build_training_grounds_intro()
		"elder_audience":
			return _build_elder_audience()
		_:
			return null


static func _build_training_grounds_intro() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "training_grounds_intro"
	script.display_title = "Training Grounds"
	script.start_line_id = "tg_1"

	script.lines = [
		_line(
			"tg_1",
			"Instructor",
			"neutral",
			"Steady your breath. Cultivation begins with the body before the spirit.",
			"tg_2"
		),
		_line(
			"tg_2",
			"Instructor",
			"stern",
			"Each form you master becomes a weapon when the mountain gate is tested.",
			"tg_3"
		),
		_line_with_choices(
			"tg_3",
			"Instructor",
			"neutral",
			"Will you commit to the morning drills?",
			[
				_choice(
					"drill_yes",
					"I will train until dusk.",
					"",
					_consequence(2, -10, 0, ["trained_morning_drills"])
				),
				_choice(
					"drill_later",
					"Perhaps another day.",
					"",
					_consequence(-1, 0, 0, [])
				),
			]
		),
	]
	return script


static func _build_elder_audience() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "elder_audience"
	script.display_title = "Elder's Pavilion"
	script.start_line_id = "elder_1"

	script.lines = [
		_line(
			"elder_1",
			"Sect Elder",
			"neutral",
			"You stand before the pavilion. Speak carefully — karma remembers what pride forgets.",
			"elder_2"
		),
		_line_with_choices(
			"elder_2",
			"Sect Elder",
			"wise",
			"What do you seek from this mountain?",
			[
				_choice(
					"seek_power",
					"Power enough to never kneel again.",
					"elder_power",
					_consequence(-3, 0, 0, ["chose_power_path"])
				),
				_choice(
					"seek_balance",
					"Balance — strength tempered by restraint.",
					"elder_balance",
					_consequence(3, 5, 0, ["chose_balance_path"])
				),
				_choice(
					"seek_guidance",
					"Only your guidance, Elder.",
					"elder_guidance",
					_consequence(1, 0, 0, ["sought_elder_guidance"])
				),
			]
		),
		_line(
			"elder_power",
			"Sect Elder",
			"stern",
			"Ambition without roots burns out. Still… the mountain may answer you.",
			""
		),
		_line(
			"elder_balance",
			"Sect Elder",
			"wise",
			"A measured heart walks farther than a reckless fist. Remember this when rivals appear.",
			""
		),
		_line(
			"elder_guidance",
			"Sect Elder",
			"neutral",
			"Then listen: train at the grounds, then test yourself at the mountain gate.",
			""
		),
	]
	return script


static func _line(
	line_id: String,
	speaker: String,
	expression: String,
	text: String,
	next_line_id: String
) -> DialogueLine:
	var line := DialogueLine.new()
	line.line_id = line_id
	line.speaker_name = speaker
	line.expression_key = expression
	line.text = text
	line.next_line_id = next_line_id
	return line


static func _line_with_choices(
	line_id: String,
	speaker: String,
	expression: String,
	text: String,
	choices: Array[DialogueChoice]
) -> DialogueLine:
	var line := DialogueLine.new()
	line.line_id = line_id
	line.speaker_name = speaker
	line.expression_key = expression
	line.text = text
	line.choices = choices
	return line


static func _choice(
	choice_id: String,
	text: String,
	next_line_id: String,
	consequence: DialogueConsequence
) -> DialogueChoice:
	var choice := DialogueChoice.new()
	choice.choice_id = choice_id
	choice.text = text
	choice.next_line_id = next_line_id
	choice.consequence = consequence
	return choice


static func _consequence(
	karma_delta: int,
	qi_delta: int,
	cultivation_level_delta: int,
	set_flags: Array[String]
) -> DialogueConsequence:
	var consequence := DialogueConsequence.new()
	consequence.karma_delta = karma_delta
	consequence.qi_delta = qi_delta
	consequence.cultivation_level_delta = cultivation_level_delta
	consequence.set_flags = PackedStringArray(set_flags)
	return consequence
