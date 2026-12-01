class_name InteractionIndicator
extends CanvasLayer

const CURSOR_DEFAULT: Texture2D = preload("res://assets/cursor/cursor_none.png")
const CURSOR_LOOK: Texture2D = preload("res://assets/cursor/look_a.png")
const CURSOR_TOOTHBRUSH: Texture2D = preload("res://assets/cursor/toothbrush_cursor.png")
const CURSOR_MESSAGE: Texture2D = preload("res://assets/cursor/message_dots_round.png")
const PROGRESS_CURSORS: Array[Texture2D] = [
	preload("res://assets/cursor/progress_empty.png"),
	preload("res://assets/cursor/progress_CW_25.png"),
	preload("res://assets/cursor/progress_CW_50.png"),
	preload("res://assets/cursor/progress_CW_75.png"),
	preload("res://assets/cursor/progress_full.png"),
]

@export var player: Player
@export var cursor_hotspot: Vector2 = Vector2(16, 16)

@onready var _cursor_ring: Control = $CursorRing
@onready var _status_label: Label = $StatusLabel
@onready var _prompt: PanelContainer = $CursorPrompt
@onready var _prompt_label: Label = $CursorPrompt/Text

var _active: bool = false
var _progress: float = 0.0
var _kind: InteractableNpc.InteractionKind = InteractableNpc.InteractionKind.ASSASSINATE
var _current_hint: Player.InteractionHint = Player.InteractionHint.NONE
var _current_cursor: Texture2D = null
var _use_software_cursor: bool = false
var _web_cursor_layer: CanvasLayer = null
var _web_cursor: TextureRect = null


func _ready() -> void:
	_cursor_ring.visible = false
	_status_label.text = ""
	_use_software_cursor = OS.has_feature("web")
	if _use_software_cursor:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_setup_software_cursor()
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	_apply_cursor(CURSOR_DEFAULT)

	if player:
		player.interaction_started.connect(_on_interaction_started)
		player.interaction_hint_changed.connect(_on_interaction_hint_changed)
		player.interaction_progress_changed.connect(_on_interaction_progress_changed)
		player.interaction_cancelled.connect(_on_interaction_ended)
		player.interaction_completed.connect(_on_interaction_completed)
		player.safe_state_changed.connect(_on_safe_state_changed)


func _exit_tree() -> void:
	if _use_software_cursor:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_custom_mouse_cursor(CURSOR_DEFAULT, Input.CURSOR_ARROW, cursor_hotspot)


func _notification(what: int) -> void:
	if not _use_software_cursor or not is_instance_valid(_web_cursor):
		return
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_web_cursor.visible = false
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		_web_cursor.visible = true


func _process(_delta: float) -> void:
	var mouse_pos := get_viewport().get_mouse_position()
	if _use_software_cursor and is_instance_valid(_web_cursor):
		_web_cursor.position = mouse_pos - cursor_hotspot
		var desired := CURSOR_DEFAULT if get_tree().paused else (_current_cursor if _current_cursor else CURSOR_DEFAULT)
		if _web_cursor.texture != desired:
			_web_cursor.texture = desired
	if _prompt.visible and not get_tree().paused:
		var limit := get_viewport().get_visible_rect().size - _prompt.size - Vector2(8, 8)
		_prompt.position = (mouse_pos + Vector2(20, 26)).clamp(Vector2(8, 8), limit.max(Vector2(8, 8)))


func _setup_software_cursor() -> void:
	_web_cursor_layer = CanvasLayer.new()
	_web_cursor_layer.name = "WebCursorLayer"
	_web_cursor_layer.layer = 100
	_web_cursor_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_web_cursor_layer)

	_web_cursor = TextureRect.new()
	_web_cursor.name = "WebCursor"
	_web_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_web_cursor.expand_mode = TextureRect.EXPAND_KEEP_SIZE
	_web_cursor.stretch_mode = TextureRect.STRETCH_KEEP
	_web_cursor.texture = CURSOR_DEFAULT
	_web_cursor.position = get_viewport().get_mouse_position() - cursor_hotspot
	_web_cursor_layer.add_child(_web_cursor)


func _on_interaction_hint_changed(hint: Player.InteractionHint) -> void:
	_current_hint = hint
	match hint:
		Player.InteractionHint.APPROACH:
			_prompt_label.text = "Přijdi blíž"
		Player.InteractionHint.TALK:
			_prompt_label.text = "Drž levé tlačítko | Promluvit"
		Player.InteractionHint.QUEST_UNAVAILABLE:
			_prompt_label.text = "Řiď se aktuálním úkolem"
		Player.InteractionHint.PROTECTED:
			_prompt_label.text = "Cíl je v bezpečí"
		Player.InteractionHint.ATTACK:
			_prompt_label.text = "Drž levé tlačítko | Zaútočit"
		Player.InteractionHint.WAIT:
			_prompt_label.text = "Cíl tě vidí | Počkej, až se otočí"
		Player.InteractionHint.RELEASE:
			_prompt_label.text = "Cíl tě vidí | Pusť tlačítko"
	_prompt.visible = hint != Player.InteractionHint.NONE
	_prompt.set_deferred("size", Vector2.ZERO)
	_refresh_cursor()


func _on_interaction_started(_target: InteractableNpc, kind: InteractableNpc.InteractionKind) -> void:
	_active = true
	_progress = 0.0
	_kind = kind
	_refresh_cursor()


func _on_interaction_progress_changed(progress: float, kind: InteractableNpc.InteractionKind) -> void:
	_progress = clampf(progress, 0.0, 1.0)
	_kind = kind
	_refresh_cursor()


func _on_interaction_ended() -> void:
	_active = false
	_progress = 0.0
	_refresh_cursor()


func _on_interaction_completed(_target: InteractableNpc, _kind: InteractableNpc.InteractionKind) -> void:
	_on_interaction_ended()


func _on_safe_state_changed(is_safe: bool, _can_lean: bool) -> void:
	if is_safe:
		_status_label.text = "V bezpečí"
	else:
		_status_label.text = ""


func _refresh_cursor() -> void:
	if _current_hint == Player.InteractionHint.RELEASE:
		_apply_cursor(CURSOR_LOOK)
		return

	if _active:
		var idx := clampi(int(floor(_progress * float(PROGRESS_CURSORS.size() - 1))), 0, PROGRESS_CURSORS.size() - 1)
		if _progress >= 0.98:
			idx = PROGRESS_CURSORS.size() - 1
		_apply_cursor(PROGRESS_CURSORS[idx])
		return

	match _current_hint:
		Player.InteractionHint.WAIT:
			_apply_cursor(CURSOR_LOOK)
		Player.InteractionHint.ATTACK:
			_apply_cursor(CURSOR_TOOTHBRUSH)
		Player.InteractionHint.TALK:
			_apply_cursor(CURSOR_MESSAGE)
		_:
			_apply_cursor(CURSOR_DEFAULT)


func _apply_cursor(tex: Texture2D) -> void:
	if not tex or tex == _current_cursor:
		return
	_current_cursor = tex
	if _use_software_cursor:
		if is_instance_valid(_web_cursor) and not get_tree().paused:
			_web_cursor.texture = tex
	else:
		Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, cursor_hotspot)
