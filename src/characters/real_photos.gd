class_name RealPhotos
extends RefCounted

## Reálné fotky hráčů: "<Jméno Příjmení>.jpg" v DIR a Donů v "don/<Rodina>.jpg".
const DIR := "res://assets/faces_real/"
const DON_PREFIX := "don/"
const DONNA_FAMILIES: Array[String] = ["Melagrana", "Mortifera"]

static var _textures: Dictionary = {}


static func is_donna_family(family: String) -> bool:
	return DONNA_FAMILIES.has(family)


static func get_don_display_name(family: String) -> String:
	return ("Donna " if is_donna_family(family) else "Don ") + family


static func get_don_photo_key(family: String) -> String:
	return DON_PREFIX + family


static func is_don_photo_key(photo_key: String) -> bool:
	return photo_key.begins_with(DON_PREFIX)


static func get_don_family_from_photo_key(photo_key: String) -> String:
	if not is_don_photo_key(photo_key):
		return ""
	return photo_key.substr(DON_PREFIX.length())


static func display_name_for_photo(photo_key: String) -> String:
	if is_don_photo_key(photo_key):
		return get_don_display_name(get_don_family_from_photo_key(photo_key))
	return photo_key


static func has_photo(person: String) -> bool:
	return ResourceLoader.exists(DIR + person + ".jpg")


static func get_texture(person: String) -> Texture2D:
	if not _textures.has(person):
		_textures[person] = load(DIR + person + ".jpg") if has_photo(person) else null
	return _textures[person]


## Všechna jména z poolu, ke kterým existuje fotka (abecedně) + odemčení Donové.
static func list_people(pool: AppearancePool, include_unlocked_dons: bool = true) -> Array[String]:
	var people: Array[String] = []
	for person in pool.male_names + pool.female_names:
		if has_photo(person):
			people.append(person)
	people.sort()
	if include_unlocked_dons:
		var tree := Engine.get_main_loop() as SceneTree
		var progress := tree.root.get_node_or_null("GameProgress") if tree and tree.root else null
		if progress and progress.has_method(&"get_unlocked_dons"):
			var unlocked: Array = progress.call(&"get_unlocked_dons")
			for fam in unlocked:
				var key := get_don_photo_key(str(fam))
				if has_photo(key):
					people.append(key)
	return people


static func make_don_appearance(family: String) -> CharacterAppearance:
	var app := CharacterAppearance.new()
	app.gender = CharacterAppearance.Gender.FEMALE if is_donna_family(family) else CharacterAppearance.Gender.MALE
	app.photo_name = get_don_photo_key(family)
	return app


static func make_appearance(person: String, pool: AppearancePool) -> CharacterAppearance:
	if is_don_photo_key(person):
		return make_don_appearance(get_don_family_from_photo_key(person))
	var app := CharacterAppearance.new()
	app.gender = CharacterAppearance.Gender.FEMALE if pool.female_names.has(person) else CharacterAppearance.Gender.MALE
	app.photo_name = person
	return app
