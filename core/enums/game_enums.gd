class_name GameEnums
extends RefCounted


enum GameScene {
	MAIN_MENU,
	HOME_HUB,
	DIALOGUE,
	COMBAT,
}


## What a hub hotspot launches when pressed.
enum HubContentType {
	DIALOGUE,
	COMBAT,
	SHOP,
	## Closed-door cultivation: advances the calendar directly (no event scan) then
	## plays a short narrative beat. See system-prompt.md §6.6 step 1.
	SECLUSION,
}

## Calendar / Chronicle event color-coding (system-prompt.md §6.5, §6.7).
enum ChronicleEventType {
	MAIN,
	MINOR,
	SIDE_STORY,
	NPC_DATE,
}
