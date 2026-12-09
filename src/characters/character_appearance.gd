# character_appearance.gd
class_name CharacterAppearance
extends Resource

enum Gender {
	MALE,
	FEMALE,
}

@export var gender: Gender = Gender.MALE
@export var face_texture: Texture2D
@export var skin_color: Color = Color.WHITE
## 3D scéna na hlavu (klobouk pro questová NPC, vlasy pro ostatní postavy).
@export var headwear_scene: PackedScene
@export var hair_color: Color = Color(0.18, 0.14, 0.12, 1.0)
@export var clothing_color: Color = Color.WHITE
## Jméno osoby s reálnou fotkou (RealPhotos); prázdné = kreslený obličej z face_texture.
@export var photo_name: String = ""


## Jednoznačný klíč kombinace vzhledu pro hlídání unikátnosti assassinů vs civilistů.
func get_signature() -> String:
	if not photo_name.is_empty():
		return "photo|" + photo_name
	var face_key := face_texture.resource_path if face_texture else "none"
	var head_key := headwear_scene.resource_path if headwear_scene else "none"
	var hair_col_key := hair_color.to_html(false) if headwear_scene else "none"
	return "%d|%s|%s|%s|%s" % [gender, face_key, skin_color.to_html(false), head_key, hair_col_key]
