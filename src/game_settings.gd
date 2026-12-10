class_name GameSettings
extends RefCounted

const SAVE_PATH := "user://settings.cfg"

const SECTION_AUDIO := "audio"
const SECTION_DISPLAY := "display"
const SECTION_CONTROLS := "controls"
const SECTION_GAMEPLAY := "gameplay"

const AUDIO_BUSES: Array[StringName] = [
	&"Master",
	&"Music",
	&"Ambient",
	&"SFX",
	&"Voice",
]

enum WindowModeOption {
	WINDOWED = 0,
	FULLSCREEN = 1,
	BORDERLESS = 2,
}

enum MobileControlsMode {
	AUTO = 0,
	ON = 1,
	OFF = 2,
}

enum ParryDifficulty {
	BAMBINO = 0,
	NORMAL = 1,
	MAFIA_BOSS = 2,
}

enum AssassinAggression {
	BAMBINO = 0,
	NORMAL = 1,
	MEDUNA = 2,
}

const MATCH_DURATION_OPTIONS: Array[int] = [2, 3, 5]
const ASSASSIN_COUNT_OPTIONS: Array[int] = [8, 12, 16, 20]

var volumes: Dictionary = {
	&"Master": 1.0,
	&"Music": 1.0,
	&"Ambient": 1.0,
	&"SFX": 1.0,
	&"Voice": 1.0,
}

var window_mode: int = WindowModeOption.WINDOWED
var vsync_enabled: bool = true
var mobile_controls_mode: int = MobileControlsMode.AUTO
var dons_enabled: bool = true
var match_duration_minutes: int = 3
var assassin_count: int = 16
var parry_difficulty: int = ParryDifficulty.NORMAL
var assassin_aggression: int = AssassinAggression.NORMAL


func reset_to_defaults() -> void:
	for bus in AUDIO_BUSES:
		volumes[bus] = 1.0
	window_mode = WindowModeOption.WINDOWED
	vsync_enabled = true
	mobile_controls_mode = MobileControlsMode.AUTO
	dons_enabled = true
	match_duration_minutes = 3
	assassin_count = 16
	parry_difficulty = ParryDifficulty.NORMAL
	assassin_aggression = AssassinAggression.NORMAL


func get_volume(bus_name: StringName) -> float:
	return clampf(float(volumes.get(bus_name, 1.0)), 0.0, 1.0)


func set_volume(bus_name: StringName, linear_value: float) -> void:
	volumes[bus_name] = clampf(linear_value, 0.0, 1.0)


static func is_web() -> bool:
	return OS.has_feature("web")


static func is_mobile_native() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios")


func apply_all() -> void:
	for bus in AUDIO_BUSES:
		AudioManager.set_bus_linear_volume(bus, get_volume(bus))
	if not is_web() and not is_mobile_native():
		apply_window_mode(window_mode)
		apply_vsync(vsync_enabled)
	apply_mobile_controls_mode(mobile_controls_mode)


static func apply_mobile_controls_mode(mode: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if not tree or not tree.root:
		return
	var platform_input := tree.root.get_node_or_null("PlatformInput")
	if platform_input and platform_input.has_method("set_mobile_controls_mode"):
		platform_input.set_mobile_controls_mode(mode)


static func apply_window_mode(mode_option: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if is_web():
		if mode_option == WindowModeOption.FULLSCREEN or mode_option == WindowModeOption.BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		return
	match mode_option:
		WindowModeOption.FULLSCREEN:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		WindowModeOption.BORDERLESS:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)


static func apply_vsync(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless" or is_web():
		return
	var mode := DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(mode)


static func load_or_create(path: String = SAVE_PATH) -> GameSettings:
	var settings := GameSettings.new()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return settings

	for bus in AUDIO_BUSES:
		var key := String(bus).to_lower()
		settings.set_volume(bus, float(cfg.get_value(SECTION_AUDIO, key, 1.0)))

	var saved_mode := int(cfg.get_value(SECTION_DISPLAY, "window_mode", WindowModeOption.WINDOWED))
	settings.window_mode = clampi(saved_mode, WindowModeOption.WINDOWED, WindowModeOption.BORDERLESS)
	settings.vsync_enabled = bool(cfg.get_value(SECTION_DISPLAY, "vsync", true))
	var saved_mobile := int(cfg.get_value(SECTION_CONTROLS, "mobile_controls_mode", MobileControlsMode.AUTO))
	settings.mobile_controls_mode = clampi(saved_mobile, MobileControlsMode.AUTO, MobileControlsMode.OFF)
	settings.dons_enabled = bool(cfg.get_value(SECTION_GAMEPLAY, "dons_enabled", true))
	var saved_dur := int(cfg.get_value(SECTION_GAMEPLAY, "match_duration_minutes", 3))
	settings.match_duration_minutes = saved_dur if MATCH_DURATION_OPTIONS.has(saved_dur) else 3
	var saved_count := int(cfg.get_value(SECTION_GAMEPLAY, "assassin_count", 16))
	settings.assassin_count = saved_count if ASSASSIN_COUNT_OPTIONS.has(saved_count) else 16
	var saved_parry := int(cfg.get_value(SECTION_GAMEPLAY, "parry_difficulty", ParryDifficulty.NORMAL))
	settings.parry_difficulty = clampi(saved_parry, ParryDifficulty.BAMBINO, ParryDifficulty.MAFIA_BOSS)
	var saved_aggro := int(cfg.get_value(SECTION_GAMEPLAY, "assassin_aggression", AssassinAggression.NORMAL))
	settings.assassin_aggression = clampi(saved_aggro, AssassinAggression.BAMBINO, AssassinAggression.MEDUNA)
	return settings


static func load_and_apply(path: String = SAVE_PATH) -> GameSettings:
	var settings := load_or_create(path)
	settings.apply_all()
	return settings


func save_to_disk(path: String = SAVE_PATH) -> Error:
	var cfg := ConfigFile.new()
	for bus in AUDIO_BUSES:
		var key := String(bus).to_lower()
		cfg.set_value(SECTION_AUDIO, key, get_volume(bus))
	cfg.set_value(SECTION_DISPLAY, "window_mode", window_mode)
	cfg.set_value(SECTION_DISPLAY, "vsync", vsync_enabled)
	cfg.set_value(SECTION_CONTROLS, "mobile_controls_mode", mobile_controls_mode)
	cfg.set_value(SECTION_GAMEPLAY, "dons_enabled", dons_enabled)
	cfg.set_value(SECTION_GAMEPLAY, "match_duration_minutes", match_duration_minutes)
	cfg.set_value(SECTION_GAMEPLAY, "assassin_count", assassin_count)
	cfg.set_value(SECTION_GAMEPLAY, "parry_difficulty", parry_difficulty)
	cfg.set_value(SECTION_GAMEPLAY, "assassin_aggression", assassin_aggression)
	return cfg.save(path)
