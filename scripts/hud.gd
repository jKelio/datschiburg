class_name Hud
extends CanvasLayer
## Minikarte, Ortsnamen, Tacho und Hinweise.

const PLACES := [["Rathausplatz", -20, -18], ["Rathausplatz", -30, 14], ["Rathausplatz", 5, -30], ["Fischmarkt", 34, 6], ["Am Perlachberg", 66, 58], ["Karolinenstraße", 4, 92], ["Karolinenstraße", -8, 150],
	["Philippine-Welser-Straße", -66, -36], ["Philippine-Welser-Straße", -72, -90], ["Annastraße", -124, -5], ["Annastraße", -130, 60], ["Steingasse", -50, 62], ["Unter dem Bogen", -99, -2], ["Elias-Holl-Platz", 96, -40],
	["Hunoldsgraben", 72, -90], ["Hunoldsgraben", 100, -190], ["Obstmarkt", -51, 220], ["Karlstraße", -50, 165], ["Leonhardsberg", 80, 184], ["Schmiedberg", 9, 230], ["Hoher Weg", -32, 316], ["Hoher Weg", -44, 400], ["Domplatz", -102, 362],
	["Fronhof", -166, 390], ["Frauentorstraße", -112, 528], ["Peutingerstraße", -80, 334], ["Spenglergäßchen", 0, 339], ["Moritzplatz", -4, -196], ["Moritzplatz", 30, -190], ["Maximilianstraße", 16, -90], ["Maximilianstraße", 20, -130],
	["Maximilianstraße", 62, -250], ["Maximilianstraße", 80, -311], ["Maximilianstraße", 97, -372], ["Maximilianstraße", 114, -434], ["Maximilianstraße", 131, -507], ["Maximilianstraße", 143, -566], ["Maximilianstraße", 152, -620], ["Fuggerplatz", -76, -153],
	["Judenberg", 58, -161], ["Bürgermeister-Fischer-Straße", -70, -220], ["Zeugplatz", -45, -303], ["Apothekergäßchen", -3, -292], ["Katharinengasse", 1, -436], ["Hallstraße", 60, -503], ["Kapuzinergasse", 58, -593], ["Ulrichsplatz", 162, -690],
	["Ulrichsplatz", 158, -745], ["Armenhausgasse", 65, -649], ["Milchberg", 205, -760], ["Weite Gasse", 60, -774], ["Kitzenmarkt", 53, -864], ["Wintergasse", 98, -267], ["Dominikanergasse", 170, -381], ["Predigerberg", 209, -480]]

var _map := ColorRect.new()
var _place := Label.new()
var _speed := Label.new()
var _hint := Label.new()
var _shown := ""

func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type canvas_item;
uniform sampler2D karte : filter_linear_mipmap, repeat_disable;
uniform vec2 ort; uniform float dreh; uniform float radius = 95.0; uniform float blick;
void fragment() {
	vec2 q = (UV - 0.5) * 2.0; float r = length(q); float fw = fwidth(r);
	vec2 m = mat2(vec2(cos(dreh), sin(dreh)), vec2(-sin(dreh), cos(dreh))) * q * radius + ort;
	vec3 c = texture(karte, (m - vec2(-195.0, -592.0)) / vec2(495.0, 1567.0)).rgb;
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
	credit.text = "Karte © OpenStreetMap-Mitwirkende"
	credit.add_theme_font_size_override("font_size", 13)
	credit.add_theme_color_override("font_outline_color", Color("221c26"))
	credit.add_theme_constant_override("outline_size", 4)
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 6)
	credit.offset_left = 34
	add_child(credit)
	for item in [[_place, 38, Control.PRESET_BOTTOM_RIGHT, 30], [_speed, 30, Control.PRESET_BOTTOM_RIGHT, 84], [_hint, 26, Control.PRESET_CENTER_BOTTOM, 60]]:
		var l: Label = item[0]
		var font := FontVariation.new()
		font.base_font = ThemeDB.fallback_font
		font.variation_embolden = 0.9
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", item[1])
		l.add_theme_color_override("font_outline_color", Color("221c26"))
		l.add_theme_constant_override("outline_size", 10)
		l.set_anchors_and_offsets_preset(item[2], Control.PRESET_MODE_MINSIZE, item[3] if l != _speed else 30)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH if l == _hint else Control.GROW_DIRECTION_BEGIN
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		if l == _speed:
			l.offset_bottom = -84
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if l == _hint else HORIZONTAL_ALIGNMENT_RIGHT
		add_child(l)

static func place_at(p: Vector2) -> String:
	var best := "Innenstadt"
	var dist := 70.0
	for e in PLACES:
		var d := p.distance_to(Vector2(e[1], e[2]))
		if d < dist:
			dist = d
			best = e[0]
	return best

func update(who: Node3D, view_yaw: float, kmh: float, hint: String) -> void:
	var mat: ShaderMaterial = _map.material
	mat.set_shader_parameter("ort", Vector2(who.global_position.x, who.global_position.z))
	mat.set_shader_parameter("dreh", -view_yaw)
	mat.set_shader_parameter("blick", who.global_rotation.y - view_yaw)
	var here := place_at(Vector2(who.global_position.x, -who.global_position.z))
	if here != _shown:
		_shown = here
		_place.text = here
		_place.modulate.a = 0.0
		create_tween().tween_property(_place, "modulate:a", 1.0, 0.6)
	_speed.text = "" if kmh < 0.0 else "%d km/h" % roundi(kmh)
	_hint.text = hint
