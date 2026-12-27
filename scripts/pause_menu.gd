class_name PauseMenu
extends CanvasLayer
## Pausenmenü: Esc oder Start am Gamepad halten den ganzen Baum an, nur dieses Menü läuft weiter.

const SHADE := Color("221c26", 0.6)  # legt sich über das Bild, im dunklen Ton der Schriftränder im HUD
const WIDTH := 320.0
const GAP := 14
const FONT_SIZE := 30

var sound: Sound
var _resume := Button.new()
var _mute := Button.new()
var _quit := Button.new()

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
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", GAP)
	middle.add_child(list)
	_resume.text = "Fortsetzen"
	_quit.text = "Beenden"
	_resume.pressed.connect(_close)
	_mute.pressed.connect(_toggle_sound)
	_quit.pressed.connect(get_tree().quit)
	for button: Button in [_resume, _mute, _quit]:
		button.custom_minimum_size.x = WIDTH
		button.add_theme_font_size_override("font_size", FONT_SIZE)
		list.add_child(button)
	# ui_accept kennt von Haus aus nur Tasten, damit bestätigt auch das Gamepad mit A
	var confirm := InputEventJoypadButton.new()
	confirm.button_index = JOY_BUTTON_A
	confirm.device = -1  # jedes Gamepad, wie bei den eingebauten ui-Aktionen
	InputMap.action_add_event("ui_accept", confirm)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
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
	_resume.grab_focus()

func _close() -> void:
	hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _toggle_sound() -> void:
	sound.toggle_mute()
	_mute.text = sound.mute_text()
