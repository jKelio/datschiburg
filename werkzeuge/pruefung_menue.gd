extends RefCounted
## Prüfungen des Pausenmenüs: godot --path . -- --test --nur-menue
## Bedient wird es nur mit echten Eingaben: Tasten, Gamepad und Maus. Bei offenem Menü steht der Baum still, die Prüfung läuft
## trotzdem weiter, denn sie wartet nur auf Signale des SceneTree, und die kommen auch dann.

const BUSES := ["Master", "Spieler", "Verkehr", "Umgebung", "Glocken"]
const QUIET := -60.0  # darunter ist auf einem Bus nichts zu hören (dBFS)

var test: Node
var main: Node
var tree: SceneTree
var menu: PauseMenu

func run(node: Node) -> void:
	test = node
	main = test.main
	tree = test.get_tree()
	menu = main.pause_menu
	var muted := AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, false)
	main.sound.clock = func(): return {hour = 10, minute = 7}  # sonst schlüge womöglich mitten in einer Prüfung die Uhr
	await _check_standstill()
	await _check_silence()
	await _check_operation()
	await _check_resume()
	await _check_mute()
	await _check_click_beside()
	await _check_credits()
	main.sound.clock = Time.get_time_dict_from_system
	AudioServer.set_bus_mute(0, muted)
	menu.hide()  # scheiterte oben etwas, stünde sonst alles Folgende still
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func check(label: String, ok: bool, info := "") -> void:
	test.check(label, ok, info)

# ---------------------------------------------------------------- Anhalten

## Von allem, was sich bewegen kann, ein Abbild
func _world() -> Dictionary:
	var moves: AnimationPlayer = main.player.figure.find_children("*", "AnimationPlayer", true, false)[0]
	var flock: Node = main.get_children().filter(func(n: Node): return n is Pigeons)[0]
	return {
		"Figur": [main.player.figure.global_transform, moves.current_animation_position],
		"Autos": main.cars.map(func(c: Car): return c.global_transform),
		"Verkehr": Traffic.cars.map(func(d: Driver): return d.global_transform),
		"Bahnen": main.trams.map(func(t: Tram): return t.offset),
		"Züge": Railway.trains.map(func(t: Train): return t.front),
		"Passanten": Crowd.people.map(func(p: Passerby): return p.global_transform),
		"Ampeln": Signals.plants.map(func(s): return s.groups.map(func(g): return [g.state, g.since])),
		"Tauben": flock.get_children().map(func(bird: Node3D): return [bird.transform, bird.get_child(2).rotation]),
	}

## Esc zu Fuß und Start im Auto halten an, nichts rührt sich, und danach geht alles weiter
func _check_standstill() -> void:
	_home()
	await test.ticks(120)  # bis ringsum Verkehr und Leute unterwegs sind
	for driving: bool in [false, true]:
		if driving:
			await _enter()
		for i in 4000:  # am Bahnhof soll ein Zug rollen
			if Railway.trains.any(func(t: Train): return t.speed > 2.0):
				break
			main.railway._run(0.25)
		var press: Callable = _pad.bind(JOY_BUTTON_START) if driving else _key.bind(KEY_ESCAPE)
		var how := "Start im Auto" if driving else "Esc zu Fuß"
		Input.action_press("vor")
		await test.ticks(60)
		await press.call()
		var opened := menu.visible and tree.paused
		var before := _world()
		await test.ticks(120)
		var after := _world()
		var moved := before.keys().filter(func(id: String): return after[id] != before[id])
		await press.call()
		await test.ticks(30)
		var later := _world()
		var still := after.keys().filter(func(id: String): return later[id] == after[id])
		if not driving:
			still.erase("Autos")  # solange niemand am Steuer sitzt, stehen sie ohnehin
		Input.action_release("vor")
		check("%s öffnet das Menü und hält an" % how, opened)
		check("%s: zwei Sekunden lang steht alles still" % how, opened and moved.is_empty(), "bewegt: " + ", ".join(moved) if moved else ", ".join(before.keys()))
		check("%s: nochmals gedrückt geht alles weiter" % how, not tree.paused and still.is_empty(), "steht noch: " + ", ".join(still) if still else "")
	await _leave()

# ---------------------------------------------------------------- Ton

## Höchster Pegel je Bus in so vielen Takten
func _loudest(count: int) -> Dictionary:
	var peaks := {}
	for i in count:
		await test.ticks(1)
		for id: String in BUSES:
			var bus := AudioServer.get_bus_index(id)
			peaks[id] = maxf(peaks.get(id, -200.0), maxf(AudioServer.get_bus_peak_volume_left_db(bus, 0), AudioServer.get_bus_peak_volume_right_db(bus, 0)))
	return peaks

## Motor und Glocken sind eben noch zu hören, bei offenem Menü kommt aus keinem Bus etwas, und die Töne laufen auch nicht stumm weiter
func _check_silence() -> void:
	_home()
	await _enter()
	await test.ticks(30)
	main.sound.strike(12, 0)  # vier Viertel, zwölf Stunden, dann Dom und St. Ulrich
	var before := await _loudest(60)
	var own: Array = main.sound._all.filter(func(p: Node): return p is AudioStreamPlayer and p.playing)  # Motor und Rollen
	await _key(KEY_ESCAPE)
	await test.ticks(15)  # was schon gemischt ist, klingt aus
	var places := own.map(func(p: AudioStreamPlayer): return p.get_playback_position())
	var held := await _loudest(180)  # in dieser Zeit schlüge die Uhr weiter
	var halted := not own.is_empty() and own.map(func(p: AudioStreamPlayer): return p.get_playback_position()) == places
	await _key(KEY_ESCAPE)
	var after := await _loudest(150)
	check("Bei offenem Menü ist es still, auch Motor und Glocken", before.Spieler > QUIET and before.Glocken > QUIET and held.values().max() < QUIET,
		"vorher Motor %.0f und Glocken %.0f dBFS, im Menü höchstens %.0f dBFS" % [before.Spieler, before.Glocken, held.values().max()])
	check("Laufende Töne halten an", halted, "%d eigene Schleifen" % own.size())
	check("Danach klingen Motor und Glocken weiter", after.Spieler > QUIET and after.Glocken > QUIET, "Motor %.0f, Glocken %.0f dBFS" % [after.Spieler, after.Glocken])
	main.sound._due.clear()  # sonst läutet es noch eine halbe Minute
	await _leave()

# ---------------------------------------------------------------- Bedienen

## Jede Schaltfläche mit Tasten, Gamepad und Maus. „Beenden“ zählt dabei nur mit, statt zu beenden
func _check_operation() -> void:
	_home()
	await test.ticks(10)
	await _key(KEY_ESCAPE)
	var buttons := [menu._resume, menu._mute, menu._new, menu._quit]
	var texts := buttons.map(func(b: Button): return b.text)
	check("Das Menü hat Fortsetzen, Ton, Neues Spiel und Beenden", texts == ["Fortsetzen", "Ton an", "Neues Spiel", "Beenden"] and buttons.all(func(b: Button): return b.is_visible_in_tree()), ", ".join(texts))
	await _key(KEY_ESCAPE)
	check("„Beenden“ ist mit dem Beenden des Spiels verbunden", menu._quit.pressed.is_connected(tree.quit))
	var asked := [0]
	var count := func(): asked[0] += 1
	menu._quit.pressed.disconnect(tree.quit)  # sonst wäre die Prüfung hier zu Ende
	menu._quit.pressed.connect(count)
	for way: Array in [["Tasten", _key, KEY_ESCAPE, KEY_DOWN, KEY_UP, KEY_ENTER], ["dem Gamepad", _pad, JOY_BUTTON_START, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP, JOY_BUTTON_A]]:
		var press: Callable = way[1]
		var quits: int = asked[0]
		await press.call(way[2])
		var seen := [_focus() == menu._resume]
		await press.call(way[3])
		seen.append(_focus() == menu._mute)
		await press.call(way[5])
		seen.append(AudioServer.is_bus_mute(0) and menu._mute.text == "Ton aus")
		await press.call(way[5])
		seen.append(not AudioServer.is_bus_mute(0) and menu._mute.text == "Ton an")
		await press.call(way[3])
		await press.call(way[3])
		await press.call(way[5])
		seen.append(_focus() == menu._quit and asked[0] == quits + 1)
		await press.call(way[4])
		await press.call(way[4])
		await press.call(way[4])
		await press.call(way[5])
		seen.append(not menu.visible and not tree.paused)
		check("Mit %s bedienbar" % way[0], seen.all(func(ok: bool): return ok), str(seen))
	await _pad(JOY_BUTTON_START)
	await _stick(1.0)
	var down := _focus() == menu._mute
	await _stick(-1.0)
	var up := _focus() == menu._resume
	await _pad(JOY_BUTTON_START)
	check("Auch der linke Stick wählt aus", down and up and not tree.paused, "nach unten %s, wieder hinauf %s" % [down, up])
	var clicks: int = asked[0]
	await _key(KEY_ESCAPE)
	await _click(_middle(menu._mute))
	var clicked := [AudioServer.is_bus_mute(0)]
	await _click(_middle(menu._mute))
	clicked.append(not AudioServer.is_bus_mute(0))
	await _click(_middle(menu._quit))
	clicked.append(asked[0] == clicks + 1)
	await _click(_middle(menu._resume))
	clicked.append(not menu.visible and not tree.paused)
	check("Mit der Maus bedienbar", clicked.all(func(ok: bool): return ok), str(clicked))
	menu._quit.pressed.disconnect(count)
	menu._quit.pressed.connect(tree.quit)
	# Leertaste und A springen im Spiel: Sie dürfen die zuletzt gewählte Schaltfläche nicht mehr drücken
	await _key(KEY_ESCAPE)
	await _key(KEY_DOWN)
	await _key(KEY_ESCAPE)
	await _key(KEY_SPACE)
	await _pad(JOY_BUTTON_A)
	check("Geschlossen hört das Menü auf keine Taste", not AudioServer.is_bus_mute(0) and not menu.visible and _focus() == null)
	# und wer damit „Fortsetzen“ drückt, soll nicht losspringen
	var grounded := []
	for press: Callable in [_key.bind(KEY_SPACE), _pad.bind(JOY_BUTTON_A)]:
		await test.ticks(60)
		await _key(KEY_ESCAPE)
		await press.call()
		await test.ticks(10)
		grounded.append(not tree.paused and main.player.is_on_floor())
	check("„Fortsetzen“ mit Leertaste oder A, ohne dass die Figur springt", grounded == [true, true], str(grounded))

## Im Auto in Fahrt anhalten, einmal mit Esc zurück und einmal mit „Fortsetzen“
func _check_resume() -> void:
	_home()
	await _enter()
	var car: Car = main.car
	for by_key: bool in [true, false]:
		Input.action_press("vor")
		await test.ticks(45)
		Input.action_release("vor")
		await _key(KEY_ESCAPE)
		var loose := Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
		var at := car.global_position
		var speed := car.linear_velocity
		await test.ticks(60)
		if by_key:
			_key_event(KEY_ESCAPE, true)  # wirkt schon beim Drücken, nachgesehen wird vor dem nächsten Takt
		else:
			await _click(_middle(menu._resume))
		var same := not tree.paused and car.global_position.is_equal_approx(at) and car.linear_velocity.is_equal_approx(speed)
		var caught := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if by_key:
			_key_event(KEY_ESCAPE, false)
		await test.ticks(6)
		var pace := car.linear_velocity.length()
		var how := "Nochmals Esc" if by_key else "„Fortsetzen“"
		check("%s führt an dieselbe Stelle zurück, die Maus ist wieder gefangen" % how, loose and same and caught, "frei im Menü %s, gleiche Stelle %s, gefangen %s" % [loose, same, caught])
		check("%s: das Auto behält sein Tempo" % how, speed.length() > 3.0 and absf(pace - speed.length()) < 0.4 and car.global_position.distance_to(at) > 0.3,
			"%.1f km/h davor, %.1f km/h danach" % [speed.length() * 3.6, pace * 3.6])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _leave()

## Taste M und Schaltfläche schalten dasselbe, und was man liest, passt dazu: die Meldung im HUD und im Menü die Schaltfläche
func _check_mute() -> void:
	AudioServer.set_bus_mute(0, false)
	var seen := []
	var playing := func(): seen.append([AudioServer.is_bus_mute(0), main.hud._hint.text])
	var paused := func(): seen.append([AudioServer.is_bus_mute(0), main.hud._hint.text, menu._mute.text])
	await _key(KEY_M)  # im Spiel
	for i in 3:
		await test.get_tree().process_frame  # bis das HUD die Meldung zeigt
	playing.call()
	await _key(KEY_ESCAPE)  # die Meldung steht noch da
	paused.call()
	await _key(KEY_M)  # im Menü
	paused.call()
	await _click(_middle(menu._mute))
	paused.call()
	await _key(KEY_ESCAPE)
	await _key(KEY_M)
	for i in 3:
		await test.get_tree().process_frame
	playing.call()
	await _key(KEY_ESCAPE)
	paused.call()
	await _key(KEY_ESCAPE)
	var want := [[true, "Ton aus"], [true, "Ton aus", "Ton aus"], [false, "Ton an", "Ton an"], [true, "Ton aus", "Ton aus"], [false, "Ton an"], [false, "Ton an", "Ton an"]]
	check("Taste M und Schaltfläche schalten dasselbe und zeigen denselben Stand", seen == want, str(seen))

## Ein Klick daneben, auch auf Minikarte und Quellenangaben, setzt nicht fort und fängt die Maus nicht
func _check_click_beside() -> void:
	await _key(KEY_ESCAPE)
	var middle := menu._mute.get_global_rect()
	for at: Vector2 in [Vector2(40, 40), Vector2(middle.end.x + 30.0, middle.get_center().y), Vector2(middle.get_center().x, middle.position.y - PauseMenu.GAP / 2.0),
			_middle(main.hud._map), _middle(main.hud.get_node("Quellen"))]:
		await _click(at)
	await test.ticks(10)
	check("Ein Klick neben die Schaltflächen setzt nicht fort und fängt die Maus nicht",
		menu.visible and tree.paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not AudioServer.is_bus_mute(0) and _focus() == menu._resume)
	await _key(KEY_ESCAPE)

# ---------------------------------------------------------------- Quellen und Bild

## Der hellste Bildpunkt dort, wo die Quellenangaben stehen
func _brightest(credit: Label) -> float:
	await RenderingServer.frame_post_draw
	var picture := test.get_viewport().get_texture().get_image()
	var area := Rect2i(test.get_viewport().get_final_transform() * credit.get_global_rect()).intersection(Rect2i(Vector2i.ZERO, picture.get_size()))
	var most := 0.0
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			most = maxf(most, picture.get_pixel(x, y).get_luminance())
	return most

## Die Quellenangaben liegen über dem Schleier und sind so hell wie ohne Menü. Dazu das Bild zur Abnahme
func _check_credits() -> void:
	_home()
	await test.ticks(120)  # bis die Meldung vom Ton weg und der Ortsname da ist
	var credit: Label = main.hud.get_node("Quellen")
	var bare := await _brightest(credit)
	await _key(KEY_ESCAPE)
	await test.shot("pausenmenue")
	var veiled := await _brightest(credit)
	var covered := [menu._resume, menu._mute, menu._new, menu._quit].any(func(b: Button): return b.get_global_rect().intersects(credit.get_global_rect()))
	check("Die Quellenangaben bleiben im Menü sichtbar", credit.is_visible_in_tree() and "OpenStreetMap" in credit.text and "Vermessungsverwaltung" in credit.text
		and not covered and veiled > bare - 0.05, "hellster Bildpunkt ohne Menü %.2f, mit Menü %.2f" % [bare, veiled])
	await _key(KEY_ESCAPE)

# ---------------------------------------------------------------- Plätze und Eingaben

## Figur und erstes Auto dorthin, wo das Spiel beginnt
func _home() -> void:
	main.player.position = Terrain.on(-37, 13, 0.1)
	main.camera_rig.yaw = -PI / 2 + 0.14
	var car: Car = main.cars[0]
	car.wake()
	car.global_transform = main._parked(Vector2(-27, 21), -78.0, car.size.z)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO

func _enter() -> void:
	var car: Car = main.cars[0]
	var door := car.to_global(Vector3(-1.9, 0, 0))
	main.player.position = Terrain.on(door.x, door.z, 0.05)
	await test.ticks(10)
	main.toggle_car()

func _leave() -> void:
	main.car.linear_velocity = Vector3.ZERO
	await test.ticks(5)
	main.toggle_car()
	await test.ticks(10)

func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()  # sonst kommt sie erst beim nächsten Bild an

func _key_event(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code           # danach fragen die ui-Aktionen
	event.physical_keycode = code  # und danach die des Spiels
	event.pressed = down
	_send(event)

## Drücken und wieder loslassen. Dazwischen vergehen ein paar Takte wie unter einem echten Finger, in ein und demselben Takt
## gälte die Leertaste nach dem Schließen noch als eben gedrückt.
func _key(code: Key) -> void:
	_key_event(code, true)
	await test.ticks(3)
	_key_event(code, false)

func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		_send(event)
		if down:
			await test.ticks(3)

## Linken Stick nach unten (1) oder oben (-1) kippen und loslassen. Das muss wie bei echten Eingaben zwischen zwei Bildern
## ankommen: Mitten in einem Takt wählt Godot mit dem Stick nur beim ersten Mal weiter.
func _stick(tilt: float) -> void:
	for value: float in [tilt, 0.0]:
		await test.get_tree().process_frame
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXIS_LEFT_Y
		event.axis_value = value
		_send(event)
		await test.ticks(3)

## Linksklick an dieser Stelle der Oberfläche
func _click(at: Vector2) -> void:
	var where := test.get_viewport().get_final_transform() * at
	var move := InputEventMouseMotion.new()
	move.position = where
	_send(move)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = where
		event.pressed = down
		_send(event)
		if down:
			await test.ticks(3)

func _middle(of: Control) -> Vector2:
	return of.get_global_rect().get_center()

func _focus() -> Control:
	return test.get_viewport().gui_get_focus_owner()
