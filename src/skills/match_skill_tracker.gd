class_name MatchSkillTracker
extends RefCounted

const SKILL_HATTRICK: StringName = &"hattrick"

var hattrick_kills_required: int = 3
var hattrick_window_seconds: float = 10.0

var _assassin_kill_timestamps: Array[float] = []


func _init(window_seconds: float = 10.0, kills_required: int = 3) -> void:
	hattrick_window_seconds = maxf(0.1, window_seconds)
	hattrick_kills_required = maxi(1, kills_required)


func reset() -> void:
	_assassin_kill_timestamps.clear()


## Zaznamená zabití assassina hráčem v daném herním čase (_elapsed_time).
## Vrací pole ID skillů, jejichž podmínka byla tímto zabitím splněna.
func record_assassin_kill(match_time: float) -> Array[StringName]:
	var triggered: Array[StringName] = []
	_assassin_kill_timestamps.append(match_time)

	var cutoff := match_time - hattrick_window_seconds
	while not _assassin_kill_timestamps.is_empty() and _assassin_kill_timestamps[0] < cutoff - 0.0001:
		_assassin_kill_timestamps.remove_at(0)

	if _assassin_kill_timestamps.size() >= hattrick_kills_required:
		triggered.append(SKILL_HATTRICK)

	return triggered
