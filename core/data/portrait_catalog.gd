class_name PortraitCatalog
extends RefCounted

## Resolves speaker + expression_key → Texture2D.
## Missing expression variants fall back to the closest available art.

const INSTRUCTOR_DEFAULT: Texture2D = preload("res://assets/art/portraits/instructor1.jpeg")
const ELDER_WISE: Texture2D = preload("res://assets/art/portraits/sect_elder_wise.jpeg")
const ELDER_STERN: Texture2D = preload("res://assets/art/portraits/sect_elder_stern.jpeg")


static func get_portrait(speaker_name: String, expression_key: String) -> Texture2D:
	match speaker_name:
		"Instructor":
			## Only one Instructor texture present; reuse for all expressions.
			return INSTRUCTOR_DEFAULT
		"Sect Elder":
			match expression_key:
				"stern":
					return ELDER_STERN
				_:
					## wise + neutral (and unknown) → wise until more variants exist.
					return ELDER_WISE
		_:
			return null
