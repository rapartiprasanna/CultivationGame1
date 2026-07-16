class_name DialogueCatalog
extends RefCounted

## Factory for demo dialogue scripts keyed by narrative_trigger_id.


static func get_script_by_trigger(trigger_id: String) -> DialogueScript:
	match trigger_id:
		"training_grounds_intro":
			return _build_training_grounds_intro()
		"training_grounds_night_visit":
			return _build_training_grounds_night_visit()
		"elder_audience":
			return _build_elder_audience()
		"seclusion_meditation":
			return _build_seclusion_meditation()
		"intro_departure":
			return _build_intro_departure()
		"intro_bandit_ambush":
			return _build_intro_bandit_ambush()
		"intro_hide_ending":
			return _build_intro_hide_ending()
		"intro_bandit_victory":
			return _build_intro_bandit_victory()
		"intro_sect_arrival":
			return _build_intro_sect_arrival()
		"intro_bandit_tut_start":
			return _build_intro_bandit_tut_start()
		"intro_bandit_tut_punch":
			return _build_intro_bandit_tut_punch()
		"intro_bandit_tut_block":
			return _build_intro_bandit_tut_block()
		"intro_bandit_tut_free":
			return _build_intro_bandit_tut_free()
		"intro_bandit_tut_rescue":
			return _build_intro_bandit_tut_rescue()
		"intro_bandit_tut_end":
			return _build_intro_bandit_tut_end()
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
					_consequence(2, -10, ["trained_morning_drills"])
				),
				_choice(
					"drill_later",
					"Perhaps another day.",
					"",
					_consequence(-1, 0, [])
				),
			]
		),
	]
	return script


static func _build_training_grounds_night_visit() -> DialogueScript:
	## MasterChronicle "instructor_night_visit" (Calendar / Chronicle demo slice, C4):
	## fires instead of the regular training beat once the calendar rolls into its
	## trigger window (day 2-6) at training_grounds.
	var script := DialogueScript.new()
	script.id = "training_grounds_night_visit"
	script.display_title = "A Lantern on the Training Grounds"
	script.start_line_id = "tgn_1"

	var last := _line(
		"tgn_2",
		"Instructor",
		"stern",
		"Discipline after dark is worth more than a season of daylight drills. Keep this.",
		""
	)
	last.consequence = _consequence(1, 0, ["completed_night_training_visit"])
	last.consequence.spirit_delta = 1

	script.lines = [
		_line(
			"tgn_1",
			"Instructor",
			"neutral",
			"You find a lantern still burning at the training grounds — [playerName], why are you here so late?",
			"tgn_2"
		),
		last,
	]
	return script


static func _build_seclusion_meditation() -> DialogueScript:
	## Seclusion cutscene (system-prompt.md §6.6 step 1): a short beat + stat bump,
	## regardless of how many days GameStateManager.commit_seclusion advanced.
	var script := DialogueScript.new()
	script.id = "seclusion_meditation"
	script.display_title = "Closed-Door Cultivation"
	script.start_line_id = "sec_1"

	var last := _line(
		"sec_2",
		"Narrator",
		"neutral",
		"Qi settles deeper into your meridians. When you open your eyes, the days outside have already passed.",
		""
	)
	last.consequence = _consequence(0, 0, [])
	last.consequence.spirit_delta = 2
	last.consequence.willpower_delta = 1

	script.lines = [
		_line(
			"sec_1",
			"Narrator",
			"neutral",
			"You seal the chamber door and let the outside world fall away.",
			"sec_2"
		),
		last,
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
			"elder_2",
			"",
			"chose_power_path",
			"elder_1_power"
		),
		_line(
			"elder_1_power",
			"Sect Elder",
			"stern",
			"You return with fire still in your eyes. Ambition again, disciple? Speak — karma still listens.",
			"elder_2",
			"chose_power_path"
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
					_consequence(-3, 0, ["chose_power_path"])
				),
				_choice(
					"seek_balance",
					"Balance — strength tempered by restraint.",
					"elder_balance",
					_consequence(3, 5, ["chose_balance_path"])
				),
				_choice(
					"seek_guidance",
					"Only your guidance, Elder.",
					"elder_guidance",
					_consequence(1, 0, ["sought_elder_guidance"])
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


static func _build_intro_departure() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_departure"
	script.display_title = "Leaving Home"
	script.start_line_id = "dep_1"

	var name_line := _line(
		"dep_1",
		"Senior Escort",
		"stern",
		"So you are the kid coming with us. What's your name?",
		"dep_2"
	)
	name_line.is_name_input = true

	script.lines = [
		name_line,
		_line(
			"dep_2",
			"Senior Escort",
			"neutral",
			"C'mon [playerName], it's time to go.",
			"dep_3"
		),
		_line_with_choices(
			"dep_3",
			"Senior Escort",
			"neutral",
			"The carriage won't wait forever.",
			[
				_choice(
					"board_carriage",
					"Get into the carriage",
					"",
					_dialogue_chain("intro_bandit_ambush")
				),
			]
		),
	]
	return script


static func _build_intro_bandit_ambush() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_bandit_ambush"
	script.display_title = "Bandit Ambush"
	script.start_line_id = "amb_1"

	script.lines = [
		_line(
			"amb_1",
			"Senior Escort",
			"stern",
			"Wheels stop. Shouting outside — bandits on the road.",
			"amb_2"
		),
		_line(
			"amb_2",
			"Senior Escort",
			"stern",
			"Stay sharp. The others are moving to fight.",
			"amb_3"
		),
		_line_with_choices(
			"amb_3",
			"Senior Escort",
			"stern",
			"What will you do, [playerName]?",
			[
				_choice(
					"hide",
					"Hide",
					"",
					_consequence_with_dialogue(-2, 0, ["hid_from_bandits"], "intro_hide_ending")
				),
				_choice(
					"fight",
					"Fight with the others",
					"",
					_combat_then_dialogue("intro_bandit_tutorial", "intro_bandit_victory")
				),
			]
		),
	]
	return script


static func _build_intro_hide_ending() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_hide_ending"
	script.display_title = "Aftermath"
	script.start_line_id = "hide_1"

	var last := _line(
		"hide_3",
		"Narrator",
		"neutral",
		"You return to the village alone. The road to the sect unravels behind you.",
		""
	)
	last.consequence = _return_to_menu_consequence()

	script.lines = [
		_line(
			"hide_1",
			"Narrator",
			"neutral",
			"Steel rings. Voices shout. When the dust settles, the bandits are gone — and so is your chance.",
			"hide_2"
		),
		_line(
			"hide_2",
			"Senior Escort",
			"stern",
			"Go home. The path to immortality is not for the faint of heart.",
			"hide_3"
		),
		last,
	]
	return script


static func _build_intro_bandit_victory() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_bandit_victory"
	script.display_title = "Road Cleared"
	script.start_line_id = "vic_1"

	script.lines = [
		_line(
			"vic_1",
			"Senior Escort",
			"neutral",
			"Hah. Not bad for a village recruit, [playerName].",
			"vic_2",
			"",
			"bandit_rescue_intervened",
			"vic_1_rescue"
		),
		_line(
			"vic_1_rescue",
			"Senior Escort",
			"stern",
			"You're still standing. Next time finish the swing yourself — I won't always be there.",
			"vic_2",
			"bandit_rescue_intervened"
		),
		_line(
			"vic_2",
			"Junior Disciple",
			"neutral",
			"You actually fought… That was brave.",
			"vic_3"
		),
		_line(
			"vic_3",
			"Senior Escort",
			"neutral",
			"Carriage moves. Sect mountain's waiting.",
			"",
			"",
			"",
			"",
			_dialogue_chain("intro_sect_arrival")
		),
	]
	return script


static func _build_intro_sect_arrival() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_sect_arrival"
	script.display_title = "Sect Arrival"
	script.start_line_id = "arr_1"

	script.lines = [
		_line(
			"arr_1",
			"Narrator",
			"neutral",
			"Mist parts. The sect mountain rises like a blade against the sky.",
			"arr_2"
		),
		_line(
			"arr_2",
			"Sect Elder",
			"wise",
			"Another hopeful climbs our gate. [playerName] — step forward.",
			"arr_3"
		),
		_line_with_choices(
			"arr_3",
			"Sect Elder",
			"stern",
			"Why seek the immortal path?",
			[
				_choice(
					"exam_power",
					"To claim strength no one can take from me.",
					"arr_power",
					_consequence(-2, 0, ["chose_power_path"])
				),
				_choice(
					"exam_balance",
					"To grow without trampling those beside me.",
					"arr_balance",
					_consequence(3, 0, ["chose_balance_path"])
				),
				_choice(
					"exam_duty",
					"To repay those who brought me this far.",
					"arr_duty",
					_consequence(2, 0, ["chose_duty_path"])
				),
			]
		),
		_line(
			"arr_power",
			"Sect Elder",
			"stern",
			"Ambition burns bright. See that it does not burn you.",
			"arr_end"
		),
		_line(
			"arr_balance",
			"Sect Elder",
			"wise",
			"Restraint is a blade of its own. Remember this on the mountain.",
			"arr_end"
		),
		_line(
			"arr_duty",
			"Sect Elder",
			"neutral",
			"Debts kept honestly weigh less than power grasped alone.",
			"arr_end"
		),
		_line(
			"arr_end",
			"Sect Elder",
			"wise",
			"You may enter. Train. Listen. Survive.",
			"",
			"",
			"",
			"",
			_consequence(0, 0, ["arrived_at_sect"])
		),
	]
	return script


static func _build_intro_bandit_tut_start() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_bandit_tut_start"
	script.display_title = "Tutorial"
	script.start_line_id = "t1"
	script.lines = [
		_line(
			"t1",
			"Senior Escort",
			"stern",
			"Listen up! Each turn you spend Points. Start simple — queue Walk and close the gap!",
			""
		),
	]
	return script


static func _build_intro_bandit_tut_punch() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_bandit_tut_punch"
	script.display_title = "Tutorial"
	script.start_line_id = "t1"
	script.lines = [
		_line(
			"t1",
			"Senior Escort",
			"stern",
			"Good. Punch winds up before it hits — queue a Punch this turn!",
			""
		),
	]
	return script


static func _build_intro_bandit_tut_block() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_bandit_tut_block"
	script.display_title = "Tutorial"
	script.start_line_id = "t1"
	script.lines = [
		_line(
			"t1",
			"Senior Escort",
			"neutral",
			"Blocks chain into a wider window. Queue Block — and remember Defensive fills leftovers with Block!",
			""
		),
	]
	return script


static func _build_intro_bandit_tut_free() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_bandit_tut_free"
	script.display_title = "Tutorial"
	script.start_line_id = "t1"
	script.lines = [
		_line(
			"t1",
			"Senior Escort",
			"neutral",
			"That's the basics. Finish this dog before he remembers how to swing.",
			""
		),
	]
	return script


static func _build_intro_bandit_tut_rescue() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_bandit_tut_rescue"
	script.display_title = "Tutorial"
	script.start_line_id = "t1"
	var line := _line(
		"t1",
		"Senior Escort",
		"stern",
		"Heads up! I've got this one — stay conscious, [playerName]!",
		""
	)
	line.consequence = _consequence(0, 0, ["bandit_rescue_intervened"])
	script.lines = [line]
	return script


static func _build_intro_bandit_tut_end() -> DialogueScript:
	var script := DialogueScript.new()
	script.id = "intro_bandit_tut_end"
	script.display_title = "Tutorial"
	script.start_line_id = "t1"
	var line := _line(
		"t1",
		"Senior Escort",
		"neutral",
		"Road's clear. You learned something today — don't forget it on the mountain.",
		""
	)
	line.consequence = _consequence_affection(
		1,
		0,
		["completed_combat_tutorial", "fought_the_bandits"],
		1
	)
	script.lines = [line]
	return script


static func _line(
	line_id: String,
	speaker: String,
	expression: String,
	text: String,
	next_line_id: String,
	required_flag: String = "",
	blocked_by_flag: String = "",
	unavailable_next_line_id: String = "",
	consequence: DialogueConsequence = null
) -> DialogueLine:
	var line := DialogueLine.new()
	line.line_id = line_id
	line.speaker_name = speaker
	line.expression_key = expression
	line.text = text
	line.next_line_id = next_line_id
	line.required_flag = required_flag
	line.blocked_by_flag = blocked_by_flag
	line.unavailable_next_line_id = unavailable_next_line_id
	line.consequence = consequence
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
	set_flags: Array[String]
) -> DialogueConsequence:
	var consequence := DialogueConsequence.new()
	consequence.karma_delta = karma_delta
	consequence.qi_delta = qi_delta
	consequence.set_flags = PackedStringArray(set_flags)
	return consequence


static func _consequence_affection(
	karma_delta: int,
	qi_delta: int,
	set_flags: Array[String],
	affection_delta: int
) -> DialogueConsequence:
	var consequence := _consequence(karma_delta, qi_delta, set_flags)
	consequence.escort_disciple_affection_delta = affection_delta
	return consequence


static func _dialogue_chain(next_script_id: String) -> DialogueConsequence:
	var consequence := DialogueConsequence.new()
	consequence.next_dialogue_script_id = next_script_id
	return consequence


static func _consequence_with_dialogue(
	karma_delta: int,
	qi_delta: int,
	set_flags: Array[String],
	next_script_id: String
) -> DialogueConsequence:
	var consequence := _consequence(karma_delta, qi_delta, set_flags)
	consequence.next_dialogue_script_id = next_script_id
	return consequence


static func _combat_then_dialogue(encounter_id: String, next_script_id: String) -> DialogueConsequence:
	var consequence := DialogueConsequence.new()
	consequence.start_combat_encounter_id = encounter_id
	consequence.next_dialogue_script_id = next_script_id
	return consequence


static func _return_to_menu_consequence() -> DialogueConsequence:
	var consequence := DialogueConsequence.new()
	consequence.return_to_main_menu = true
	return consequence
