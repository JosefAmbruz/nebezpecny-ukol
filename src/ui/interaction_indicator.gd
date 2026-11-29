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


func _ready() -> void:
	_cursor_ring.visible = false
	_status_label.text = ""
	_apply_cursor(CURSOR_DEFAULT)

	if player:
		player.interaction_started.connect(_on_interaction_started)
		player.interaction_hint_changed.connect(_on_interaction_hint_changed)
		player.interaction_progress_changed.connect(_on_interaction_progress_changed)
		player.interaction_cancelled.connect(_on_interaction_ended)
		player.interaction_completed.connect(_on_interaction_completed)
		player.safe_state_changed.connect(_on_safe_state_changed)


func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(CURSOR_DEFAULT, Input.CURSOR_ARROW, cursor_hotspot)


func _process(_delta: float) -> void:
	if _prompt.visible:
		var cursor := get_viewport().get_mouse_position()
		var limit := get_viewport().get_visible_rect().size - _prompt.size - Vector2(8, 8)
		_prompt.position = (cursor + Vector2(20, 26)).clamp(Vector2(8, 8), limit.max(Vector2(8, 8)))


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


func _on_safe_state_changed(is_safe: bool, can_lean: bool) -> void:
	if is_safe:
		_status_label.text = "V bezpečí"
	elif can_lean:
		_status_label.text = "[E] Opřít se"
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
	Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, cursor_hotspot)
