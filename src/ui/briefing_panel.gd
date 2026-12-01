class_name BriefingPanel
extends PanelContainer

signal close_requested

@export_group("Audio (UI SFX)")
@export var sfx_hover: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/hover.wav")

@export_group("Mobile Briefing")
@export_multiline var mobile_controls_bbcode: String = (
	"[img width=32 height=32 valign=center]res://assets/ui/ui/icons arrow left.png[/img][img width=32 height=32 valign=center]res://assets/ui/ui/icons arrow right.png[/img] [b]Tah a držení[/b] | Přejeď prstem doleva nebo doprava kdekoli na obrazovce a drž pro chůzi.\n"
	+ "[img width=32 height=32 valign=center]res://assets/ui/ui/icons arrow up.png[/img][img width=32 height=32 valign=center]res://assets/ui/ui/icons arrow down.png[/img] [b]Delší svislý swipe[/b] | Přejdi o řadu dopředu nebo dozadu v davu.\n"
	+ "[img width=32 height=32 valign=center]res://assets/cursor/look_a.png[/img] [b]Klepnutí do strany[/b] | Otoč pohled a pohledem odraď útočníka.\n"
	+ "[img width=32 height=32 valign=center]res://assets/cursor/toothbrush_cursor.png[/img] [b]Podrž prst na postavě[/b] | Promluvíš nebo zaútočíš (druhým palcem můžeš dál řídit vzdálenost). Když se cíl otočí k tobě, prst pusť.\n"
	+ "[b]Telefon (vpravo dole)[/b] | Klepnutím na telefon otevřeš seznam assassinů a čas, tahem prstu scrolluješ. Klepnutím mimo telefon ho zavřeš.\n"
	+ "[b]Opřít se[/b] | U bezpečného místa klepni na tlačítko vpravo dole a na chvíli se chraň před útokem.\n"
	+ "[img width=32 height=32 valign=center]res://assets/ui/ui/lightning filled.png[/img] [b]Klepni kamkoli[/b] | Odraz útok, když se čas zpomalí a objeví se výzva.\n"
	+ "[b]Výpad zezadu[/b] | Assassin se může rozběhnout od kraje obrazovky. Otoč se na něj, nebo klepni ve zlomku vteřiny.\n"
	+ "[img width=32 height=32 valign=center]res://assets/ui/ui/icons pause.png[/img] [b]Pauza[/b] | Tlačítko vpravo nahoře nebo systémové tlačítko Zpět.\n"
	+ "[b]Skóre[/b] | Assassin body přidá, civilista je ubere a zlomí kartáček. Úkol je za bonus."
)

const DESKTOP_BODY_FONT_SIZE: int = 20
const MOBILE_BODY_FONT_SIZE: int = 29

@onready var _story_scroll: ScrollContainer = %StoryScroll
@onready var _controls_scroll: ScrollContainer = %ControlsScroll
@onready var _story_text: RichTextLabel = %StoryText
@onready var _controls_text: RichTextLabel = %ControlsText
@onready var _close_button: Button = %CloseButton

var _sfx_ready: bool = false
var _desktop_min_size: Vector2 = Vector2(1500.0, 0.0)
var _desktop_controls_bbcode: String = ""


func _ready() -> void:
	_desktop_min_size = custom_minimum_size
	if is_instance_valid(_controls_text):
		_desktop_controls_bbcode = _controls_text.text
	_close_button.pressed.connect(_on_close_pressed)
	_close_button.focus_entered.connect(_play_hover_sfx)
	_close_button.mouse_entered.connect(_on_close_hovered)
	_apply_mobile_layout()
	PlatformInput.touch_controls_changed.connect(_on_touch_controls_changed)


func _exit_tree() -> void:
	if PlatformInput.touch_controls_changed.is_connected(_on_touch_controls_changed):
		PlatformInput.touch_controls_changed.disconnect(_on_touch_controls_changed)


func open_panel(close_button_text: String = "Zavřít") -> void:
	_sfx_ready = false
	_close_button.text = close_button_text
	_apply_mobile_layout()
	if is_instance_valid(_story_scroll):
		_story_scroll.scroll_vertical = 0
	if is_instance_valid(_controls_scroll):
		_controls_scroll.scroll_vertical = 0
	_close_button.grab_focus()
	call_deferred("_enable_sfx")


func _on_touch_controls_changed(_enabled: bool) -> void:
	_apply_mobile_layout()


func _apply_mobile_layout() -> void:
	var mobile := PlatformInput.is_touch_controls_active()
	if is_instance_valid(_controls_text):
		var desired_text := mobile_controls_bbcode if (mobile and not mobile_controls_bbcode.is_empty()) else _desktop_controls_bbcode
		if _controls_text.text != desired_text:
			_controls_text.text = desired_text
	var body_size := MOBILE_BODY_FONT_SIZE if mobile else DESKTOP_BODY_FONT_SIZE
	for rtl: RichTextLabel in [_story_text, _controls_text]:
		if not is_instance_valid(rtl):
			continue
		rtl.add_theme_font_size_override(&"normal_font_size", body_size)
		rtl.add_theme_font_size_override(&"bold_font_size", body_size)
		rtl.add_theme_font_size_override(&"italics_font_size", body_size)
		rtl.add_theme_font_size_override(&"bold_italics_font_size", body_size)

	var scroll_height := 560.0 if mobile else 580.0
	for sc: ScrollContainer in [_story_scroll, _controls_scroll]:
		if is_instance_valid(sc):
			sc.custom_minimum_size = Vector2(0.0, scroll_height)
	custom_minimum_size = Vector2(1620.0, 880.0) if mobile else _desktop_min_size


func get_default_focus_control() -> Control:
	return _close_button


func _on_close_pressed() -> void:
	close_requested.emit()


func _on_close_hovered() -> void:
	if is_visible_in_tree():
		_close_button.grab_focus()


func _enable_sfx() -> void:
	_sfx_ready = true


func _play_hover_sfx() -> void:
	if _sfx_ready and sfx_hover:
		AudioManager.play_sfx(sfx_hover, -4.0, 0.05)
