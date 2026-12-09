class_name PlayerProfile
extends Resource

const SAVE_PATH := "user://player_profile.tres"
const DEFAULT_NAME := "Assassin"

@export var player_name: String = ""
@export var family: String = ""
## Vzhled zvolený hráčem; null = náhodný vzhled při každé hře.
@export var appearance: CharacterAppearance
## Režim reálných fotek a fotka, za kterou hráč hraje (jméno souboru bez přípony).
@export var use_real_photos: bool = false
@export var photo_name: String = ""
@export var photo_clothing_color: Color = Color.WHITE


## Vzhled, se kterým hráč hraje v aktuálním režimu (null = náhodný kreslený).
func get_play_appearance(pool: AppearancePool) -> CharacterAppearance:
	if use_real_photos:
		if not RealPhotos.has_photo(photo_name):
			return null
		var photo_app := RealPhotos.make_appearance(photo_name, pool)
		photo_app.clothing_color = photo_clothing_color
		return photo_app
	return appearance


func get_effective_name() -> String:
	var trimmed := player_name.strip_edges()
	return DEFAULT_NAME if trimmed.is_empty() else trimmed


static func load_or_create(path: String = SAVE_PATH) -> PlayerProfile:
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if loaded is PlayerProfile:
			return loaded
	return PlayerProfile.new()


func save_to_disk(path: String = SAVE_PATH) -> Error:
	return ResourceSaver.save(self, path)
