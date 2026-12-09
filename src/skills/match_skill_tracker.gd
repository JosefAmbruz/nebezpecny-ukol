class_name MatchSkillTracker
extends RefCounted

const SKILL_HATTRICK: StringName = &"hattrick"
const SKILL_JEDNIM_VRZEM: StringName = &"jednim_vrzem"
const SKILL_TUHY_KORINEK: StringName = &"tuhy_korinek"
const SKILL_HON_NA_CARODEJNICE: StringName = &"hon_na_carodejnice"
const SKILL_DARWINOVA_CENA: StringName = &"darwinova_cena"
const SKILL_HAPPY_HOURS: StringName = &"happy_hours"
const SKILL_CHAMELEON: StringName = &"chameleon"
const SKILL_CO_SI_NEUDELAS_SAM: StringName = &"co_si_neudelas_sam"
const SKILL_ASSASSIN_PACIFISTA: StringName = &"assassin_pacifista"
const SKILL_RUZOVY_SAL: StringName = &"ruzovy_sal"
const SKILL_KLAPZUBOVA_JEDENACTKA: StringName = &"klapzubova_jedenactka"
const SKILL_FANTASTICKA_CTYRKA: StringName = &"fantasticka_ctyrka"
const SKILL_KLASIK: StringName = &"klasik"
const SKILL_EXPANZE_ZLOCINU: StringName = &"expanze_zlocinu"
const SKILL_LA_VENDETTA: StringName = &"la_vendetta"
const SKILL_ANTIHATTRICK: StringName = &"antihattrick"

var hattrick_kills_required: int = 3
var hattrick_window_seconds: float = 10.0
var jednim_vrzem_kills_required: int = 2
var jednim_vrzem_window_seconds: float = 4.0
var tuhy_korinek_defenses_required: int = 3
var la_vendetta_window_seconds: float = 10.0
var fantasticka_ctyrka_kills_required: int = 4
var total_levels_required: int = 3
var edge_kill_buffer: float = 2.0

var _assassin_kill_timestamps: Array[float] = []
var _successful_defenses: int = 0
var _defended_attackers: Dictionary = {} # attacker_id (StringName) -> float (match_time)
var _kill_levels: Dictionary = {} # level_id (int) -> true
var _kills_since_mobile_open: int = 0


func _init(window_seconds: float = 10.0, kills_required: int = 3) -> void:
	hattrick_window_seconds = maxf(0.1, window_seconds)
	hattrick_kills_required = maxi(1, kills_required)


func reset() -> void:
	_assassin_kill_timestamps.clear()
	_successful_defenses = 0
	_defended_attackers.clear()
	_kill_levels.clear()
	_kills_since_mobile_open = 0


func record_mobile_opened() -> void:
	_kills_since_mobile_open = 0


func record_defense_success(attacker_id: StringName, match_time: float) -> Array[StringName]:
	var triggered: Array[StringName] = []
	_successful_defenses += 1
	if attacker_id != &"":
		_defended_attackers[attacker_id] = match_time
	if _successful_defenses >= tuhy_korinek_defenses_required:
		triggered.append(SKILL_TUHY_KORINEK)
	return triggered


## Zaznamená zabití assassina hráčem v daném herním čase (_elapsed_time).
## Vrací pole ID skillů, jejichž podmínka byla tímto zabitím splněna.
func record_assassin_kill(match_time: float, context: Dictionary = {}) -> Array[StringName]:
	var triggered: Array[StringName] = []
	_assassin_kill_timestamps.append(match_time)

	var max_window := maxf(hattrick_window_seconds, jednim_vrzem_window_seconds)
	var cutoff := match_time - max_window
	while not _assassin_kill_timestamps.is_empty() and _assassin_kill_timestamps[0] < cutoff - 0.0001:
		_assassin_kill_timestamps.remove_at(0)

	if _count_kills_within(match_time, hattrick_window_seconds) >= hattrick_kills_required:
		triggered.append(SKILL_HATTRICK)

	if _count_kills_within(match_time, jednim_vrzem_window_seconds) >= jednim_vrzem_kills_required:
		triggered.append(SKILL_JEDNIM_VRZEM)

	_kills_since_mobile_open += 1
	if _kills_since_mobile_open >= fantasticka_ctyrka_kills_required:
		triggered.append(SKILL_FANTASTICKA_CTYRKA)

	if context.has("level_id"):
		_kill_levels[int(context["level_id"])] = true
		if _kill_levels.size() >= total_levels_required:
			triggered.append(SKILL_KLAPZUBOVA_JEDENACTKA)

	if context.has("victim_x") and context.has("world_min_x") and context.has("world_max_x"):
		var vx := float(context["victim_x"])
		var min_x := float(context["world_min_x"])
		var max_x := float(context["world_max_x"])
		if vx <= min_x + edge_kill_buffer or vx >= max_x - edge_kill_buffer:
			triggered.append(SKILL_EXPANZE_ZLOCINU)

	if context.has("victim_id"):
		var vid: StringName = context["victim_id"]
		if vid != &"" and _defended_attackers.has(vid):
			var defended_at := float(_defended_attackers[vid])
			if match_time - defended_at <= la_vendetta_window_seconds + 0.0001:
				triggered.append(SKILL_LA_VENDETTA)

	if bool(context.get("is_top_killer_witch_hunt", false)):
		triggered.append(SKILL_HON_NA_CARODEJNICE)

	if bool(context.get("quest_completed", false)) and bool(context.get("killed_all_assassins", false)):
		triggered.append(SKILL_CO_SI_NEUDELAS_SAM)

	return triggered


func record_quest_completed(match_time: float, match_duration: float) -> Array[StringName]:
	var triggered: Array[StringName] = []
	if match_duration > 0.0 and match_time <= match_duration / 3.0 + 0.001:
		triggered.append(SKILL_HAPPY_HOURS)
	return triggered


func evaluate_survival_skills(
	quest_completed: bool,
	player_kills: int,
	total_assassins: int,
	use_real_photos: bool,
	finished_early: bool,
	match_time: float,
	match_duration: float
) -> Array[StringName]:
	var triggered: Array[StringName] = []
	if quest_completed and total_assassins > 0 and player_kills >= total_assassins:
		triggered.append(SKILL_CO_SI_NEUDELAS_SAM)
	if quest_completed and match_duration > 0.0 and match_time <= match_duration / 3.0 + 0.001:
		triggered.append(SKILL_HAPPY_HOURS)
	if not finished_early and quest_completed and player_kills == 0:
		triggered.append(SKILL_ASSASSIN_PACIFISTA)
	if use_real_photos:
		triggered.append(SKILL_KLASIK)
	return triggered


func _count_kills_within(match_time: float, window: float) -> int:
	var count := 0
	var min_t := match_time - window - 0.0001
	for t in _assassin_kill_timestamps:
		if t >= min_t:
			count += 1
	return count
