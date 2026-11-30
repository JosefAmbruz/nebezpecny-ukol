class_name RealPhotos
extends RefCounted

## Reálné fotky hráčů: "<Jméno Příjmení>.jpg" v DIR. Jméno souboru = jméno postavy.
const DIR := "res://assets/faces_real/"

static var _textures: Dictionary = {}


static func has_photo(person: String) -> bool:
	return ResourceLoader.exists(DIR + person + ".jpg")


static func get_texture(person: String) -> Texture2D:
	if not _textures.has(person):
		_textures[person] = load(DIR + person + ".jpg") if has_photo(person) else null
	return _textures[person]


## Všechna jména z poolu, ke kterým existuje fotka (abecedně).
static func list_people(pool: AppearancePool) -> Array[String]:
	var people: Array[String] = []
	for person in pool.male_names + pool.female_names:
		if has_photo(person):
			people.append(person)
	people.sort()
	return people


static func make_appearance(person: String, pool: AppearancePool) -> CharacterAppearance:
	var app := CharacterAppearance.new()
	app.gender = CharacterAppearance.Gender.FEMALE if pool.female_names.has(person) else CharacterAppearance.Gender.MALE
	app.photo_name = person
	return app
