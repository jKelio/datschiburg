class_name PauseMenu
extends CanvasLayer
## Pausenmenü: Esc oder Start am Gamepad halten den ganzen Baum an, nur dieses Menü läuft weiter.

const SHADE := Color("221c26", 0.6)  # legt sich über das Bild, im dunklen Ton der Schriftränder im HUD
const WIDTH := 320.0
const GAP := 14
const FONT_SIZE := 30
const QUESTION := "Wirklich von vorn beginnen?\nDer alte Spielstand bleibt als Kopie erhalten."
const STUCK := "Der alte Spielstand ließ sich nicht aufheben.\nEs bleibt alles, wie es ist."

var sound: Sound
var savegame: Savegame
var _resume := Button.new()
var _mute := Button.new()
var _new := Button.new()
var _quit := Button.new()
var _list := VBoxContainer.new()
var _check := VBoxContainer.new()  # die Rückfrage zu „Neues Spiel“, sie steht dann anstelle des Menüs da
var _question := Label.new()
var _cancel := Button.new()
var _start := Button.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 0  # unter dem HUD: Dessen Quellenangaben müssen hell darüber stehen, das verlangen die Lizenzen
	hide()
	var shade := ColorRect.new()
	shade.color = SHADE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	for list: VBoxContainer in [_list, _check]:
		list.add_theme_constant_override("separation", GAP)
		middle.add_child(list)
	_question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_question.add_theme_font_size_override("font_size", FONT_SIZE)
	_check.add_child(_question)
	_check.hide()
	_resume.text = "Fortsetzen"
	_new.text = "Neues Spiel"
	_quit.text = "Beenden"
	_cancel.text = "Abbrechen"
	_start.text = "Neu beginnen"
	_resume.pressed.connect(_close)
	_mute.pressed.connect(_toggle_sound)
	_new.pressed.connect(_ask.bind(true))
	_cancel.pressed.connect(_ask.bind(false))
	_start.pressed.connect(_start_over)
	_quit.pressed.connect(savegame.write)
	_quit.pressed.connect(get_tree().quit)
	for button: Button in [_resume, _mute, _new, _quit, _cancel, _start]:
		button.custom_minimum_size.x = WIDTH
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER  # die Frage darüber ist breiter
		button.add_theme_font_size_override("font_size", FONT_SIZE)
		(_check if button in [_cancel, _start] else _list).add_child(button)
	# ui_accept kennt von Haus aus nur Tasten, damit bestätigt auch das Gamepad mit A
	var confirm := InputEventJoypadButton.new()
	confirm.button_index = JOY_BUTTON_A
	confirm.device = -1  # jedes Gamepad, wie bei den eingebauten ui-Aktionen
	InputMap.action_add_event("ui_accept", confirm)

func _unhandled_input(event: InputEvent) -> void:
	var back: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
	if visible and _check.visible and (back or event.is_action_pressed("pause")):
		_ask(false)  # zurück ins Menü, nicht gleich ins Spiel
	elif event.is_action_pressed("pause"):
		if visible:
			_close()
		else:
			_open()
	elif visible and event.is_action_pressed("ton"):
		_toggle_sound()  # Sound selbst bekommt bei angehaltenem Baum keine Eingaben

func _open() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_mute.text = sound.mute_text()
	show()
	_ask(false)
	_resume.grab_focus()

func _close() -> void:
	hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Die Rückfrage zeigen oder zurück ins Menü. Vorgewählt ist immer, was nichts verändert
func _ask(on: bool) -> void:
	_list.visible = not on
	_check.visible = on
	_question.text = QUESTION
	(_cancel if on else _new).grab_focus()

func _start_over() -> void:
	if not savegame.start_over():
		_question.text = STUCK
		_cancel.grab_focus()

func _toggle_sound() -> void:
	sound.toggle_mute()
	_mute.text = sound.mute_text()
