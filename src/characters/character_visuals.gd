# character_visuals.gd
class_name CharacterVisuals
extends Node3D

signal action_finished(action_name: StringName)
signal hit_frame

const DEFAULT_HAIR_MATERIAL: ShaderMaterial = preload("res://assets/hair/toon_hair_material.tres")
const PHOTO_FACE_SHADER: Shader = preload("res://src/shaders/photo_face.gdshader")
const ASSASSIN_BRNO_LOGO: Texture2D = preload("res://assets/misc/logo_assassin_brno.png")
const DON_ASSETS_TEX: Texture2D = preload("res://assets/misc/don_assets.png")
const ATTACK_CONTACT_TIME := 0.12
const ATTACK_DEPTH_CLEARANCE := 1.8
const BRUSH_REVEAL_PROGRESS := 0.82
const WALK_BLEND_RATE := 9.0
# x = délka kroku, y = zdvih chodidla, z = náklon chodidla v radiánech.
const WALK_FOOT_POSES := [
	Vector3(0.25, 0.0, 0.43),
	Vector3(0.16, 0.0, 0.0),
	Vector3(0.02, 0.0, 0.0),
	Vector3(-0.12, 0.0, -0.17),
	Vector3(-0.24, 0.0, -0.82),
	Vector3(-0.13, 0.115, -0.86),
	Vector3(0.04, 0.135, -0.45),
	Vector3(0.19, 0.065, 0.12),
]

@export var appearance: CharacterAppearance:
	set(value):
		appearance = value
		if is_node_ready():
			_apply_appearance()

@export var head_turn_speed: float = 12.0
@export var max_head_yaw: float = deg_to_rad(75.0)
@export var max_head_pitch: float = deg_to_rad(35.0)

@onready var head_pivot: Node3D = $HeadPivot
@onready var head_mesh: MeshInstance3D = $HeadPivot/HeadMesh
@onready var ear_r: Sprite3D = $HeadPivot/EarR
@onready var ear_l: Sprite3D = $HeadPivot/EarR2
@onready var body_rig: Node3D = $BodyRig
@onready var headwear_anchor: Marker3D = $HeadPivot/HeadwearAnchor
@onready var balloon_anchor: Marker3D = $BodyRig/BalloonAnchor
@onready var anim_player: AnimationPlayer = $AnimationPlayer
@onready var _toothbrush: Node3D = $Toothbrush
@onready var _brush_handle: MeshInstance3D = $Toothbrush/Handle
@onready var _brush_handle_rest_x: float = _brush_handle.position.x
@onready var _torso: Sprite3D = $BodyRig/BodySprite
@onready var _torso_rest_y: float = _torso.position.y
@onready var _head_rest_y: float = head_pivot.position.y
@onready var _upper_arms: Array[MeshInstance3D] = [$BodyRig/BackUpperArm, $BodyRig/FrontUpperArm]
@onready var _forearms: Array[MeshInstance3D] = [$BodyRig/BackForearm, $BodyRig/FrontForearm]
@onready var _thighs: Array[MeshInstance3D] = [$BodyRig/BackThigh, $BodyRig/FrontThigh]
@onready var _shins: Array[MeshInstance3D] = [$BodyRig/BackShin, $BodyRig/FrontShin]
@onready var _feet: Array[MeshInstance3D] = [$BodyRig/BackFoot, $BodyRig/FrontFoot]
@onready var _shadow_standing: Sprite3D = get_node_or_null("ShadowStanding") as Sprite3D
@onready var _shadow_dead: Sprite3D = get_node_or_null("ShadowDead") as Sprite3D
@onready var _hover_glow: Sprite3D = get_node_or_null("HoverGlow") as Sprite3D

var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _facing_right: bool = true
var _attack_tween: Tween
var _attack_depth_offset: float = 0.0
var _charging_attack: bool = false
var _attack_charge: float = 0.0
var _attack_direction: float = 1.0
var _move_speed: float = 0.0
var _walk_phase: float = 0.0
var _walk_weight: float = 0.0
var _walk_facing: float = 1.0
var _is_leaning_pose: bool = false
var _lean_weight: float = 0.0
var _is_combining_pose: bool = false
var _combine_weight: float = 0.0
var _combine_phase: float = 0.0
var _upper_arm_rest_z: Array[float] = []
var _forearm_rest_z: Array[float] = []

var _drawn_face_material: StandardMaterial3D
var _photo_face_material: ShaderMaterial


func _ready() -> void:
	# Zajistí, že každá instance postavy má vlastní kopii materiálu hlavy
	if head_mesh.material_override:
		head_mesh.material_override = head_mesh.material_override.duplicate()
		_drawn_face_material = head_mesh.material_override as StandardMaterial3D
	for i in range(2):
		_upper_arm_rest_z.append(_upper_arms[i].position.z)
		_forearm_rest_z.append(_forearms[i].position.z)
	if _shadow_standing:
		_shadow_standing.visible = true
	if _shadow_dead:
		_shadow_dead.visible = false
	_apply_appearance()
	_pose_walk(0.0, 0.0, _walk_facing)

func _process(delta: float) -> void:
	# Plynulé dotáčení hlavy k cílovému úhlu
	head_pivot.rotation.y = lerp_angle(head_pivot.rotation.y, _target_yaw, head_turn_speed * delta)
	head_pivot.rotation.x = lerp_angle(head_pivot.rotation.x, _target_pitch, head_turn_speed * delta)
	_update_walk(delta)


func _update_walk(delta: float) -> void:
	var attack_running := _attack_tween and _attack_tween.is_running()
	var prev_lean := _lean_weight
	var target_lean := 1.0 if (_is_leaning_pose and not attack_running) else 0.0
	_lean_weight = move_toward(_lean_weight, target_lean, delta * 8.5)

	if _lean_weight > 0.0:
		_combine_weight = move_toward(_combine_weight, 0.0, delta * 8.5)
		_walk_weight = move_toward(_walk_weight, 0.0, delta * WALK_BLEND_RATE)
		_pose_lean(_lean_weight, 1.0 if _facing_right else -1.0)
		return
	elif prev_lean > 0.0:
		head_pivot.position.x = 0.0
		for i in range(2):
			_upper_arms[i].position.z = _upper_arm_rest_z[i]
			_forearms[i].position.z = _forearm_rest_z[i]
		_pose_walk(0.0, 0.0, _walk_facing)

	var prev_combine := _combine_weight
	var target_combine := 1.0 if (_is_combining_pose and not attack_running) else 0.0
	_combine_weight = move_toward(_combine_weight, target_combine, delta * 8.5)

	if _combine_weight > 0.0:
		_walk_weight = move_toward(_walk_weight, 0.0, delta * WALK_BLEND_RATE)
		_combine_phase = fposmod(_combine_phase + delta * 6.5, TAU)
		_pose_combine(_combine_weight, _combine_phase, 1.0 if _facing_right else -1.0)
		return
	elif prev_combine > 0.0:
		head_pivot.position.x = 0.0
		for i in range(2):
			_upper_arms[i].position.z = _upper_arm_rest_z[i]
			_forearms[i].position.z = _forearm_rest_z[i]
		_pose_walk(0.0, 0.0, _walk_facing)

	var speed := 0.0 if attack_running else _move_speed
	var direction := 1.0 if _facing_right else -1.0
	if speed == 0.0 and _walk_weight == 0.0:
		_walk_facing = direction
		return
	_walk_weight = move_toward(_walk_weight, minf(1.0, speed / 1.6), delta * WALK_BLEND_RATE)
	var cycle_distance := lerpf(1.35, 2.4, minf(speed / 6.0, 1.0))
	_walk_facing = move_toward(_walk_facing, direction, delta * 15.0)
	_walk_phase = fposmod(_walk_phase + TAU * speed * delta / cycle_distance, TAU)
	_pose_walk(_walk_phase, _walk_weight, _walk_facing)


func _pose_lean(weight: float, facing: float) -> void:
	var w := smoothstep(0.0, 1.0, weight)
	_torso.position.y = _torso_rest_y - 0.03 * w
	_torso.rotation.z = facing * 0.11 * w
	head_pivot.position.y = _head_rest_y - 0.025 * w
	head_pivot.position.x = -facing * 0.04 * w

	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var is_propped := (i == 0) if facing > 0.0 else (i == 1)

		var stand_hip := Vector2(side * 0.09, 0.33)
		var stand_ankle := Vector2(side * 0.13, 0.025)
		var stand_knee := stand_hip.lerp(stand_ankle, 0.5)

		var lean_hip := Vector2(side * 0.075, 0.305)
		var lean_knee: Vector2
		var lean_ankle: Vector2
		var lean_shoe_rot: float

		if is_propped:
			# Jedna noha pokrčená a opřená chodidlem dozadu o objekt
			lean_knee = Vector2(side * 0.06 + facing * 0.16, 0.245)
			lean_ankle = Vector2(side * 0.17 - facing * 0.04, 0.165)
			lean_shoe_rot = facing * 0.35
		else:
			# Stojná noha pevně opřená na zemi
			lean_ankle = Vector2(side * 0.135 + facing * 0.055, 0.025)
			lean_knee = lean_hip.lerp(lean_ankle, 0.5) + Vector2(facing * 0.015, 0.0)
			lean_shoe_rot = -PI * 0.5

		var hip := stand_hip.lerp(lean_hip, w)
		var knee := stand_knee.lerp(lean_knee, w)
		var ankle := stand_ankle.lerp(lean_ankle, w)
		_pose_segment(_thighs[i], hip, knee)
		_pose_segment(_shins[i], knee, ankle)

		var shoe := _feet[i]
		shoe.position.x = ankle.x
		shoe.position.y = ankle.y
		shoe.rotation.z = lerpf(-PI * 0.5, lean_shoe_rot, w)

		if _toothbrush.visible:
			continue

		# Překřížené ruce přes hrudník před trupem
		var stand_shoulder := Vector2(side * 0.13, 0.68)
		var stand_hand := Vector2(side * 0.28, 0.34)
		var stand_elbow := stand_shoulder.lerp(stand_hand, 0.53) + Vector2(side * 0.025, -0.015)

		var arm_y_offset := 0.015 if i == 0 else -0.015
		var lean_shoulder := Vector2(side * 0.125, 0.645)
		var lean_elbow := Vector2(side * 0.215, 0.455 + arm_y_offset)
		var lean_hand := Vector2(-side * 0.12, 0.495 + arm_y_offset)

		var shoulder := stand_shoulder.lerp(lean_shoulder, w)
		var elbow := stand_elbow.lerp(lean_elbow, w)
		var hand := stand_hand.lerp(lean_hand, w)

		var target_arm_z := 0.03 if i == 0 else 0.05
		_upper_arms[i].position.z = lerpf(_upper_arm_rest_z[i], target_arm_z, w)
		_forearms[i].position.z = lerpf(_forearm_rest_z[i], target_arm_z, w)
		_pose_segment(_upper_arms[i], shoulder, elbow)
		_pose_segment(_forearms[i], elbow, hand)


func _pose_combine(weight: float, phase: float, facing: float) -> void:
	var w := smoothstep(0.0, 1.0, weight)
	var bob := sin(phase * 2.0) * 0.008 * w
	_torso.position.y = _torso_rest_y - 0.015 * w + bob
	_torso.rotation.z = -facing * 0.045 * w
	head_pivot.position.y = _head_rest_y - 0.02 * w + bob
	head_pivot.position.x = facing * 0.02 * w

	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var hip := Vector2(side * 0.09, 0.33)
		var ankle := Vector2(side * 0.13, 0.025)
		var knee := hip.lerp(ankle, 0.5)
		_pose_segment(_thighs[i], hip, knee)
		_pose_segment(_shins[i], knee, ankle)
		var shoe := _feet[i]
		shoe.position.x = ankle.x
		shoe.position.y = ankle.y
		shoe.rotation.z = -PI * 0.5

		if _toothbrush.visible:
			continue

		var stand_shoulder := Vector2(side * 0.13, 0.68)
		var stand_hand := Vector2(side * 0.28, 0.34)
		var stand_elbow := stand_shoulder.lerp(stand_hand, 0.53) + Vector2(side * 0.025, -0.015)

		# Ruce u sebe před trupem s jemným pohybem vázání/utahování
		var tie_x := sin(phase + i * PI) * 0.022
		var tie_y := cos(phase * 2.0 + i * 1.2) * 0.018
		var combine_shoulder := Vector2(side * 0.125, 0.665 + bob)
		var combine_elbow := Vector2(side * 0.22 + tie_x * 0.35, 0.48 + tie_y * 0.3)
		var combine_hand := Vector2(side * 0.045 + facing * 0.02 + tie_x, 0.50 + tie_y)

		var shoulder := stand_shoulder.lerp(combine_shoulder, w)
		var elbow := stand_elbow.lerp(combine_elbow, w)
		var hand := stand_hand.lerp(combine_hand, w)

		var target_arm_z := 0.04 if i == 0 else 0.055
		_upper_arms[i].position.z = lerpf(_upper_arm_rest_z[i], target_arm_z, w)
		_forearms[i].position.z = lerpf(_forearm_rest_z[i], target_arm_z, w)
		_pose_segment(_upper_arms[i], shoulder, elbow)
		_pose_segment(_forearms[i], elbow, hand)


func _pose_walk(phase: float, weight: float, facing: float) -> void:
	var body_bob := -sin(phase * 2.0) * weight * 0.033
	_torso.position.y = _torso_rest_y + body_bob
	_torso.rotation.z = -facing * weight * 0.055
	head_pivot.position.y = _head_rest_y + body_bob * 0.7

	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var frame := fposmod(phase / TAU + (1 - i) * 0.5, 1.0) * WALK_FOOT_POSES.size()
		var index := int(frame)
		var foot_pose: Vector3 = WALK_FOOT_POSES[index].lerp(
			WALK_FOOT_POSES[(index + 1) % WALK_FOOT_POSES.size()], frame - index
		)
		var pitch := foot_pose.z * weight
		var tilt := sin(pitch)
		var shoe_center_y := 0.025 + 0.047 * absf(tilt) + foot_pose.y * weight
		var ankle := Vector2(
			side * lerpf(0.13, 0.065, weight) + facing * foot_pose.x * weight,
			shoe_center_y - 0.027 * tilt
		)
		var shoe := _feet[i]
		shoe.position.x = ankle.x + facing * 0.027 * cos(pitch) * weight
		shoe.position.y = shoe_center_y
		shoe.rotation.z = -PI * 0.5 + facing * pitch

		var hip := Vector2(side * lerpf(0.09, 0.058, weight), 0.33 + body_bob)
		var leg := ankle - hip
		var bend := sqrt(maxf(0.0, 0.195 * 0.195 - leg.length_squared() * 0.25))
		bend *= lerpf(0.56, 1.0, smoothstep(0.015, 0.10, foot_pose.y))
		var knee := hip.lerp(ankle, 0.5) + Vector2(-leg.y, leg.x).normalized() * bend * facing * weight
		_pose_segment(_thighs[i], hip, knee)
		_pose_segment(_shins[i], knee, ankle)

		if _toothbrush.visible:
			continue
		var arm_swing := -foot_pose.x * weight / 0.25
		var forward_swing := maxf(0.0, arm_swing)
		var reach := 0.15 if i == 0 else 0.22
		var lift_forward := 0.085 if i == 0 else 0.12
		var shoulder := Vector2(side * (0.13 - 0.025 * weight), 0.68 + body_bob)
		var hand := Vector2(
			side * 0.28 + facing * (arm_swing * reach + 0.035 * weight + 0.035 * forward_swing),
			0.34 + body_bob + 0.025 * absf(arm_swing) + lift_forward * forward_swing
		)
		var elbow := shoulder.lerp(hand, 0.53) + Vector2(
			side * 0.025 - facing * (0.035 * weight + 0.09 * forward_swing),
			-0.015 - 0.025 * forward_swing
		)
		_pose_segment(_upper_arms[i], shoulder, elbow)
		_pose_segment(_forearms[i], elbow, hand)


func _pose_segment(segment: MeshInstance3D, start: Vector2, end: Vector2) -> void:
	var direction := end - start
	var center := start.lerp(end, 0.5)
	segment.position = Vector3(center.x, center.y, segment.position.z)
	segment.rotation.z = atan2(-direction.x, direction.y)
	segment.scale.y = direction.length() + 0.045


func _apply_appearance() -> void:
	if not appearance:
		return
	
	var photo := RealPhotos.get_texture(appearance.photo_name) if not appearance.photo_name.is_empty() else null
	if photo:
		if not _photo_face_material:
			_photo_face_material = ShaderMaterial.new()
			_photo_face_material.shader = PHOTO_FACE_SHADER
			if _drawn_face_material:
				_photo_face_material.next_pass = _drawn_face_material.next_pass
		_photo_face_material.set_shader_parameter(&"photo", photo)
		head_mesh.material_override = _photo_face_material
	elif _drawn_face_material:
		_drawn_face_material.albedo_color = appearance.skin_color
		_drawn_face_material.albedo_texture = appearance.face_texture
		head_mesh.material_override = _drawn_face_material

	# Fotka pokrývá celou hlavu i s ušima z fotky – kreslené uši by trčely navíc
	for ear in [ear_r, ear_l]:
		if ear:
			ear.modulate = appearance.skin_color
			ear.visible = photo == null

	if _torso:
		_torso.modulate = appearance.clothing_color
		_sync_torso_logo(CharacterAppearance.is_assassin_brno_shirt(appearance.clothing_color))

	var don_fam := appearance.don_family_prop
	if don_fam.is_empty() and RealPhotos.is_don_photo_key(appearance.photo_name):
		don_fam = RealPhotos.get_don_family_from_photo_key(appearance.photo_name)
	_sync_don_accessories(don_fam)

	set_headwear(appearance.headwear_scene, appearance.hair_color)


func _sync_don_accessories(don_fam: String) -> void:
	_sync_longitudo_guitar(don_fam == "Longitudo")
	_sync_quixote_mustache(don_fam == "Quixote")


func _sync_longitudo_guitar(show_guitar: bool) -> void:
	if not _torso:
		return
	var guitar := _torso.get_node_or_null("DonLongitudoGuitar") as MeshInstance3D
	if show_guitar:
		if not guitar:
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_texture = DON_ASSETS_TEX
			mat.uv1_offset = Vector3(0.07941, 0.08235, 0.0)
			mat.uv1_scale = Vector3(0.11066, 0.34837, 1.0)

			var quad := QuadMesh.new()
			quad.size = Vector2(0.84, 1.49)

			guitar = MeshInstance3D.new()
			guitar.name = "DonLongitudoGuitar"
			guitar.mesh = quad
			guitar.material_override = mat
			guitar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_torso.add_child(guitar)
		var dir := 1.0 if _facing_right else -1.0
		guitar.position = Vector3(-0.18 * dir, 0.22, -0.14)
		guitar.rotation_degrees = Vector3(0.0, 0.0, 46.0 * dir)
		guitar.visible = true
	elif guitar:
		guitar.visible = false


func _sync_quixote_mustache(show_mustache: bool) -> void:
	if not head_pivot:
		return
	var mustache := head_pivot.get_node_or_null("DonQuixoteMustache") as MeshInstance3D
	if show_mustache:
		if not mustache:
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_texture = DON_ASSETS_TEX
			mat.uv1_offset = Vector3(0.26581, 0.17712, 0.0)
			mat.uv1_scale = Vector3(0.14228, 0.13529, 1.0)
			mat.render_priority = 2

			var quad := QuadMesh.new()
			quad.size = Vector2(0.62, 0.332)

			mustache = MeshInstance3D.new()
			mustache.name = "DonQuixoteMustache"
			mustache.mesh = quad
			mustache.material_override = mat
			mustache.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mustache.position = Vector3(0.0, 0.28, 0.52)
			head_pivot.add_child(mustache)
		mustache.visible = true
	elif mustache:
		mustache.visible = false


func _sync_torso_logo(show_logo: bool) -> void:
	if not _torso:
		return
	var logo := _torso.get_node_or_null("AssassinBrnoLogo") as MeshInstance3D
	if show_logo:
		if not logo:
			var old_sprite := _torso.get_node_or_null("AssassinBrnoLogo")
			if old_sprite:
				old_sprite.queue_free()
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color.WHITE
			mat.albedo_texture = ASSASSIN_BRNO_LOGO
			mat.render_priority = 2

			var quad := QuadMesh.new()
			quad.size = Vector2(0.22, 0.22)

			logo = MeshInstance3D.new()
			logo.name = "AssassinBrnoLogo"
			logo.mesh = quad
			logo.material_override = mat
			logo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			logo.position = Vector3(0.0, 0.01, 0.02)
			_torso.add_child(logo)
		logo.visible = true
	elif logo:
		logo.visible = false


func set_headwear(scene: PackedScene, hair_color: Color = Color(0.18, 0.14, 0.12, 1.0)) -> void:
	if not headwear_anchor:
		return
	for child in headwear_anchor.get_children():
		child.queue_free()
	if scene:
		var inst := scene.instantiate()
		headwear_anchor.add_child(inst)
		_apply_stylized_hair_material(inst, hair_color)


@export var hair_material_template: ShaderMaterial = DEFAULT_HAIR_MATERIAL
## Cílová tloušťka černého obrysu vlasů ve světových jednotkách (kompenzuje různé scale uvnitř .gltf).
@export var hair_outline_world_thickness: float = 0.036


func _apply_stylized_hair_material(root: Node, color: Color) -> void:
	if not hair_material_template:
		return
	_apply_material_to_untextured_meshes(root, color, 1.0)


func _apply_material_to_untextured_meshes(node: Node, color: Color, inherited_scale: float) -> void:
	var current_scale := inherited_scale
	if node is Node3D:
		var s: Vector3 = node.scale.abs()
		var uniform_s := (s.x + s.y + s.z) / 3.0
		if uniform_s > 0.0001:
			current_scale *= uniform_s

	if node is MeshInstance3D and node.material_override == null:
		var mat := hair_material_template.duplicate() as ShaderMaterial
		mat.set_shader_parameter(&"_base_tint", color)
		mat.set_shader_parameter(&"_shadow_tint", color.darkened(0.38))
		if mat.next_pass is StandardMaterial3D:
			var outline := mat.next_pass.duplicate() as StandardMaterial3D
			if outline.grow and current_scale > 0.0001:
				outline.grow_amount = hair_outline_world_thickness / current_scale
			mat.next_pass = outline
		node.material_override = mat

	for child in node.get_children():
		_apply_material_to_untextured_meshes(child, color, current_scale)

## Natočí hlavu směrem ke světové pozici (např. kurzor, hráč, podezřelý zvuk)
func look_at_world_point(world_point: Vector3) -> void:
	var local_dir := to_local(world_point) - head_pivot.position
	if local_dir.length_squared() < 0.001:
		return
	var raw_yaw := atan2(local_dir.x, local_dir.z)
	var raw_pitch := -atan2(local_dir.y, Vector2(local_dir.x, local_dir.z).length())
	
	_target_yaw = clamp(raw_yaw, -max_head_yaw, max_head_yaw)
	_target_pitch = clamp(raw_pitch, -max_head_pitch, max_head_pitch)

## Natočí hlavu přímo směrem do kamery (např. při opření)
func look_forward() -> void:
	_target_yaw = 0.0
	_target_pitch = 0.0


## Skloní hlavu dolů k rukám (při kombinování předmětů)
func look_down_at_hands() -> void:
	_target_yaw = 0.0
	_target_pitch = deg_to_rad(28.0)

## Nastaví směr těla (pro 2D sidescroller vlevo/vpravo) překlopením BodyPivotu včetně BalloonAnchoru
func set_facing_right(right: bool) -> void:
	if _facing_right == right:
		return
	_facing_right = right
	_torso.flip_h = not right
	var guitar := _torso.get_node_or_null("DonLongitudoGuitar") as MeshInstance3D
	if guitar and guitar.visible:
		var dir := 1.0 if right else -1.0
		guitar.position.x = -0.18 * dir
		guitar.rotation_degrees.z = 46.0 * dir
	balloon_anchor.position.x = absf(balloon_anchor.position.x) * (1.0 if right else -1.0)


func get_balloon_anchor() -> Marker3D:
	return balloon_anchor


func set_hover_glow(enabled: bool) -> void:
	if _hover_glow:
		_hover_glow.visible = enabled

func play_state(anim_name: StringName, speed: float = 0.0) -> void:
	_move_speed = absf(speed)
	_is_leaning_pose = (anim_name == &"lean")
	_is_combining_pose = (anim_name == &"combine")
	if not anim_player or not anim_player.has_animation(anim_name):
		return
	if anim_player.current_animation != anim_name:
		anim_player.play(anim_name)


func prepare_attack(target: Node3D, progress: float) -> void:
	if not _charging_attack:
		if _attack_tween:
			_attack_tween.kill()
		_clear_attack_pose()
		_charging_attack = true
		_toothbrush.show()
	var right := target.global_position.x >= global_position.x
	_attack_direction = 1.0 if right else -1.0
	set_facing_right(right)
	_apply_attack_charge(progress)


func _apply_attack_charge(progress: float) -> void:
	_attack_charge = progress
	var reach := smoothstep(0.0, 0.69, progress)
	var draw := smoothstep(0.76, 1.0, progress)
	var windup := smoothstep(BRUSH_REVEAL_PROGRESS, 1.0, progress)
	var pocket := Vector2(_attack_direction * 0.15, 0.29)
	var raised := Vector2(_attack_direction * (0.20 + 0.10 * windup), 0.53 + 0.16 * windup)
	var hand := Vector2(0.28, 0.34).lerp(pocket, reach).lerp(raised, draw)
	_brush_handle.visible = progress >= BRUSH_REVEAL_PROGRESS
	_set_brush_exposure(lerpf(0.08, 0.48, windup))
	rotation_degrees.z = _attack_direction * 6.0 * windup
	_pose_attack_grip(hand, lerpf(81.0, 16.0, draw) + 10.0 * windup, reach)


func _set_brush_exposure(length_fraction: float) -> void:
	_brush_handle.scale.x = length_fraction
	_brush_handle.position.x = _brush_handle_rest_x * length_fraction


func _pose_attack_grip(hand: Vector2, brush_angle: float, reach: float) -> void:
	_toothbrush.position = Vector3(hand.x, hand.y, body_rig.position.z + _forearms[1].position.z)
	_toothbrush.rotation_degrees = Vector3(0.0, 0.0 if _attack_direction > 0.0 else 180.0, brush_angle)
	var shoulder := Vector2(0.13, 0.68)
	var elbow := shoulder.lerp(hand, 0.53) + Vector2(
		lerpf(0.025, -_attack_direction * 0.065, reach), lerpf(-0.015, -0.075, reach)
	)
	_pose_segment(_upper_arms[1], shoulder, elbow)
	_pose_segment(_forearms[1], elbow, hand)

	var free_shoulder := Vector2(-0.13, 0.68)
	var free_hand := Vector2(-0.28 - _attack_direction * 0.09 * reach, 0.34 + 0.17 * reach)
	var free_elbow := free_shoulder.lerp(free_hand, 0.53) + Vector2(-0.025, -0.015 - 0.035 * reach)
	_pose_segment(_upper_arms[0], free_shoulder, free_elbow)
	_pose_segment(_forearms[0], free_elbow, free_hand)


func play_attack_windup(target: Node3D, foreground_z: float) -> void:
	if not _charging_attack:
		prepare_attack(target, 0.65)
	_bring_attack_forward(foreground_z)
	_attack_tween = create_tween().set_ignore_time_scale(true)
	_attack_tween.tween_method(_apply_attack_charge, _attack_charge, 1.0, 0.72).set_trans(Tween.TRANS_SINE)


func cancel_attack_windup() -> void:
	if not _charging_attack:
		return
	_charging_attack = false
	if _attack_tween:
		_attack_tween.kill()
	_attack_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_attack_tween.tween_method(_apply_attack_charge, _attack_charge, 0.0, 0.20).set_trans(Tween.TRANS_SINE)
	_attack_tween.tween_callback(_clear_attack_pose)


func _bring_attack_forward(foreground_z: float) -> void:
	var offset := maxf(0.0, foreground_z - global_position.z)
	_attack_depth_offset += offset
	global_position.z += offset


func _clear_attack_pose(restore_depth: bool = true) -> void:
	_charging_attack = false
	_attack_charge = 0.0
	_toothbrush.hide()
	position.x = 0.0
	rotation_degrees.z = 0.0
	if restore_depth:
		global_position.z -= _attack_depth_offset
	_attack_depth_offset = 0.0
	_pose_walk(_walk_phase, _walk_weight, _walk_facing)


func play_attack(target: Node3D) -> void:
	if not _charging_attack:
		prepare_attack(target, 1.0)
	_charging_attack = false
	if _attack_tween:
		_attack_tween.kill()
	var target_visuals := target.get(&"visuals") as Node3D
	var target_z: float = target_visuals.global_position.z if target_visuals else target.global_position.z
	_bring_attack_forward(target_z + ATTACK_DEPTH_CLEARANCE)
	_brush_handle.show()
	var distance := absf(target.global_position.x - global_position.x)
	var lunge := maxf(0.08, distance - 0.87)
	var wrist_x := clampf(distance - lunge - 0.35, -0.17, 0.52)
	var direction := _attack_direction
	# x/y jsou pozice úchopu, z posun těla a w jeho náklon.
	var raised := Vector4(_toothbrush.position.x, _toothbrush.position.y, position.x, rotation_degrees.z)
	var reach := Vector4(direction * (wrist_x - 0.19), 0.82, direction * lunge * 0.86, -direction * 7.0)
	var swipe := Vector4(direction * (wrist_x + 0.10), 0.72, direction * lunge, -direction * 13.0)
	var pocket := Vector4(direction * 0.15, 0.29, 0.0, 0.0)
	_attack_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_attack_tween.tween_method(_transition_attack_pose.bind(raised, reach, _toothbrush.rotation_degrees.z, 8.0), 0.0, 1.0, 0.05)
	_attack_tween.parallel().tween_method(_set_brush_exposure, _brush_handle.scale.x, 1.0, 0.05)
	_attack_tween.tween_method(_transition_attack_pose.bind(reach, swipe, 8.0, -18.0), 0.0, 1.0, ATTACK_CONTACT_TIME - 0.05)
	_attack_tween.tween_method(_transition_attack_pose.bind(swipe, pocket, -18.0, 81.0), 0.0, 1.0, 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_attack_tween.tween_callback(_clear_attack_pose)


func _transition_attack_pose(progress: float, from: Vector4, to: Vector4, angle_from: float, angle_to: float) -> void:
	var pose := from.lerp(to, progress)
	position.x = pose.z
	rotation_degrees.z = pose.w
	_pose_attack_grip(Vector2(pose.x, pose.y), lerpf(angle_from, angle_to, progress), 1.0)


func play_death(attacker: Node3D) -> Tween:
	if _attack_tween:
		_attack_tween.kill()
	_clear_attack_pose(false)
	set_hover_glow(false)
	anim_player.stop()
	head_pivot.rotation = Vector3.ZERO
	_pose_walk(0.0, 0.0, _walk_facing)
	set_process(false)
	var fall_right := global_position.x >= attacker.global_position.x if is_instance_valid(attacker) else _facing_right
	var direction := 1.0 if fall_right else -1.0

	if _shadow_dead:
		_shadow_dead.position.x = absf(_shadow_dead.position.x) * direction
		_shadow_dead.rotation.z = absf(_shadow_dead.rotation.z) * direction

	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_interval(ATTACK_CONTACT_TIME)
	if _shadow_standing:
		tween.tween_callback(_shadow_standing.hide)
	tween.set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_property(self, "rotation_degrees:z", direction * -80.0, 0.38)
	tween.tween_property(self, "position:x", direction * 0.24, 0.38)
	# Naklonění a výška posadí obrys hlavy na zem a přiblíží nohy k podlaze.
	tween.tween_property(self, "position:y", 0.32, 0.38)
	if _shadow_dead:
		tween.chain().tween_callback(_shadow_dead.show)
	return tween


func show_score_popup(points: int, color_override: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	var popup := Label3D.new()
	popup.name = "ScorePopup"
	popup.text = "%+d" % points
	popup.font_size = 50 if color_override.a > 0.0 else 42
	popup.outline_size = 10
	popup.pixel_size = 0.009
	if color_override.a > 0.0:
		popup.modulate = color_override
	else:
		popup.modulate = Color(0.58, 1.0, 0.52) if points >= 0 else Color(1.0, 0.46, 0.44)
	popup.no_depth_test = true
	popup.top_level = true
	popup.hide()
	add_child(popup)
	popup.global_position = global_position + Vector3(0.0, 2.0, 0.0)

	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	tween.tween_callback(popup.show).set_delay(ATTACK_CONTACT_TIME)
	tween.tween_property(popup, "position:y", popup.position.y + 0.55, 0.48).set_delay(ATTACK_CONTACT_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(popup, "modulate:a", 0.0, 0.22).set_delay(ATTACK_CONTACT_TIME + 0.26)
	tween.tween_property(popup, "outline_modulate:a", 0.0, 0.22).set_delay(ATTACK_CONTACT_TIME + 0.26)
	tween.chain().tween_callback(popup.queue_free)


func is_facing_right() -> bool:
	return _facing_right

# Voláno z Call Method Tracku uvnitř AnimationPlayeru
func _on_anim_hit_frame() -> void:
	hit_frame.emit()
