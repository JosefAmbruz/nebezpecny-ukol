extends Node

signal skill_earned(skill: SkillData, is_first_unlock: bool)

const DEFAULT_SAVE_PATH := "user://game_progress.json"
const SAVE_VERSION := 1
const ANTIHATTRICK_DEATHS_REQUIRED := 3
const DON_CONTRACTS_TO_UNLOCK := 3
const DEFAULT_REGISTRY: SkillRegistry = preload("res://src/skills/default_skill_registry.tres")
const DEFAULT_SKILL_SFX: AudioStream = preload("res://assets/sfx/ui/02_Feedback/success.wav")
const FAMILIES: Array[String] = [
	"Benedetti",
	"Constanza",
	"Fettuccione",
	"Gambino",
	"Longitudo",
	"Melagrana",
	"Mortifera",
	"Quixote",
	"Riccio",
	"Ruvido",
	"Stivali",
	"Vega",
]

@export var registry: SkillRegistry = DEFAULT_REGISTRY
@export var default_skill_sfx: AudioStream = DEFAULT_SKILL_SFX

var save_path: String = DEFAULT_SAVE_PATH

## skill_id (String) -> { "first_achiever": String, "first_achiever_family": String, "unlocked_at": int, "times_earned": int }
var _unlocked_skills: Dictionary = {}
## family_name (String) -> int (celkové body vlivu rodiny)
var _family_bv: Dictionary = {}
## Připraveno pro budoucí persistentní arkádovou tabulku výsledků.
var _leaderboard: Array[Dictionary] = []
## Skrytý režim reálných fotek odemčený 12 kliknutími na logo Ruvido.
var _real_photos_unlocked: bool = false
## Počet splněných úkladných vražd pro Dona dané rodiny v režimu reálných fotek (family -> int).
var _don_contracts_completed: Dictionary = {}
## Odemčení Donové jako hratelné postavy v režimu reálných fotek (family -> true).
var _unlocked_dons: Dictionary = {}

## Stav aktuálního zápasu (resetuje se v begin_match).
var _match_earned_skills: Dictionary = {}
var _pending_match_bv: int = 0
## Počet úmrtí za sebou v aktuálním sezení (pro skill Antihattrick).
var _consecutive_deaths: int = 0


func _ready() -> void:
	load_from_disk(save_path)


func begin_match() -> void:
	_match_earned_skills.clear()
	_pending_match_bv = 0


func get_all_skills() -> Array[SkillData]:
	if not registry:
		return []
	return registry.get_all_skills()


func get_skill(skill_id: StringName) -> SkillData:
	if not registry:
		return null
	return registry.get_skill(skill_id)


func is_skill_unlocked(skill_id: StringName) -> bool:
	return _unlocked_skills.has(String(skill_id))


func is_skill_earned_in_match(skill_id: StringName) -> bool:
	return _match_earned_skills.has(skill_id)


func get_match_earned_skills() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill in _match_earned_skills.values():
		if skill is SkillData:
			result.append(skill)
	return result


func get_first_achiever(skill_id: StringName) -> String:
	var key := String(skill_id)
	if not _unlocked_skills.has(key):
		return ""
	var entry: Variant = _unlocked_skills[key]
	if entry is Dictionary:
		return str(entry.get("first_achiever", ""))
	return ""


func get_times_earned(skill_id: StringName) -> int:
	var key := String(skill_id)
	if not _unlocked_skills.has(key):
		return 0
	var entry: Variant = _unlocked_skills[key]
	if entry is Dictionary:
		return int(entry.get("times_earned", 0))
	return 0


func get_unlocked_count() -> int:
	var count := 0
	for skill in get_all_skills():
		if is_skill_unlocked(skill.id):
			count += 1
	return count


func get_total_skill_count() -> int:
	return get_all_skills().size()


func are_all_skills_unlocked() -> bool:
	var total := get_total_skill_count()
	return total > 0 and get_unlocked_count() >= total


func get_family_bv(family: String) -> int:
	var trimmed := family.strip_edges()
	if trimmed.is_empty():
		return 0
	return int(_family_bv.get(trimmed, 0))


func is_don_unlocked(family: String) -> bool:
	var trimmed := family.strip_edges()
	return not trimmed.is_empty() and bool(_unlocked_dons.get(trimmed, false))


func get_unlocked_dons() -> Array[String]:
	var result: Array[String] = []
	for fam in FAMILIES:
		if is_don_unlocked(fam):
			result.append(fam)
	return result


func get_don_contract_count(family: String) -> int:
	var trimmed := family.strip_edges()
	if trimmed.is_empty():
		return 0
	return int(_don_contracts_completed.get(trimmed, 0))


func record_don_contract_completed(family: String, is_real_photos: bool) -> Dictionary:
	var trimmed := family.strip_edges()
	if trimmed.is_empty() or not is_real_photos:
		return {"unlocked": false, "family": trimmed, "count": get_don_contract_count(trimmed)}
	var count := int(_don_contracts_completed.get(trimmed, 0)) + 1
	_don_contracts_completed[trimmed] = count
	var newly_unlocked := false
	if count >= DON_CONTRACTS_TO_UNLOCK and not bool(_unlocked_dons.get(trimmed, false)):
		_unlocked_dons[trimmed] = true
		newly_unlocked = true
	save_to_disk(save_path)
	return {"unlocked": newly_unlocked, "family": trimmed, "count": count}


func get_all_family_bv() -> Dictionary:
	return _family_bv.duplicate(true)


func get_pending_match_bv() -> int:
	return _pending_match_bv


func get_leaderboard() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry in _leaderboard:
		copy.append(entry.duplicate(true))
	return copy


func get_sorted_player_leaderboard() -> Array[Dictionary]:
	var rows := get_leaderboard()
	rows.sort_custom(_compare_player_rows)
	return rows


func build_player_preview_leaderboard(player_name: String, family: String, score: int, bv_earned: int) -> Dictionary:
	var rows := get_leaderboard()
	var preview := {
		"player_name": _resolve_player_name(player_name),
		"family": _resolve_family(family),
		"score": score,
		"bv_earned": bv_earned,
		"played_at": int(Time.get_unix_time_from_system()) + 1,
		"is_preview": true,
	}
	rows.append(preview)
	rows.sort_custom(_compare_player_rows)
	var preview_index := 0
	for i in range(rows.size()):
		if rows[i].get("is_preview", false):
			preview_index = i
			break
	return {"rows": rows, "preview_index": preview_index}


func get_sorted_family_rankings() -> Array[Dictionary]:
	var seen: Dictionary = {}
	var rows: Array[Dictionary] = []
	for fam in FAMILIES:
		seen[fam] = true
		rows.append({"family": fam, "bv": get_family_bv(fam)})
	for fam in _family_bv.keys():
		var fam_str := str(fam)
		if not fam_str.is_empty() and not seen.has(fam_str):
			rows.append({"family": fam_str, "bv": get_family_bv(fam_str)})
	rows.sort_custom(_compare_family_rows)
	return rows


func get_family_members(family: String) -> Array[Dictionary]:
	var target := family.strip_edges()
	var by_player: Dictionary = {}
	for entry in _leaderboard:
		if str(entry.get("family", "")).strip_edges() != target:
			continue
		var pname := str(entry.get("player_name", PlayerProfile.DEFAULT_NAME))
		var bv := int(entry.get("bv_earned", 0))
		var sc := int(entry.get("score", 0))
		if not by_player.has(pname):
			by_player[pname] = {
				"player_name": pname,
				"total_bv": bv,
				"best_score": sc,
				"runs": 1,
			}
		else:
			var rec: Dictionary = by_player[pname]
			rec["total_bv"] = int(rec["total_bv"]) + bv
			rec["best_score"] = maxi(int(rec["best_score"]), sc)
			rec["runs"] = int(rec["runs"]) + 1
			by_player[pname] = rec

	var members: Array[Dictionary] = []
	for rec in by_player.values():
		members.append(rec)
	members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["total_bv"]) != int(b["total_bv"]):
			return int(a["total_bv"]) > int(b["total_bv"])
		if int(a["best_score"]) != int(b["best_score"]):
			return int(a["best_score"]) > int(b["best_score"])
		return str(a["player_name"]).nocasecmp_to(str(b["player_name"])) < 0
	)
	return members


func discard_pending_match_bv() -> void:
	_pending_match_bv = 0


func reset_consecutive_deaths() -> void:
	_consecutive_deaths = 0


func get_consecutive_deaths() -> int:
	return _consecutive_deaths


func is_real_photos_unlocked() -> bool:
	return _real_photos_unlocked


func unlock_real_photos() -> bool:
	if _real_photos_unlocked:
		return false
	_real_photos_unlocked = true
	save_to_disk(save_path)
	return true


func record_session_death(player_name: String = "", family: String = "") -> Dictionary:
	_consecutive_deaths += 1
	if _consecutive_deaths >= ANTIHATTRICK_DEATHS_REQUIRED:
		_consecutive_deaths = 0
		return try_earn_skill(MatchSkillTracker.SKILL_ANTIHATTRICK, player_name, family)
	return {"earned": false}


## Udělí skill přímo v tabulce po zápase (např. Růžový šál za 1. místo rodiny):
## přičte jeho A$ k právě zapsanému záznamu v leaderboardu a jeho BV rovnou rodině.
func try_award_leaderboard_skill(skill_id: StringName, player_name: String, family: String) -> Dictionary:
	var result := try_earn_skill(skill_id, player_name, family)
	if not result.get("earned", false):
		return result

	var skill: SkillData = result["skill"]
	var effective_family := _resolve_family(family)
	if skill.is_gameplay_skill:
		_pending_match_bv = maxi(0, _pending_match_bv - maxi(0, skill.reward_bv))
		if skill.reward_bv > 0 and not effective_family.is_empty():
			_family_bv[effective_family] = int(_family_bv.get(effective_family, 0)) + skill.reward_bv

	if not _leaderboard.is_empty():
		var last_entry: Dictionary = _leaderboard[-1]
		last_entry["score"] = int(last_entry.get("score", 0)) + skill.reward_money
		last_entry["bv_earned"] = int(last_entry.get("bv_earned", 0)) + skill.reward_bv
		var skills_arr: Array = last_entry.get("skills", [])
		var sid_str := String(skill.id)
		if sid_str not in skills_arr:
			skills_arr.append(sid_str)
		last_entry["skills"] = skills_arr
		_leaderboard[-1] = last_entry

	save_to_disk(save_path)
	return result


static func _compare_player_rows(a: Dictionary, b: Dictionary) -> bool:
	var score_a := int(a.get("score", 0))
	var score_b := int(b.get("score", 0))
	if score_a != score_b:
		return score_a > score_b
	var bv_a := int(a.get("bv_earned", 0))
	var bv_b := int(b.get("bv_earned", 0))
	if bv_a != bv_b:
		return bv_a > bv_b
	return int(a.get("played_at", 0)) < int(b.get("played_at", 0))


static func _compare_family_rows(a: Dictionary, b: Dictionary) -> bool:
	var bv_a := int(a.get("bv", 0))
	var bv_b := int(b.get("bv", 0))
	if bv_a != bv_b:
		return bv_a > bv_b
	return str(a.get("family", "")).nocasecmp_to(str(b.get("family", ""))) < 0


## Pokusí se udělit skill. Vrací slovník s klíčem "earned": bool.
## Pokud se podaří, okamžitě uloží odemknutí do savu, přehraje SFX a emituje skill_earned.
func try_earn_skill(skill_id: StringName, player_name: String = "", family: String = "") -> Dictionary:
	var skill := get_skill(skill_id)
	if not skill:
		return {"earned": false}

	var key := String(skill.id)
	if skill.is_gameplay_skill:
		if _match_earned_skills.has(skill.id):
			return {"earned": false}
		_match_earned_skills[skill.id] = skill
		_pending_match_bv += maxi(0, skill.reward_bv)
	else:
		if _unlocked_skills.has(key):
			return {"earned": false}

	var effective_name := _resolve_player_name(player_name)
	var effective_family := _resolve_family(family)

	var is_first_unlock := not _unlocked_skills.has(key)
	if is_first_unlock:
		_unlocked_skills[key] = {
			"first_achiever": effective_name,
			"first_achiever_family": effective_family,
			"unlocked_at": int(Time.get_unix_time_from_system()),
			"times_earned": 1,
		}
	else:
		var entry: Dictionary = _unlocked_skills[key]
		entry["times_earned"] = int(entry.get("times_earned", 1)) + 1
		_unlocked_skills[key] = entry

	# Neherní skilly nemají konec zápasu, takže jejich BV připíšeme hned při prvním odemknutí.
	if not skill.is_gameplay_skill and skill.reward_bv > 0 and not effective_family.is_empty():
		_family_bv[effective_family] = int(_family_bv.get(effective_family, 0)) + skill.reward_bv

	save_to_disk(save_path)

	var sfx: AudioStream = skill.sfx_override if skill.sfx_override else default_skill_sfx
	if sfx and get_node_or_null("/root/AudioManager"):
		AudioManager.play_sfx(sfx, 0.0, 0.02)

	skill_earned.emit(skill, is_first_unlock)

	return {
		"earned": true,
		"skill": skill,
		"is_first_unlock": is_first_unlock,
		"reward_money": skill.reward_money,
		"reward_bv": skill.reward_bv,
	}


## Připíše na konci zápasu nahromaděné BV ze skillů (a volitelně další BV ze skóre)
## rodině a uloží záznam zápasu pro budoucí persistentní tabulku výsledků.
func commit_match_results(player_name: String, family: String, score: int, extra_bv: int = 0) -> int:
	var effective_name := _resolve_player_name(player_name)
	var effective_family := _resolve_family(family)
	var total_bv := maxi(0, _pending_match_bv + extra_bv)

	if total_bv > 0 and not effective_family.is_empty():
		_family_bv[effective_family] = int(_family_bv.get(effective_family, 0)) + total_bv

	var earned_ids: Array[String] = []
	for sid in _match_earned_skills.keys():
		earned_ids.append(String(sid))

	_leaderboard.append({
		"player_name": effective_name,
		"family": effective_family,
		"score": score,
		"bv_earned": total_bv,
		"skills": earned_ids,
		"played_at": int(Time.get_unix_time_from_system()),
	})

	_pending_match_bv = 0
	save_to_disk(save_path)
	return total_bv


func reset_progress(save: bool = true) -> void:
	_unlocked_skills.clear()
	_family_bv.clear()
	_leaderboard.clear()
	_real_photos_unlocked = false
	_don_contracts_completed.clear()
	_unlocked_dons.clear()
	_match_earned_skills.clear()
	_pending_match_bv = 0
	_consecutive_deaths = 0
	if save:
		save_to_disk(save_path)


func load_from_disk(path: String = save_path) -> void:
	_unlocked_skills.clear()
	_family_bv.clear()
	_leaderboard.clear()
	_real_photos_unlocked = false
	_don_contracts_completed.clear()
	_unlocked_dons.clear()

	if not FileAccess.file_exists(path):
		return

	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return

	var data: Dictionary = parsed
	var raw_skills: Variant = data.get("unlocked_skills", {})
	if raw_skills is Dictionary:
		for k in raw_skills.keys():
			var val: Variant = raw_skills[k]
			if val is Dictionary:
				_unlocked_skills[str(k)] = {
					"first_achiever": str(val.get("first_achiever", PlayerProfile.DEFAULT_NAME)),
					"first_achiever_family": str(val.get("first_achiever_family", "")),
					"unlocked_at": int(val.get("unlocked_at", 0)),
					"times_earned": maxi(1, int(val.get("times_earned", 1))),
				}

	var raw_families: Variant = data.get("family_bv", {})
	if raw_families is Dictionary:
		for fam in raw_families.keys():
			_family_bv[str(fam)] = maxi(0, int(raw_families[fam]))

	var raw_lb: Variant = data.get("leaderboard", [])
	if raw_lb is Array:
		for entry in raw_lb:
			if entry is Dictionary:
				_leaderboard.append(entry.duplicate(true))

	_real_photos_unlocked = bool(data.get("real_photos_unlocked", false))

	var raw_don_contracts: Variant = data.get("don_contracts_completed", {})
	if raw_don_contracts is Dictionary:
		for fam in raw_don_contracts.keys():
			_don_contracts_completed[str(fam)] = maxi(0, int(raw_don_contracts[fam]))

	var raw_unlocked_dons: Variant = data.get("unlocked_dons", [])
	if raw_unlocked_dons is Array:
		for fam in raw_unlocked_dons:
			var s := str(fam).strip_edges()
			if not s.is_empty():
				_unlocked_dons[s] = true


func save_to_disk(path: String = save_path) -> Error:
	var unlocked_dons_list: Array[String] = []
	for fam in _unlocked_dons.keys():
		if bool(_unlocked_dons[fam]):
			unlocked_dons_list.append(str(fam))
	var payload := {
		"version": SAVE_VERSION,
		"unlocked_skills": _unlocked_skills,
		"family_bv": _family_bv,
		"leaderboard": _leaderboard,
		"real_photos_unlocked": _real_photos_unlocked,
		"don_contracts_completed": _don_contracts_completed,
		"unlocked_dons": unlocked_dons_list,
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return OK


func _resolve_player_name(provided: String) -> String:
	var trimmed := provided.strip_edges()
	if not trimmed.is_empty():
		return trimmed
	var profile := PlayerProfile.load_or_create()
	return profile.get_effective_name()


func _resolve_family(provided: String) -> String:
	var trimmed := provided.strip_edges()
	if not trimmed.is_empty():
		return trimmed
	var profile := PlayerProfile.load_or_create()
	return profile.family.strip_edges()
