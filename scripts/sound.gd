class_name Sound
extends Node3D
## Die Geräusche der Stadt. Eigene Schritte und das eigene Auto klingen in der Mitte, alles andere kommt aus seiner Richtung,
## gehört wird von der Kamera aus. Die Töne schreibt werkzeuge/toene.py, dort sind alle Schleifen gleich laut.

signal sounded(id: String, at: Vector3)  # jeder einzelne Ton, für den Selbsttest

## Lautstärke der vier Gruppen in dB. Hier stimmt man das Ganze ab, alle anderen Pegel in dieser Datei sind nur Verhältnisse.
const VOLUME := {Spieler = 0.0, Verkehr = 0.0, Umgebung = 0.0, Glocken = 0.0}
const MOST := 32  # laufen so viele Töne, fängt kein neuer an. Nur eigene Einzeltöne, Klingel, Glocken, Zugtüren und Pfiffe kommen immer durch.
## Was von einer Stelle in der Stadt kommt: Gruppe, Pegel in dB, in diesem Abstand in Metern gilt er, ab dann ist es nicht mehr
## zu hören, und so viel dB verlieren die Höhen auf dem Weg dorthin
const PLACED := {
	schritt = ["Umgebung", -11.0, 3.0, 16.0, -6.0],
	spatz = ["Umgebung", -13.0, 9.0, 50.0, -6.0],
	buchfink = ["Umgebung", -12.0, 11.0, 60.0, -6.0],
	tauben = ["Umgebung", -16.0, 5.0, 45.0, -6.0],
	brunnen = ["Umgebung", -11.0, 7.0, 55.0, -9.0],
	bach = ["Umgebung", -18.0, 4.0, 32.0, -9.0],
	verkehr_stand = ["Verkehr", -11.0, 4.0, 45.0, -12.0],
	verkehr_fahrt = ["Verkehr", -2.0, 4.0, 80.0, -12.0],
	hupe = ["Verkehr", -4.0, 6.0, 120.0, -12.0],
	bahn_motor = ["Verkehr", -5.0, 5.0, 90.0, -12.0],
	bahn_rollen = ["Verkehr", -3.0, 5.0, 100.0, -12.0],
	bahn_glocke = ["Verkehr", -3.0, 7.0, 160.0, -9.0],
	zug_lok = ["Verkehr", -11.0, 6.0, 120.0, -12.0],
	zug_rollen = ["Verkehr", -2.0, 7.0, 260.0, -12.0],
	zug_tueren_auf = ["Verkehr", -9.0, 4.0, 55.0, -9.0],
	zug_tueren_zu = ["Verkehr", -7.0, 4.0, 55.0, -9.0],
	zug_piepen = ["Verkehr", -8.0, 4.0, 45.0, -6.0],
	zug_pfiff = ["Verkehr", -4.0, 12.0, 450.0, -9.0],
	perlach_viertel = ["Glocken", -5.5, 170.0, 1500.0, -30.0],
	perlach_stunde = ["Glocken", -3.5, 170.0, 2000.0, -30.0],
	dom = ["Glocken", -1.5, 130.0, 2600.0, -30.0],
	st_ulrich = ["Glocken", -1.5, 130.0, 2600.0, -30.0],
}
const ENDLESS := ["brunnen", "bach", "stadt", "menge"]  # OGG-Dateien kennen keine Schleifenmarke, WAV schon
const TOWERS := {perlach_viertel = Vector3(25.3, 57, -24.5), perlach_stunde = Vector3(25.3, 57, -24.5), dom = Vector3(-90.1, 38, -410.1), st_ulrich = Vector3(187.1, 52, 820.6)}
const QUARTER := 2.0  # Sekunden zwischen den Viertelschlägen, dieser Wert ist geschätzt
const HOUR := 2.32    # und zwischen den Stundenschlägen, die Pause davor ist PAUSE. Beides ist an einer Tonaufnahme gemessen.
const PAUSE := 3.6
## Gangarten der Spielfigur: bis zu diesem Tempo diese Animation, wie in player.gd. Jede fängt dort von vorn an, und der
## erste Fuß setzt nach dem Teil TOUCH eines Schritts auf.
const GAITS := [[2.4, "Walk"], [5.6, "Jog_Fwd"], [INF, "Sprint"]]
const TOUCH := 0.13
const REVS := [850.0, 1700.0, 3000.0, 5000.0]  # Drehzahlen der Aufnahmen motor_leer und motor_last
const GEARS := [0.16, 0.3, 0.47, 0.7, 1.0]     # so weit reicht jeder Gang, gemessen am Höchsttempo des Autos
## Rutscht ein Reifen so schnell quer über den Boden (m/s), beginnt er zu quietschen, beim zweiten Wert ist er am lautesten.
## Vorn liegen die Werte höher: Mit der Tastatur lenkt man immer ganz, da schieben die Vorderräder in jeder normalen Kurve.
const SQUEAL := {vorn = Vector2(2.6, 6.5), hinten = Vector2(0.9, 4.5)}
const SOFT := 1.4     # ab dieser Tempoänderung (m/s) ist es ein Aufprall
const HARD := 4.5     # und ab dieser ein schwerer

## Zwei Schleifen für ein fremdes Auto oder eine Bahn: eine fürs Stehen oder den Antrieb, eine fürs Rollen
class Pair extends Node3D:
	var who: Node3D
	var wanted := false
	var gain := 0.0
	var pace := 0.0
	var strain := 0.0
	var loops: Array[AudioStreamPlayer3D] = []

var clock: Callable = Time.get_time_dict_from_system  # im Selbsttest steht hier eine gestellte Uhr
var sounds := {}   # Name -> Ton
var rpm := 0.0     # gedachte Drehzahl des eigenen Motors
var gear := 0
var _kinds := {}   # Name ohne Nummer -> alle Fassungen
var _wet := false  # die Spielfigur ist im Wasser
var _climbs := false
var _stroke := 0.0
var _all: Array[Node] = []
var _beat := 0
var _ear := Vector2.ZERO
# Eigenes
var _shots: Array[AudioStreamPlayer] = []
var _motor: Array[AudioStreamPlayer] = []  # zweimal leer, zweimal unter Last, je für die Drehzahl darunter und darüber
var _tyres: AudioStreamPlayer
var _skid: AudioStreamPlayer
var _horn: AudioStreamPlayer
var _gait := -1
var _phase := 0.0
var _aloft := 0.0
var _car: Car
var _wheels: Array[VehicleWheel3D] = []
var _running := 0.0
var _load := 0.0
var _shift := 0.0
var _haste := 0.0   # wie viel Gas zuletzt gegeben wurde, danach richtet sich, wann geschaltet wird
var _slide := 0.0
var _rolling := 0.0
var _hoot := 0.0
var _velocity := Vector3.ZERO
var _jolt := 0.0
var _dented := 0
# Umgebung
var _around: Array[AudioStreamPlayer3D] = []
var _cars: Array[Pair] = []
var _trams: Array[Pair] = []
var _trains: Array[Pair] = []
var _station: Array[AudioStreamPlayer3D] = []  # Türen und Pfiffe der Züge
var _treads := {}  # Passant -> Teil des Schritts
var _beds := {}    # Name -> [Abspieler, Lautstärke, Ziel]
var _trees := {}   # Feld von 30 m -> Kronen
var _water := {}   # Feld von 30 m -> Stellen am Wasser
var _birds := 3.0
var _flock: Pigeons
var _aflutter := 0
var _flutter := 0.0
# Warnungen und Glocken
var _bell: AudioStreamPlayer3D
var _ringing := 0.0
var _hoots: AudioStreamPlayer3D
var _hooting := 0.0
var _calm := 0.0
var _held := {}    # Auto im Verkehr -> [so lange steht man ihm schon im Weg, so lange wartet es an seiner Kreuzung]
var _strokes: Array[AudioStreamPlayer3D] = []
var _bells := {}
var _due := []     # [Sekunden, Ton], in der Reihenfolge der Schläge
var _quarter := -1

@onready var main := get_parent()

func _ready() -> void:
	for id: String in VOLUME:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, id)
		AudioServer.set_bus_volume_db(AudioServer.bus_count - 1, VOLUME[id])
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, limiter)
	for file in ResourceLoader.list_directory("res://assets/ton"):
		var id := file.get_basename()
		sounds[id] = load("res://assets/ton/" + file)
		if id in ENDLESS:
			sounds[id].loop = true
		_kinds.get_or_add(id.rstrip("0123456789").trim_suffix("_"), []).append(id)
	for i in 3:
		_shots.append(_inside("Spieler"))
		_strokes.append(_outside("perlach_stunde"))
	for i in 4:
		_motor.append(_inside("Spieler"))
		_cars.append(_pair("verkehr_stand", "verkehr_fahrt"))
	for i in 2:
		_trams.append(_pair("bahn_motor", "bahn_rollen"))
	for i in 3:
		_trains.append(_pair("zug_lok", "zug_rollen"))
	for i in 5:
		_station.append(_outside("zug_pfiff"))
	main.railway.whistled.connect(func(t: Train): _once_at("zug_pfiff", t.route.at(t.front) + Vector3.UP * 2.0, 0.0, "", _station))
	main.railway.doors_moved.connect(_on_doors)
	for i in 5:
		_around.append(_outside("schritt"))
	_tyres = _inside("Spieler", "reifen")
	_skid = _inside("Spieler", "quietschen")
	_horn = _inside("Spieler", "hupe")
	_bell = _outside("bahn_glocke")
	_hoots = _outside("hupe")
	for id in ["dom", "st_ulrich"]:
		_bells[id] = _outside(id)
	for id: String in ENDLESS:
		_beds[id] = [_outside(id) if id in PLACED else _inside("Umgebung", id), 0.0, 0.0]
	for tree: Array in main.city.data.baeume:
		_note_place(_trees, Terrain.on(tree[0], -tree[1], 5.0 * tree[2]))
	var last := Vector3.INF
	for p: Vector3 in Quays.surface.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if p.distance_squared_to(last) > 9.0:  # das Netz ist viel feiner
			_note_place(_water, p)
			last = p
	for n in main.get_children():
		if n is Pigeons:
			_flock = n

func _inside(bus: String, id := "") -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.stream = sounds.get(id)
	add_child(p)
	_all.append(p)
	return p

func _outside(kind: String, parent: Node = self) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.area_mask = 0  # sonst sucht jeder in jedem Takt nach Räumen mit Hall
	p.stream = sounds.get(kind)
	_tune(p, kind)
	parent.add_child(p)
	_all.append(p)
	return p

func _tune(p: AudioStreamPlayer3D, kind: String) -> void:
	p.bus = PLACED[kind][0]
	p.volume_db = PLACED[kind][1]
	p.max_db = PLACED[kind][1] if kind in TOWERS else 0.0  # Glocken tragen weit, am Fuß des Turms sind sie aber nicht lauter
	p.unit_size = PLACED[kind][2]
	p.max_distance = PLACED[kind][3]
	p.attenuation_filter_db = PLACED[kind][4]
	p.attenuation_filter_cutoff_hz = 1500.0 if kind in TOWERS else 4000.0

func _pair(first: String, second: String) -> Pair:
	var pair := Pair.new()
	add_child(pair)
	pair.loops = [_outside(first, pair), _outside(second, pair)]
	return pair

func _note_place(cells: Dictionary, at: Vector3) -> void:
	cells.get_or_add(Vector2i((Crowd.flat(at) / 30.0).floor()), []).append(at)

func _places_near(cells: Dictionary, room: float) -> Array:
	var found := []
	var cell := Vector2i((_ear / 30.0).floor())
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			found.append_array(cells.get(Vector2i(x, y), []))
	return found.filter(func(p: Vector3): return Crowd.flat(p).distance_squared_to(_ear) < room * room)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ton"):
		toggle_mute()

## Ton aus oder wieder an, für die Taste M und das Pausenmenü
func toggle_mute() -> void:
	AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
	main.hud.note(mute_text())

## Der jetzige Stand in Worten, im HUD und auf der Schaltfläche derselbe
func mute_text() -> String:
	return "Ton aus" if AudioServer.is_bus_mute(0) else "Ton an"

func _physics_process(delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return
	_ear = Crowd.flat(eye.global_position)
	_beat += 1
	match _beat % 16:  # wer und was zu hören ist, reicht viermal in der Sekunde
		0: _share(_cars, Traffic.near(_ear, 60.0))
		3: _share(_trams, main.trams.filter(func(t: Tram): return t.is_near(_ear, 85.0)))
		5: _share(_trains, Railway.trains.filter(func(t: Train): return _way_to(t) < 250.0))
		6: _choose_people()
		9: _choose_places()
		11: _tell_time()
		2, 10: _warn(delta * 8.0)
	_own_strokes(delta)
	_own_steps(delta)
	_own_car(delta)
	_steps_around(delta)
	_traffic(delta)
	_rails(delta)
	_railway(delta)
	_ambience(delta)
	_ring(delta)

# ---------------------------------------------------------------- Abspieler

func voices() -> int:
	return _all.reduce(func(sum: int, p: Node): return sum + int(p.playing), 0)

## Schleife auf eine Lautstärke stellen, gain ab 0. Unhörbares hält an und zählt nicht mehr mit.
func _loop(p: Node, gain: float, pitch := 1.0) -> void:
	if gain < 0.003:
		if p.playing:
			p.stop()
		return
	p.volume_linear = gain
	p.pitch_scale = pitch
	if not p.playing and voices() < MOST:
		p.play(randf() * 0.9 * p.stream.get_length())

## Einzelner eigener Ton. Sind alle Abspieler belegt, weicht der älteste.
func _once(kind: String, db: float, pitch := 1.0) -> void:
	var free := _shots.filter(func(p: AudioStreamPlayer): return not p.playing)
	var p: AudioStreamPlayer = free[0] if free else _shots[0]
	_shots.erase(p)
	_shots.append(p)
	p.stream = sounds[_kinds[kind].pick_random()]
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()
	sounded.emit(kind, Vector3.INF)

## Einzelner Ton an einer Stelle der Stadt. Ist kein Abspieler frei, fällt er aus.
func _once_at(kind: String, at: Vector3, db := 0.0, tuning := "", players := _around) -> void:
	for p in players:
		if not p.playing and (voices() < MOST or players == _station):
			_tune(p, tuning if tuning else kind)
			p.stream = sounds[_kinds[kind].pick_random()]
			p.volume_db += db
			p.pitch_scale = randf_range(0.94, 1.06)
			p.position = at
			p.play()
			sounded.emit(kind, at)
			return

# ---------------------------------------------------------------- Schritte

## Untergrund für die Schritte: Stege aus Holz, sonst nach den Bodenkarten
func surface(at: Vector3) -> String:
	var p := Crowd.flat(at)
	if absf(at.y - Terrain.walk(p.x, p.y).y) < 0.3:
		for s: Array in main.city.data.stege:
			if s[5] == "holz" and absf(s[0] - p.x) + absf(s[1] + p.y) < 40.0:
				var on := Geometry2D.get_closest_point_to_segment(p, Vector2(s[0], -s[1]), Vector2(s[2], -s[3]))
				if on.distance_to(p) < s[4] + 0.1:
					return "holz"
	if at.y > Terrain.height(p.x, p.y) + 0.2:
		return "stein"
	if Crowd._pixel(Crowd._map, p, 4, 2) > 127:
		return "wiese"
	return "kies" if Crowd._pixel(Crowd._wet, p, 2, 0) > 127 else "stein"

## Eintauchen, Schwimmzüge und das Wasser, das beim Hochziehen von der Kleidung läuft
func _own_strokes(delta: float) -> void:
	var who: Player = main.player
	var wet := who.active and (who.swimming or who.climbing)
	if wet and not _wet:
		_once("platsch", lerpf(-16.0, -4.0, clampf(who.plunge / 9.0, 0.0, 1.0)), randf_range(0.92, 1.06))
		_stroke = 0.0
	elif who.climbing and not _climbs:
		_once("schwimmen", -8.0, randf_range(0.85, 0.95))
	_wet = wet
	_climbs = who.climbing
	if not who.swimming:
		return
	var here := Water.flow(Crowd.flat(who.global_position))
	var pace := (Crowd.flat(who.velocity) - here).length()
	_stroke += delta * (0.35 + 0.45 * pace)
	if _stroke >= 1.0:
		_stroke -= 1.0
		_once("schwimmen", -20.0 + minf(pace * 5.0, 9.0), randf_range(0.92, 1.1))

func _own_steps(delta: float) -> void:
	var who: Player = main.player
	if who.swimming or who.climbing:
		_aloft = 0.0
		return
	var fast := Crowd.flat(who.velocity).length()
	var gait := -1
	if who.active and fast >= 0.3:
		gait = 0 if fast < GAITS[0][0] else (1 if fast < GAITS[1][0] else 2)
	if who.active and not who.is_on_floor():
		_aloft += delta
		return
	if _aloft > 0.2:  # beide Füße landen
		_tread(-13.0 + minf(_aloft * 4.0, 5.0))
		_gait = gait
		_phase = 0.4
	_aloft = 0.0
	if gait != _gait:
		_gait = gait
		_phase = 1.0 - TOUCH
	if gait < 0:
		return
	_phase += fast * delta / who.figure.step(GAITS[gait][1])
	if _phase >= 1.0:
		_phase -= 1.0
		_tread([-17.0, -13.0, -10.0][gait])

func _tread(db: float) -> void:
	_once("schritt_" + surface(main.player.global_position), db + randf_range(-1.5, 0.0), randf_range(0.94, 1.06))

func _choose_people() -> void:
	var near := Crowd.near(_ear, 9.0).filter(func(p: Passerby): return p.pace.length_squared() > 0.05)
	near.sort_custom(func(a: Passerby, b: Passerby): return a.here.distance_squared_to(_ear) < b.here.distance_squared_to(_ear))
	near = near.slice(0, 4)
	for p: Variant in _treads.keys():
		if not is_instance_valid(p) or p not in near:  # wer weg ist, kann schon freigegeben sein
			_treads.erase(p)
	for p: Passerby in near:
		_treads.get_or_add(p, randf())

func _steps_around(delta: float) -> void:
	for key: Variant in _treads.keys():
		if not is_instance_valid(key):
			_treads.erase(key)
			continue
		var p: Passerby = key
		var fast := p.pace.length()
		_treads[p] += fast * delta / p.figure.step("Jog_Fwd" if fast > 2.6 else "Walk")
		if _treads[p] >= 1.0:
			_treads[p] -= 1.0
			_once_at("schritt_" + surface(p.position), p.position, 4.0 if fast > 2.6 else 0.0, "schritt")

# ---------------------------------------------------------------- Das eigene Auto

func _own_car(delta: float) -> void:
	var car: Car = main.car
	if car != _car:
		_once("tuer", -5.0)
		_car = car
		_wheels.assign(car.find_children("*", "VehicleWheel3D", false, false) if car else [])
		_velocity = car.linear_velocity if car else Vector3.ZERO
		gear = 0
	_running = move_toward(_running, float(car != null), delta / 0.4)
	if car == null and _running == 0.0 and not _tyres.playing and not _motor[0].playing:
		return
	var gas := 0.0
	var want := 0.0
	var fast := 0.0
	var slide := 0.0
	var down := 0  # Räder am Boden
	var tone := 1.0
	if car:
		var v := car.forward_speed()
		var pedal := Input.get_axis("zurueck", "vor")
		if pedal > 0.0 and v > -0.8:
			gas = pedal
		elif pedal < 0.0 and v < 0.8:
			gas = -0.7 * pedal
		fast = absf(v)
		tone = pow(1250.0 / car.spec.mass, 0.2)  # schwere Autos brummen tiefer
		want = _change_gear(v / car.spec.top * 3.6, gas, delta)
		for w in _wheels:
			if w.is_in_contact():
				down += 1
				slide = maxf(slide, _squeal(car, w))
		if slide > 0.0 and surface(car.global_position) != "stein":
			slide = 0.0  # auf Gras und Schotter quietscht nichts
		_feel_impact(car)
	rpm = lerpf(rpm, want, 1.0 - exp(-10.0 * delta))
	_load = move_toward(_load, gas if _shift < 0.35 else 0.0, 7.0 * delta)
	_slide = lerpf(_slide, slide, 1.0 - exp((-4.0 if slide > _slide else -9.0) * delta))
	_rolling = move_toward(_rolling, minf(down / 2.0, 1.0), 6.0 * delta)  # in schnellen Kurven hebt oft ein Rad ab
	_hoot = move_toward(_hoot, float(car != null and Input.is_action_pressed("hupe")), 20.0 * delta)
	_play_motor(tone)
	_loop(_tyres, 0.35 * pow(minf(fast, 40.0) / 20.0, 1.5) * _rolling, lerpf(0.8, 1.25, fast / 40.0))
	_loop(_skid, 0.5 * _slide, lerpf(0.92, 1.08, _slide))
	_loop(_horn, 0.6 * _hoot * _hoot)

## Wie stark ein Rad quietscht, von 0 bis 1
func _squeal(car: Car, wheel: VehicleWheel3D) -> float:
	var arm := wheel.get_contact_point() - car.to_global(car.center_of_mass)
	var slip := absf((car.linear_velocity + car.angular_velocity.cross(arm)).dot(wheel.global_basis.x))
	var limits: Vector2 = SQUEAL.vorn if wheel.use_as_steering else SQUEAL.hinten
	return smoothstep(limits.x, limits.y, slip)

## Schaltet hoch und runter und gibt die Drehzahl zurück, die zum Tempo passt. share ist das Tempo als Teil des Höchsttempos,
## rückwärts geht es im ersten Gang. Wer nur kurz vom Gas geht, etwa vor einer Kurve, behält seinen Gang.
func _change_gear(share: float, gas: float, delta: float) -> float:
	_shift -= delta
	_haste = lerpf(_haste, gas, 1.0 - exp(-delta / (0.4 if gas > _haste else 2.5)))
	if share < 0.0:
		gear = 0
		share *= -0.6
	if _shift < 0.0:
		if gear < GEARS.size() - 1 and share / GEARS[gear] > lerpf(0.55, 0.94, _haste):
			gear += 1
			_shift = 0.5
		elif gear > 0 and share / GEARS[gear - 1] < lerpf(0.4, 0.66, _haste):
			gear -= 1
			_shift = 0.3
	return maxf(share / GEARS[gear] * 5200.0, 850.0 + (1200.0 * gas if gear == 0 else 0.0))  # beim Anfahren schleift die Kupplung

## Überblendet zwischen den beiden Aufnahmen, deren Drehzahlen die jetzige einschließen, und zwischen Leerlauf und Last.
## Jeder Abspieler wechselt seine Aufnahme erst, wenn er gerade stumm ist.
func _play_motor(tone: float) -> void:
	var low := 0
	while low < REVS.size() - 2 and rpm > REVS[low + 1]:
		low += 1
	var blend := clampf((rpm - REVS[low]) / (REVS[low + 1] - REVS[low]), 0.0, 1.0) * PI / 2.0
	var high := clampf((rpm - 850.0) / 4150.0, 0.0, 1.0)
	for i in 4:
		var take := low + int(low % 2 != i % 2)
		var gain := cos(blend) if take == low else sin(blend)
		gain *= sin(_load * PI / 2.0) * lerpf(0.4, 0.9, sqrt(high)) if i > 1 else cos(_load * PI / 2.0) * lerpf(0.18, 0.4, high)
		var recording: AudioStream = sounds["motor_%s_%d" % ["last" if i > 1 else "leer", REVS[take]]]
		if _motor[i].stream != recording:
			_motor[i].stream = recording
		_loop(_motor[i], gain * _running, maxf(rpm / REVS[take] * tone, 0.2))

## Ein Aufprall ist, wenn sich das Tempo schneller ändert, als Motor und Bremse es können. Er verteilt sich auf mehrere Takte.
func _feel_impact(car: Car) -> void:
	var change := (car.linear_velocity - _velocity) * Vector3(1.0, 0.5, 1.0)
	_velocity = car.linear_velocity
	_jolt = _jolt * 0.6 + change.length()
	if _jolt > HARD and _dented < 2:
		_dented = 2
		_once("aufprall_gross", minf((_jolt - HARD) * 0.5, 3.0) - 3.0)
	elif _jolt > SOFT and _dented < 1:
		_dented = 1
		_once("aufprall_klein", linear_to_db(clampf(_jolt / HARD, 0.3, 1.0)), randf_range(0.92, 1.08))
	elif _jolt < 0.8:
		_dented = 0

# ---------------------------------------------------------------- Verkehr und Straßenbahn

## Die Nächsten bekommen ein Paar. Wer schon eines hat, behält es eher, und ein frei gewordenes blendet erst aus.
func _share(pairs: Array[Pair], near: Array) -> void:
	for pair in pairs:
		if not is_instance_valid(pair.who):  # ein Zug, der die Strecke verlassen hat
			pair.who = null
			pair.wanted = false
	var having := pairs.map(func(pair: Pair): return pair.who if pair.wanted else null)
	var far := {}
	for n: Node3D in near:
		far[n] = _way_to(n) * (0.8 if n in having else 1.0)
	near.sort_custom(func(a: Node3D, b: Node3D): return far[a] < far[b])
	near = near.slice(0, pairs.size())
	for pair in pairs:
		pair.wanted = pair.who in near
		near.erase(pair.who)
	for pair in pairs:
		if near and not pair.wanted and pair.gain == 0.0:
			pair.who = near.pop_front()
			pair.pace = pair.who.motion().length()
			pair.wanted = true

func _way_to(n: Node3D) -> float:
	if n is Train:
		return Crowd.flat(n.nearest(Vector3(_ear.x, 3.0, _ear.y))).distance_to(_ear)
	return Crowd.flat(n.position_of_head() if n is Tram else n.global_position).distance_to(_ear)

func _traffic(delta: float) -> void:
	for pair in _cars:
		pair.gain = move_toward(pair.gain, float(pair.wanted), delta / 0.4)
		if pair.gain == 0.0 and not pair.loops[0].playing and not pair.loops[1].playing:
			continue
		pair.pace = lerpf(pair.pace, pair.who.motion().length(), 1.0 - exp(-8.0 * delta))
		pair.position = pair.who.global_position + Vector3.UP * 0.6
		var rolls := smoothstep(0.4, 3.0, pair.pace)
		_loop(pair.loops[0], pair.gain * (1.0 - rolls) * db_to_linear(PLACED.verkehr_stand[1]), 1.0 + 0.15 * pair.pace)
		_loop(pair.loops[1], pair.gain * rolls * lerpf(0.35, 1.0, minf(pair.pace / 14.0, 1.0)) * db_to_linear(PLACED.verkehr_fahrt[1]), clampf(0.72 + pair.pace / 30.0, 0.7, 1.3))

func _rails(delta: float) -> void:
	for pair in _trams:
		pair.gain = move_toward(pair.gain, float(pair.wanted), delta / 0.6)
		if pair.gain == 0.0 and not pair.loops[0].playing and not pair.loops[1].playing:
			continue
		var pace: float = pair.who.motion().length()
		pair.strain = lerpf(pair.strain, clampf(absf(pace - pair.pace) / delta, 0.0, 1.0), 1.0 - exp(-3.0 * delta))
		pair.pace = pace
		if _beat % 4 == 0:  # die Bahn ist lang, zu hören ist das nächste Stück
			var best := Vector2.INF
			for p: Vector2 in pair.who.circles():
				if p.distance_squared_to(_ear) < best.distance_squared_to(_ear):
					best = p
			if best != Vector2.INF:
				pair.position = Terrain.on(best.x, best.y, 0.8)
		_loop(pair.loops[0], pair.gain * smoothstep(0.2, 2.0, pace) * lerpf(0.4, 1.0, pair.strain) * db_to_linear(PLACED.bahn_motor[1]), maxf(pace / 8.33, 0.08))
		_loop(pair.loops[1], pair.gain * pow(pace / 8.5, 1.5) * db_to_linear(PLACED.bahn_rollen[1]), lerpf(0.9, 1.02, pace / 8.5))

## Züge am Hauptbahnhof: Die Lok summt auch im Stand, das Rollen wächst mit dem Tempo. Zu hören ist das nächste Stück des Zugs.
func _railway(delta: float) -> void:
	for pair in _trains:
		pair.gain = move_toward(pair.gain, float(pair.wanted), delta / 0.8)
		if pair.gain == 0.0 and not pair.loops[0].playing and not pair.loops[1].playing:
			continue
		if not is_instance_valid(pair.who):  # der Zug hat die Strecke verlassen
			pair.gain = 0.0
			for p in pair.loops:
				p.stop()
			continue
		var t: Train = pair.who
		var freight: bool = Train.KINDS[t.kind].dwell == 0.0
		var diesel := t.kind == "diesel"
		for i in 2:
			var recording: AudioStream = sounds[["zug_diesel" if diesel else "zug_lok", "zug_gueter" if freight else "zug_rollen"][i]]
			if pair.loops[i].stream != recording:
				pair.loops[i].stop()
				pair.loops[i].stream = recording
		if _beat % 3 == 0:
			pair.position = t.nearest(Vector3(_ear.x, 3.0, _ear.y)) + Vector3.UP * 0.8
		pair.strain = lerpf(pair.strain, t.strain, 1.0 - exp(-2.0 * delta))
		_loop(pair.loops[0], pair.gain * lerpf(0.45, 1.0, pair.strain) * db_to_linear(PLACED.zug_lok[1] + (3.0 if diesel else 0.0)), lerpf(0.72, 1.12, pair.strain) if diesel else 1.0 + 0.004 * t.speed)
		_loop(pair.loops[1], pair.gain * minf(pow(t.speed / 14.0, 1.3), 1.5) * db_to_linear(PLACED.zug_rollen[1]), lerpf(0.72, 1.14, minf(t.speed / 25.0, 1.0)))

## Türen eines Zugs: Man hört die nächste. Vor dem Schließen piepen sie.
func _on_doors(t: Train, sound: String) -> void:
	var doors := t.exits()
	var best := Vector3.INF
	for door: Array in doors:
		if Crowd.flat(door[0]).distance_squared_to(_ear) < Crowd.flat(best).distance_squared_to(_ear):
			best = door[0]
	if Crowd.flat(best).distance_to(_ear) < 55.0:
		_once_at(sound, best + Vector3.UP, 0.0, "", _station)

## Bahnen klingeln, wenn die Spielfigur oder ihr Auto vor ihnen auf dem Gleis steht. Autos hupen erst nach fünf Sekunden, und
## nicht, wenn der Spieler nichts dafür kann: weil vor ihm selbst jemand steht oder sie ohnehin an der Kreuzung warten müssen.
func _warn(delta: float) -> void:
	var car: Car = main.car
	var who: Node3D = car if car else main.player
	var at := Crowd.flat(who.global_position)
	_ringing -= delta
	if _ringing <= 0.0 and Crowd.flat(car.linear_velocity if car else main.player.velocity).length() < 1.5:
		for t: Tram in main.trams:
			if not t.lane.is_empty() and (_covers(t.lane, car, 1.2) if car else t.way_out(at) != Vector2.ZERO):
				_bell.position = t.position_of_head() + Vector3.UP
				_bell.play()
				sounded.emit("bahn_glocke", _bell.position)
				_ringing = 4.0
				break
	_calm -= delta
	var held := {}
	for d in Traffic.near(at, 14.0):
		if d.speed < 0.3 and not d.crashed and d != car:
			var way := PackedVector2Array()
			for k in 6:
				way.append(d.path(d.size.z / 2.0 + 0.5 + k * 0.8))
			if _covers(way, car, d.size.x / 2.0 + 0.2):
				var before: Array = _held.get(d, [0.0, d.waited])
				var stuck := car != null and Traffic.near(Crowd.flat(car.to_global(Vector3.FORWARD * (car.size.z / 2.0 + 4.5))), 4.5).any(func(o: Driver): return o != d and o.speed < 1.0)
				held[d] = [0.0 if stuck or d.at_red or Signals.hero_waits or d.waited > before[1] else before[0] + delta, d.waited]
				if held[d][0] > 5.0 and _calm <= 0.0:
					_hoots.position = d.global_position + Vector3.UP * 0.6
					_hooting = randf_range(0.35, 0.7)
					_calm = 6.0
					sounded.emit("hupe", _hoots.position)
	_held = held

## Führt dieser Weg über die Spielfigur oder ihr Auto?
func _covers(way: PackedVector2Array, car: Car, room: float) -> bool:
	for p in way:
		if car and car.distance_to(Vector3(p.x, car.global_position.y, p.y)) < room:
			return true
		if car == null and Crowd.flat(main.player.global_position).distance_to(p) < room + 0.4:
			return true
	return false

# ---------------------------------------------------------------- Plätze, Wasser, Vögel

func _choose_places() -> void:
	_beds.stadt[2] = 0.11
	_beds.menge[2] = 0.32 * pow(minf(Crowd.near(_ear, 22.0).size() / 30.0, 1.0), 0.7)
	var basin := Crowd.fountain(_ear, 45.0)
	if basin:
		_beds.brunnen[0].position = Terrain.on(basin[0].x, basin[0].y, 1.5)
	_beds.brunnen[2] = db_to_linear(PLACED.brunnen[1]) if basin else 0.0
	var brook := Vector3.INF
	for p: Vector3 in _places_near(_water, 30.0):
		if Crowd.flat(p).distance_squared_to(_ear) < Crowd.flat(brook).distance_squared_to(_ear):
			brook = p
	_beds.bach[2] = db_to_linear(PLACED.bach[1]) if brook != Vector3.INF else 0.0
	if brook != Vector3.INF:
		var source: Node3D = _beds.bach[0]
		source.position = brook if _beds.bach[1] == 0.0 else source.position.lerp(brook, 0.5)
	_birds -= 16.0 / 60.0
	if _birds < 0.0:
		var trees := _places_near(_trees, 30.0)
		_birds = lerpf(8.0, 1.6, minf(trees.size() / 20.0, 1.0)) * randf_range(0.4, 1.6)
		if trees:
			_once_at("buchfink" if trees.size() > 6 and randf() < 0.12 else "spatz", trees.pick_random())
	var up := 0
	if _flock and Crowd.flat(_flock.home).distance_to(_ear) < 40.0:
		var middle := Vector3.ZERO
		for bird: Node3D in _flock.get_children():
			if bird.position.y > _flock.home.y + 1.0:
				up += 1
				middle += bird.position
		if up > _aflutter and up > 1 and _flutter <= 0.0:
			_once_at("tauben", middle / up, minf(up - 6.0, 0.0))
			_flutter = 1.4
	_aflutter = up

func _ambience(delta: float) -> void:
	for id: String in _beds:
		var bed: Array = _beds[id]
		bed[1] = move_toward(bed[1], bed[2], 0.25 * delta)
		_loop(bed[0], bed[1])
	_flutter -= delta
	_hooting -= delta
	_loop(_hoots, db_to_linear(PLACED.hupe[1]) if _hooting > 0.0 else 0.0)

# ---------------------------------------------------------------- Glocken

func _tell_time() -> void:
	var now: Dictionary = clock.call()
	var quarter: int = now.hour * 4 + now.minute / 15
	if quarter != _quarter and _quarter >= 0 and now.minute % 15 == 0:
		strike(now.hour, now.minute)
	_quarter = quarter

## Was der Perlachturm um diese Zeit schlägt: ein bis vier Viertel, zur vollen Stunde danach die Stunde. Mittags und um sechs
## läuten anschließend der Dom und St. Ulrich.
func strike(hour: int, minute: int) -> void:
	var at := 0.0
	for i in (minute / 15 if minute >= 15 else 4):
		_due.append([at, "perlach_viertel"])
		at += QUARTER
	if minute < 15:
		at += PAUSE - QUARTER
		for i in (hour + 11) % 12 + 1:
			_due.append([at, "perlach_stunde"])
			at += HOUR
		if hour in [12, 18]:
			_due.append([at + 3.0, "dom"])
			_due.append([at + 14.0, "st_ulrich"])

func _ring(delta: float) -> void:
	for entry: Array in _due:
		entry[0] -= delta
	while _due and _due[0][0] <= 0.0:
		var id: String = _due.pop_front()[1]
		var p: AudioStreamPlayer3D = _bells.get(id)
		if p == null:  # Der Hammer trifft eine Glocke, die noch klingt. Der vorletzte Schlag geht darin unter.
			p = _strokes.pop_front()
			_strokes.append(p)
			create_tween().tween_property(_strokes[0], "volume_db", -60.0, 1.5)
			p.stream = sounds[id]
			_tune(p, id)
		p.position = TOWERS[id]
		p.play()
		sounded.emit(id, p.position)
