class_name Daylight
extends Node
## Sonne, Mond, Himmel und Luft zu jeder Uhrzeit, dazu die Lampen der Stadt. [T] stellt die Uhr zur nächsten Tageszeit vor.
## Die Lufthülle hat werkzeuge/luft.py vorgerechnet, den Himmel zeichnet himmel.gdshader. Beide benutzen dieselben Zahlen wie _air().
##
## Helligkeiten gelten für das Auge, das sich an die Dämmerung gewöhnt (EYE). Am Nachmittag ist der Faktor 1, dafür sind die Farben
## aller Oberflächen eingestellt. Lampen und Fenster behalten ihre Helligkeit, darum fallen sie erst abends auf.

const TIMES := [["Nachmittag", 16.0], ["Abend", 20.3], ["Dämmerung", 21.35], ["Nacht", 23.5], ["Morgen", 6.9]]
const LATITUDE := 48.37
const DECLINATION := 20.21  # Ende Juli
const NOON := 13.393        # Sommerzeit: Dann steht die Sonne im Süden. Um 16 Uhr fallen die Schatten auf dem Rathausplatz am schönsten.
const SUN := 2.7            # Stärke des Sonnenlichts am Nachmittag
const SPACE := 6.7          # die Sonne über der Lufthülle, im Maß des Himmels
const WHITE := Color(1.0, 0.871, 0.694)  # Farbe der Nachmittagssonne, linear
const MOON_AT := Vector3(-0.52, 0.56, 0.645)  # steht still, das merkt niemand
const MOON := Color(0.50, 0.66, 1.0)
const MOONLIGHT := 0.13
## Höhe der Sonne in Grad -> so viel empfindlicher ist das Auge als am Nachmittag. Es gleicht nur einen Teil aus, darum wird es dunkel.
const EYE := [[-18.0, 150.0], [-9.0, 120.0], [-6.0, 60.0], [-3.0, 34.0], [0.0, 8.0], [3.0, 3.6], [8.0, 2.0], [15.0, 1.4], [30.0, 1.07], [47.0, 1.0]]
## Mit nur drei Farben gerechnet wird der Himmel nach Sonnenuntergang lila. In Wirklichkeit macht ihn das Ozon blau.
const DUSK := Vector3(0.33, 0.95, 1.45)
const GROUND := 6360.0
const TOP := 6460.0
const HERE := 0.49
const RAYLEIGH := Vector3(5.802e-3, 13.558e-3, 33.1e-3)
const OZONE := Vector3(0.650e-3, 1.881e-3, 0.085e-3)
const MIE := 3.996e-3 * 1.6
const MIE_LOST := 4.44e-3 * 1.6

var hour := 16.0
var goal := 16.0        # dahin läuft die Uhr gerade
var clouds := 0.25      # so viel vom Himmel ist bewölkt
var light := DirectionalLight3D.new()  # bei Tag die Sonne, bei Nacht der Mond
var env := Environment.new()
var world := WorldEnvironment.new()
var town := Vector4(1, 0, 0.035, 1)  # dasselbe wie stadtlicht in den Shadern: Tageslicht, Lampen, Anteil heller Fenster und Läden
var night := 0.0        # 0 bei Tag, 1 wenn die Laternen voll leuchten
var _sky := ShaderMaterial.new()
var _through: Image     # Sonnenlicht, das durch die Luft kommt
var _again: Image       # mehrfach gestreutes Licht
var _wind := 0.0
var _blue := 0.0        # wie weit die Dämmerung ist
var _shown := 0.0       # Wind, mit dem das Umgebungslicht zuletzt gerechnet wurde

func setup() -> void:
	_through = (load("res://assets/material/luft_durch.hdr") as Texture2D).get_image()
	_again = (load("res://assets/material/luft_mehrfach.hdr") as Texture2D).get_image()
	light.light_angular_distance = 0.0  # mit der echten Größe der Sonne zerfallen die weichen Kanten in Punkte
	light.shadow_enabled = true
	light.shadow_blur = 1.0
	light.shadow_bias = 0.05
	light.shadow_normal_bias = 1.0
	light.directional_shadow_max_distance = 260.0
	light.directional_shadow_split_1 = 0.07
	light.directional_shadow_split_2 = 0.2
	light.directional_shadow_split_3 = 0.45
	light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(light)

	_sky.shader = load("res://shaders/himmel.gdshader")
	_sky.set_shader_parameter("luft_durch", load("res://assets/material/luft_durch.hdr"))
	_sky.set_shader_parameter("luft_mehrfach", load("res://assets/material/luft_mehrfach.hdr"))
	_sky.set_shader_parameter("rauschen3", load("res://assets/material/wolken.png"))
	_sky.set_shader_parameter("mond", MOON_AT.normalized())
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL  # verteilt die Rechnung auf mehrere Bilder
	env.sky.sky_material = _sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	env.tonemap_agx_contrast = 1.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.0
	env.ssao_light_affect = 0.1
	env.ssil_enabled = true
	env.ssr_enabled = true
	env.ssr_max_steps = 96
	# SDFGI ist ausprobiert und verworfen: In engen Gassen wird es viel zu dunkel, und es kostet am meisten.
	# Dunst: nah fast keiner, am Rand der Karte deckt er ganz und hat dort die Farbe des Himmels am Horizont
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 1.0
	env.fog_depth_begin = 60.0
	env.fog_depth_end = 2400.0
	env.fog_depth_curve = 2.0
	env.fog_light_energy = 1.0
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_bloom = 0.0
	world.environment = env
	add_child(world)
	show_time(hour)

## Zur nächsten Tageszeit. Die Uhr läuft in ein paar Sekunden dorthin, damit man die Sonne wandern sieht.
func next() -> String:
	var now := fposmod(goal, 24.0)
	for i in TIMES.size():
		if absf(TIMES[i][1] - now) < 0.01:
			var to: Array = TIMES[(i + 1) % TIMES.size()]
			goal += fposmod(to[1] - now, 24.0)
			return to[0]
	goal += fposmod(TIMES[0][1] - now, 24.0)
	return TIMES[0][0]

func _process(delta: float) -> void:
	_wind += delta
	RenderingServer.global_shader_parameter_set("himmelszeit", _wind)
	if hour != goal:
		var left := goal - hour
		hour = goal if left < 0.004 else hour + minf(left, delta * maxf(minf(left * 1.6, 2.2), 0.05))
		if hour == goal:
			hour = fposmod(hour, 24.0)
			goal = hour
		show_time(hour)
	elif _wind - _shown > 20.0:  # die Wolken sind weitergezogen, das Umgebungslicht folgt
		_shown = _wind
		_sky.set_shader_parameter("stand", _wind)

## Wolken an eine feste Stelle schieben. Prüfungen, die Helligkeiten vergleichen, sehen so immer denselben Himmel: Steht oben
## gerade keine Wolke, kommt nur ein Drittel des Umgebungslichts auf das Pflaster.
func drift_to(seconds: float) -> void:
	_wind = seconds
	RenderingServer.global_shader_parameter_set("himmelszeit", _wind)
	_sky.set_shader_parameter("stand", _wind)
	show_time(hour)

## Richtung zur Sonne
static func to_sun(at: float) -> Vector3:
	var h := deg_to_rad((at - NOON) * 15.0)
	var lat := deg_to_rad(LATITUDE)
	var dec := deg_to_rad(DECLINATION)
	return Vector3(-cos(dec) * sin(h), sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(h), sin(lat) * cos(dec) * cos(h) - cos(lat) * sin(dec)).normalized()

func show_time(at: float) -> void:
	var sun := to_sun(at)
	var degrees := rad_to_deg(asin(sun.y))
	var eye := 1.0
	for i in EYE.size() - 1:
		if degrees >= EYE[i][0]:
			eye = exp(lerpf(log(EYE[i][1]), log(EYE[i + 1][1]), clampf((degrees - EYE[i][0]) / (EYE[i + 1][0] - EYE[i][0]), 0.0, 1.0)))
	night = smoothstep(3.0, -5.0, degrees)
	var stars := smoothstep(-5.0, -11.0, degrees)
	var power := SPACE * eye
	_blue = smoothstep(2.0, -4.0, degrees)

	# Das Licht auf der Straße: tief stehende Sonne ist rot und schwach, weil sie durch viel Luft muss
	var clear := _read(_through, sun.y, HERE)
	var noon := _read(_through, to_sun(16.0).y, HERE)
	var warm := Vector3(clear.x / noon.x * WHITE.r, clear.y / noon.y * WHITE.g, clear.z / noon.z * WHITE.b) * SUN * eye
	warm *= smoothstep(-1.2, 1.5, degrees)
	var from := sun
	if degrees < -6.0:
		from = MOON_AT.normalized()
		warm = Vector3(MOON.r, MOON.g, MOON.b) * MOONLIGHT * stars
	light.basis = Basis.looking_at(-from, Vector3.UP)
	RenderingServer.global_shader_parameter_set("sonne", from)

	# Horizont: quer zur Sonne gemessen, zur Sonne hin kommt das gestreute Licht dazu
	var flat := Vector3(sun.x, 0.0, sun.z).normalized()
	var aside := (_air(_low(flat.rotated(Vector3.UP, 1.57)), sun) + _air(_low(flat.rotated(Vector3.UP, -1.57)), sun) + _air(_low(-flat), sun)) / 3.0 * power
	var toward := _air(_low(flat), sun) * power
	var glow := Vector3(0.056, 0.041, 0.029) * smoothstep(-2.0, -9.0, degrees)  # über der Stadt
	var dark := Vector3(0.017, 0.027, 0.054) * smoothstep(-3.0, -12.0, degrees)
	var grey := aside.dot(Vector3(0.21, 0.72, 0.07))
	var haze := aside.lerp(Vector3(grey, grey, grey), 0.4) + dark * 1.6 + glow  # unten in der Luft hängt Staub, der alle Farben gleich streut
	env.fog_light_color = Color(haze.x, haze.y, haze.z).linear_to_srgb()
	# Den hellen Dunst zur Sonne hin hängt Godot an das Licht der Sonne. In der Dämmerung bleibt dafür ein Rest davon stehen, der
	# sonst nichts beleuchtet.
	var scatter := 0.0
	var extra := toward - aside
	if degrees > -6.0:
		if warm.y > 0.02:
			scatter = clampf(extra.y / (warm.y * PI), 0.0, 0.25)
		else:
			warm = extra.max(Vector3.ZERO) * 0.002 / maxf(maxf(extra.x, extra.y), maxf(extra.z, 0.0001))
			scatter = maxf(extra.x, 0.0) / (0.002 * PI)
	env.fog_sun_scatter = scatter
	var most := maxf(warm.x, maxf(warm.y, maxf(warm.z, 0.0001)))
	light.light_energy = most
	light.light_color = Color(warm.x / most, warm.y / most, warm.z / most).linear_to_srgb()
	_sky.set_shader_parameter("sonne", sun)
	_sky.set_shader_parameter("sonnenkraft", power)
	_sky.set_shader_parameter("blaue_stunde", _blue)
	_sky.set_shader_parameter("nacht", stars)
	_sky.set_shader_parameter("nachthimmel", dark)
	_sky.set_shader_parameter("stadtschein", glow)
	_sky.set_shader_parameter("dunst", haze)
	_sky.set_shader_parameter("streulicht", Vector4(warm.x * PI, warm.y * PI, warm.z * PI, scatter))

	# Wolken: Die Sonne trifft sie noch, wenn sie für die Straße schon untergegangen ist
	var high := _read(_through, sun.y, 2.0) * power * 1.55
	var zenith := _air(Vector3(0.0, 1.0, 0.0), sun) * power
	var ground := (warm * maxf(from.y, 0.0) + zenith) * 0.15
	if degrees < -6.0:
		_sky.set_shader_parameter("wolken_zum_licht", MOON_AT.normalized())
		high = Vector3(MOON.r, MOON.g, MOON.b) * MOONLIGHT * PI * 1.4 * stars
	else:
		_sky.set_shader_parameter("wolken_zum_licht", sun)
	_sky.set_shader_parameter("wolken_licht", high)
	_sky.set_shader_parameter("wolken_oben", zenith + dark)
	_sky.set_shader_parameter("wolken_unten", ground + glow * 0.8)
	_sky.set_shader_parameter("bewoelkt", clouds)
	_shown = _wind
	if "--luft" in OS.get_cmdline_user_args():
		print("%5.2f Uhr, Sonne %5.1f Grad, Auge %5.1f, Licht %s x %.3f, Dunst %s, Streuung %.3f, Zenit %s" % [at, degrees, eye, light.light_color, light.light_energy, haze, scatter, zenith])

	env.glow_intensity = lerpf(0.25, 0.42, night)
	env.glow_hdr_threshold = lerpf(4.0, 1.1, night)  # bei Tag nur Glanzlichter, keine weißen Wände
	var day := (warm.y * maxf(from.y, 0.0) + aside.y) / (SUN * WHITE.g * 0.742 + 0.55)
	town = Vector4(day, night, _windows(at), _shops(at))
	RenderingServer.global_shader_parameter_set("stadtlicht", town)

## Anteil der Fenster, hinter denen Licht brennt
static func _windows(at: float) -> float:
	var h := fposmod(at, 24.0)
	return 0.035 + 0.40 * smoothstep(19.5, 21.5, h) * (1.0 - 0.75 * smoothstep(22.2, 24.0, h)) + 0.07 * smoothstep(3.0, 0.0, h) + 0.18 * smoothstep(5.0, 6.5, h) * smoothstep(9.0, 7.0, h)

static func _shops(at: float) -> float:
	var h := fposmod(at, 24.0)
	return 1.0 if h > 7.0 and h < 20.5 else 0.62

static func _low(flat: Vector3) -> Vector3:
	return (flat + Vector3.UP * 0.07).normalized()

## Himmelslicht aus einer Richtung, dieselbe Rechnung wie luft() in himmel.gdshader
func _air(ray: Vector3, sun: Vector3) -> Vector3:
	var start := GROUND + HERE
	var up := maxf(ray.y, 0.004)
	var far := -start * up + sqrt(start * start * (up * up - 1.0) + TOP * TOP)
	var c := ray.dot(sun)
	var pr := 3.0 / (16.0 * PI) * (1.0 + c * c)
	var pm := 3.0 / (8.0 * PI) * 0.36 / 2.64 * (1.0 + c * c) / pow(1.64 - 1.6 * c, 1.5)
	var sum := Vector3.ZERO
	var left := Vector3.ONE
	var a := 0.0
	for i in 20:
		var b := far * pow((i + 1) / 20.0, 2.4)
		var p := Vector3(0.0, start, 0.0) + ray * (a + b) * 0.5
		var step := b - a
		a = b
		var h := p.length()
		var ms := p.dot(sun) / h
		h -= GROUND
		var sr := RAYLEIGH * exp(-h / 8.0)
		var sm := exp(-h / 1.2)
		var lost := sr + Vector3.ONE * sm * MIE_LOST + OZONE * maxf(1.0 - absf(h - 25.0) / 15.0, 0.0)
		var s := _read(_through, ms, h) * (sr * pr + Vector3.ONE * sm * MIE * pm) + _read(_again, ms, h) * (sr + Vector3.ONE * sm * MIE)
		var k := Vector3(exp(-lost.x * step), exp(-lost.y * step), exp(-lost.z * step))
		sum += left * s * (Vector3.ONE - k) / lost
		left *= k
	return sum * Vector3.ONE.lerp(DUSK, _blue * (1.0 - exp(-ray.y * 5.0) * (0.5 + 0.5 * Vector3(ray.x, 0.0, ray.z).normalized().dot(Vector3(sun.x, 0.0, sun.z).normalized()))))

func _read(image: Image, up: float, km: float) -> Vector3:
	var x := clampf((0.5 + 0.5 * signf(up) * sqrt(absf(up))) * image.get_width() - 0.5, 0.0, image.get_width() - 1.001)
	var y := clampf(sqrt(clampf(km, 0.0, 100.0) / 100.0) * image.get_height() - 0.5, 0.0, image.get_height() - 1.001)
	var i := int(x)
	var j := int(y)
	var c := image.get_pixel(i, j).lerp(image.get_pixel(i + 1, j), x - i).lerp(image.get_pixel(i, j + 1).lerp(image.get_pixel(i + 1, j + 1), x - i), y - j)
	return Vector3(c.r, c.g, c.b)
