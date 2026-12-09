class_name OrlojMarble
extends Node3D

## Skleněná kulička vysypaná z brněnského orloje – odráží se od země a hráč ji může posbírat za 1 A$.

signal collected(value: int)

const GLASS_TINTS: Array[Color] = [
	Color(0.76, 0.90, 0.96, 0.62), # čiré modravé sklo
	Color(0.84, 0.95, 0.92, 0.58), # světle zelenkavé sklo
	Color(0.92, 0.96, 1.00, 0.56), # křišťálové sklo
	Color(0.96, 0.91, 0.78, 0.60), # lehce jantarové sklo
	Color(0.80, 0.86, 0.98, 0.62), # ledově modré sklo
]

var value: int = 1
var gravity: float = 16.0
var bounce_restitution: float = 0.56
var ground_y: float = 0.75
var min_x: float = 15.8
var max_x: float = 44.2
var velocity: Vector3 = Vector3.ZERO

var _player: Node3D = null
var _collect_grace: float = 0.25
var _is_collected: bool = false
var _mesh: MeshInstance3D = null


func setup(
	start_pos: Vector3,
	initial_velocity: Vector3,
	p_ground_y: float,
	p_min_x: float,
	p_max_x: float,
	p_player: Node3D,
	p_scale: float = 1.0,
	p_value: int = 1
) -> void:
	global_position = start_pos
	velocity = initial_velocity
	ground_y = p_ground_y
	min_x = p_min_x
	max_x = p_max_x
	_player = p_player
	value = p_value
	scale = Vector3.ONE * p_scale


func _ready() -> void:
	_build_visual()


func _build_visual() -> void:
	var outline := StandardMaterial3D.new()
	outline.cull_mode = BaseMaterial3D.CULL_FRONT
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.albedo_color = Color(0.08, 0.12, 0.18, 0.85)
	outline.grow = true
	outline.grow_amount = 0.014

	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = GLASS_TINTS.pick_random()
	glass.roughness = 0.08
	glass.metallic = 0.18
	glass.rim_enabled = true
	glass.rim = 0.75
	glass.rim_tint = 0.6
	glass.next_pass = outline

	var sphere := SphereMesh.new()
	sphere.radius = 0.13
	sphere.height = 0.26
	sphere.radial_segments = 16
	sphere.rings = 10
	sphere.material = glass

	_mesh = MeshInstance3D.new()
	_mesh.mesh = sphere
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


func _physics_process(delta: float) -> void:
	if _is_collected:
		return

	if _collect_grace > 0.0:
		_collect_grace -= delta

	if global_position.y > ground_y or velocity.y > 0.0:
		velocity.y -= gravity * delta
		global_position.y += velocity.y * delta
		if global_position.y <= ground_y:
			global_position.y = ground_y
			if absf(velocity.y) > 0.65:
				velocity.y = -velocity.y * bounce_restitution
				velocity.x *= 0.82
			else:
				velocity.y = 0.0
	else:
		velocity.x = move_toward(velocity.x, 0.0, 4.2 * delta)

	global_position.x = clampf(global_position.x + velocity.x * delta, min_x, max_x)
	if _mesh and absf(velocity.x) > 0.05:
		_mesh.rotate_z(-velocity.x * delta * 4.0)

	if _collect_grace <= 0.0 and is_instance_valid(_player):
		var player_alive: bool = bool(_player.get(&"is_alive")) if _player.get(&"is_alive") != null else true
		if (
			player_alive
			and global_position.y <= ground_y + 1.35
			and absf(_player.global_position.x - global_position.x) <= 0.85
		):
			_collect()


func _collect() -> void:
	_is_collected = true
	collected.emit(value)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", Vector3.ZERO, 0.14)
	tween.tween_callback(queue_free)
