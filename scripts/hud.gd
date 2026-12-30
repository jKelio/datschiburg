class_name Hud
extends CanvasLayer
## Minikarte, Ortsnamen, Tacho und Hinweise, dazu Auftrag, Geld und was die Leute sagen.

const SPEECH := 4.0  # so lange bleibt Gesagtes stehen (s)
const SHORT := 45     # so viele Zeichen liest man in dieser Zeit
const READ := 15.0    # so viele weitere je Sekunde
# Muss sichtbar bleiben, das verlangen die Lizenzen
const CREDITS := "Karte © OpenStreetMap-Mitwirkende  ·  Gelände und Gebäude: Bayerische Vermessungsverwaltung – www.geodaten.bayern.de, CC BY 4.0, verändert"

var _names := PackedStringArray()    # Straßen und Plätze
var _spots := PackedVector2Array()   # Punkte darauf (x, z)
var _of := PackedInt32Array()        # Nummer des Namens zu jedem Punkt
var _search := 0.0
var _map := ColorRect.new()
var _place := Label.new()
var _speed := Label.new()
var _hint := Label.new()
var _shown := ""
var _note := ""
var _note_ends := 0
var _order := Label.new()   # der Auftrag, bis er erledigt ist
var _money := Label.new()
var _speech := Label.new()
var _speech_left := 0.0
var _queue: Array = []      # was im laufenden Gespräch noch gesagt wird
var _in_talk := false       # die Zeile, die gerade dasteht, gehört dazu
var _days := Label.new()    # so viele Tage bleiben bis zum Friedensfest
var _mission := Label.new() # die laufende Mission, bei der dritten mit Zeit und Ladung
var _licence := Label.new() # Punkte auf dem Führerschein, ohne ihn die Restzeit
var _report := Label.new()  # was gerade dazugekommen ist
var _report_left := 0.0

func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type canvas_item;
uniform sampler2D karte : filter_linear_mipmap, repeat_disable;
uniform vec2 ort; uniform float dreh; uniform float radius = 95.0; uniform float blick;
void fragment() {
	vec2 q = (UV - 0.5) * 2.0; float r = length(q); float fw = fwidth(r);
	vec2 m = mat2(vec2(cos(dreh), sin(dreh)), vec2(-sin(dreh), cos(dreh))) * q * radius + ort;
	vec3 c = texture(karte, (m - vec2(-1000.0, -600.0)) / 1600.0).rgb;
	vec2 a = mat2(vec2(cos(blick), sin(blick)), vec2(-sin(blick), cos(blick))) * q * 12.0; a.y += 0.25;
	float pf = max(abs(a.x) * 1.7 + a.y - 0.55, -a.y - 1.0 - 0.0);
	float pfeil = max(abs(a.x) * 2.1 - (a.y + 1.1), a.y - 0.7 + 0.35 * (1.0 - min(1.0, abs(a.x) * 1.6)));
	c = mix(c, vec3(1.0), 1.0 - smoothstep(0.0, 0.12, pfeil - 0.22)); c = mix(c, vec3(0.80, 0.17, 0.15), 1.0 - smoothstep(0.0, 0.12, pfeil));
	vec2 n = mat2(vec2(cos(-dreh), sin(-dreh)), vec2(-sin(-dreh), cos(-dreh))) * vec2(0.0, -0.86);
	c = mix(c, vec3(0.13, 0.11, 0.15), 1.0 - smoothstep(0.085, 0.085 + fw, length(q - n)));
	c = mix(c, vec3(1.0), (1.0 - smoothstep(0.035, 0.035 + fw, length(q - n))));
	c = mix(c, vec3(0.13, 0.11, 0.15), smoothstep(0.955 - fw, 0.955, r));
	COLOR = vec4(c, 1.0 - smoothstep(1.0 - fw, 1.0, r));
}"""
	mat.set_shader_parameter("karte", load("res://assets/stadt/minikarte.png"))
	_map.material = mat
	_map.custom_minimum_size = Vector2(230, 230)
	_map.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 28)
	add_child(_map)
	var credit := Label.new()
	credit.name = "Quellen"
	credit.text = CREDITS
	credit.add_theme_font_size_override("font_size", 13)
	credit.add_theme_color_override("font_outline_color", Color("221c26"))
	credit.add_theme_constant_override("outline_size", 4)
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 6)
	credit.offset_left = 34
	add_child(credit)
	for item in [[_place, 38, Control.PRESET_BOTTOM_RIGHT, 30], [_speed, 30, Control.PRESET_BOTTOM_RIGHT, 84], [_hint, 26, Control.PRESET_CENTER_BOTTOM, 60],
			[_speech, 30, Control.PRESET_CENTER_BOTTOM, 112], [_order, 30, Control.PRESET_CENTER_TOP, 24], [_money, 30, Control.PRESET_TOP_RIGHT, 30],
			[_mission, 26, Control.PRESET_CENTER_TOP, 68], [_days, 26, Control.PRESET_TOP_LEFT, 30],
			[_licence, 26, Control.PRESET_TOP_RIGHT, 30], [_report, 26, Control.PRESET_TOP_RIGHT, 30]]:
		var l: Label = item[0]
		var font := FontVariation.new()
		font.base_font = ThemeDB.fallback_font
		font.variation_embolden = 0.9
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", item[1])
		l.add_theme_color_override("font_outline_color", Color("221c26"))
		l.add_theme_constant_override("outline_size", 10)
		l.set_anchors_and_offsets_preset(item[2], Control.PRESET_MODE_MINSIZE, item[3] if l != _speed else 30)
		var centered: bool = item[2] == Control.PRESET_CENTER_BOTTOM or item[2] == Control.PRESET_CENTER_TOP
		var left: bool = item[2] == Control.PRESET_TOP_LEFT
		var top: bool = item[2] == Control.PRESET_CENTER_TOP or item[2] == Control.PRESET_TOP_RIGHT or left
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH if centered else (Control.GROW_DIRECTION_END if left else Control.GROW_DIRECTION_BEGIN)
		l.grow_vertical = Control.GROW_DIRECTION_END if top else Control.GROW_DIRECTION_BEGIN
		if l == _speed:
			l.offset_bottom = -84
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else (HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT)
		add_child(l)
	for l: Label in [_licence, _report]:  # beide unter dem Geld
		l.offset_top = 74.0 if l == _licence else 112.0
		l.offset_bottom = l.offset_top

## places = [[Name, [Ost, Nord, Ost, Nord ...]], ...]
func load_places(places: Array) -> void:
	for entry: Array in places:
		for i in range(0, entry[1].size(), 2):
			_spots.append(Vector2(entry[1][i], -entry[1][i + 1]))
			_of.append(_names.size())
		_names.append(entry[0])

## Nächster Punkt auf einer benannten Straße oder einem Platz
func _nearest(p: Vector2) -> int:
	var best := 0
	for i in _spots.size():
		if p.distance_squared_to(_spots[i]) < p.distance_squared_to(_spots[best]):
			best = i
	return best

## Nächste benannte Stelle, an der man auch stehen kann: Am Kartenrand liegen einige hinter der unsichtbaren Wand, dort
## fiele man aus der Welt
func street_near(at: Vector3) -> Vector3:
	var p := Vector2(at.x, at.z)
	var best := Vector2.INF
	for spot in _spots:
		if City.AREA.grow(-10.0).has_point(spot) and p.distance_squared_to(spot) < p.distance_squared_to(best):
			best = spot
	return Terrain.on(best.x, best.y)

func place_at(p: Vector2) -> String:
	var i := _nearest(p)
	return _names[_of[i]] if _spots[i].distance_to(p) < 60.0 else "Innenstadt"

## Kurze Meldung, sie verdrängt so lange den Hinweis
func note(text: String) -> void:
	_note = text
	_note_ends = Time.get_ticks_msec() + 1500
	_hint.text = text  # bei angehaltenem Baum läuft update() nicht

## Was jemand sagt, über dem Hinweis. Ein laufendes Gespräch geht danach weiter, die unterbrochene Zeile kommt noch einmal.
## Zählt mit delta, bei angehaltenem Spiel bleibt alles stehen
func say(text: String) -> void:
	if _in_talk and _speech_left > 1.0:
		_queue.push_front(_speech.text)
	_in_talk = false
	_show_line(text)

## Ein Gespräch: eine Zeile nach der anderen, die letzte verschwindet von selbst. Ein früheres ist damit vorbei
func talk(lines: Array) -> void:
	_queue = lines.duplicate()
	_next_line()

## Vom Gespräch steht nur noch die letzte Zeile da, oder es ist schon vorbei
func is_ending() -> bool:
	return _queue.is_empty()

func _next_line() -> void:
	_in_talk = true
	_show_line(_queue.pop_front())

func _show_line(text: String) -> void:
	_speech.text = text
	_speech.visible = true
	_speech_left = SPEECH + maxf(0.0, text.length() - SHORT) / READ

## Was mit dem Führerschein gerade geschehen ist, unter dem Punktestand
func report(text: String) -> void:
	_report.text = text
	_report_left = SPEECH + maxf(0.0, text.length() - SHORT) / READ

## Der Punktestand steht da, sobald man Punkte hat oder am Steuer sitzt, ohne Führerschein die Restzeit
func show_licence(points: int, banned: float, driving: bool) -> void:
	if banned > 0.0:
		_licence.text = "Führerschein weg: noch %d:%02d" % [ceili(banned) / 60, ceili(banned) % 60]
	else:
		_licence.text = "Punkte: %d von %d" % [points, Licence.LIMIT] if points > 0 or driving else ""

func _physics_process(delta: float) -> void:
	_report_left -= delta
	_report.visible = _report_left > 0.0
	_speech_left -= delta
	if _speech_left > 0.0:
		return
	if _queue:
		_next_line()
	else:
		_speech.visible = false

func show_days(days: int) -> void:
	_days.text = "Noch %d Tage bis zum Friedensfest" % days

## Leer heißt keine Mission
func show_mission(text: String) -> void:
	_mission.text = text

## Der Auftrag, leer heißt keiner
func show_order(destination: String) -> void:
	_order.text = "Auftrag: " + destination if destination else ""

func show_money(cents: int) -> void:
	_money.text = euro(cents)

static func euro(cents: int) -> String:
	return "%d,%02d €" % [cents / 100, cents % 100]

func update(who: Node3D, view_yaw: float, kmh: float, hint: String) -> void:
	var mat: ShaderMaterial = _map.material
	mat.set_shader_parameter("ort", Vector2(who.global_position.x, who.global_position.z))
	mat.set_shader_parameter("dreh", -view_yaw)
	mat.set_shader_parameter("blick", who.global_rotation.y - view_yaw)
	_search -= get_process_delta_time()
	if _search <= 0.0:
		_search = 0.3
		var here := place_at(Vector2(who.global_position.x, who.global_position.z))
		if here != _shown:
			_shown = here
			_place.text = here
			_place.modulate.a = 0.0
			create_tween().tween_property(_place, "modulate:a", 1.0, 0.6)
	_speed.text = "" if kmh < 0.0 else "%d km/h" % roundi(kmh)
	_hint.text = _note if Time.get_ticks_msec() < _note_ends else hint
