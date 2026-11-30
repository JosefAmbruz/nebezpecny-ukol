class_name SkillData
extends Resource

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var reward_money: int = 0
@export var reward_bv: int = 0
## True = herní skill (lze získat max. 1x za zápas, BV se připisuje na konci zápasu).
## False = neherní skill (např. v menu/editoru postavy, lze získat 1x celkově).
@export var is_gameplay_skill: bool = true
## Volitelný vlastní zvuk při získání; prázdné = výchozí zvuk z GameProgress.
@export var sfx_override: AudioStream


func format_reward_text() -> String:
	var parts := PackedStringArray()
	if reward_money > 0:
		parts.append("+%d A$" % reward_money)
	if reward_bv > 0:
		parts.append("+%d BV" % reward_bv)
	return "  |  ".join(parts)


func format_money_reward_text() -> String:
	if reward_money > 0:
		return "+%d A$" % reward_money
	return ""
