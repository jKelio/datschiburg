extends RefCounted
## Prüfungen der Geräusche: godot --path . -- --test --nur-ton
## Hören kann der Selbsttest nichts. Er mischt die Töne ab und rechnet nach, zählt mit, was sound.gd spielt, und legt eine
## Aufnahme der Autofahrt als ton.wav neben die Bilder.

const ENDLESS := ["bach", "bahn_motor", "bahn_rollen", "brunnen", "hupe", "menge", "motor_last_1700", "motor_last_3000", "motor_last_5000", "motor_last_850",
	"motor_leer_1700", "motor_leer_3000", "motor_leer_5000", "motor_leer_850", "quietschen", "reifen", "stadt", "verkehr_fahrt", "verkehr_stand", "zug_diesel", "zug_gueter", "zug_lok", "zug_rollen"]

var test: Node
var main: Node
var sound: Sound
var heard := []   # [Ton, Stelle, Takt]
var most := 0     # so viele Töne liefen höchstens gleichzeitig
var rate := int(AudioServer.get_mix_rate())  # damit mischt Godot: stumm 44,1 kHz, sonst wie die Tonausgabe, oft 48 kHz

func run(node: Node) -> void:
	test = node
	main = test.main
	sound = main.sound
	sound.clock = func(): return {hour = 10, minute = 7}  # sonst schlüge womöglich mitten in einer Prüfung die Uhr
	var listen := func(id: String, at: Vector3): heard.append([id, at, Engine.get_physics_frames()])
	var count := func(): most = maxi(most, sound.voices())
	sound.sounded.connect(listen)
	test.get_tree().physics_frame.connect(count)
	_check_files()
	await _check_steps()
	await _check_car()
	await _check_bell()
	await _check_horns()
	await _check_trains()
	await _check_clock()
	await _check_mute()
	_check_limit()
	sound.sounded.disconnect(listen)
	test.get_tree().physics_frame.disconnect(count)
	sound.clock = Time.get_time_dict_from_system

func _heard(id: String) -> int:
	return heard.filter(func(h: Array): return h[0].begins_with(id)).size()

## Nur die eigenen Schritte, sie haben keinen Ort
func _own_steps() -> Array:
	return heard.filter(func(h: Array): return h[0].begins_with("schritt") and h[1] == Vector3.INF)

# ---------------------------------------------------------------- Dateien

## Lassen sich alle Töne laden, laufen die Schleifen ohne Sprung weiter, und übersteuert nichts?
func _check_files() -> void:
	var files := ResourceLoader.list_directory("res://assets/ton")
	var broken := []
	var torn := []
	var loud := []
	var peak := 0.0
	var worst := Vector2.ZERO
	for file in files:
		var id := file.get_basename()
		var stream: AudioStream = sound.sounds.get(id)
		if stream == null or stream.get_length() < 0.1:
			broken.append(id)
			continue
		var loops: bool = stream.loop if stream is AudioStreamOggVorbis else stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
		if loops != (id in ENDLESS):
			broken.append(id + " (Schleife)")
		var wave := _mix(stream, 0.0, minf(stream.get_length(), 5.0))
		var high := _peak(wave)
		peak = maxf(peak, high)
		if high > db_to_linear(-1.0):
			loud.append("%s %.1f dB" % [id, linear_to_db(high)])
		if loops:
			var seam := _seam(stream)
			worst = worst.max(seam)
			if seam.x > 1.05 or seam.y > 3.0:
				torn.append("%s %.2f-mal, %.1f dB" % [id, seam.x, seam.y])
	check("Alle Töne lassen sich laden", broken.is_empty() and files.size() > 60, ", ".join(broken) if broken else "%d Dateien" % files.size())
	check("Kein Ton übersteuert", loud.is_empty(), ", ".join(loud) if loud else "höchste Spitze %.1f dBFS" % linear_to_db(peak))
	check("Schleifen haben keine Naht", torn.is_empty(), ", ".join(torn) if torn else "%d Schleifen, Sprung höchstens %.2f-mal so groß wie sonst im Ton, davor und danach höchstens %.1f dB Unterschied" % [ENDLESS.size(), worst.x, worst.y])

func check(label: String, ok: bool, info := "") -> void:
	test.check(label, ok, info)

func _mix(stream: AudioStream, from: float, length: float) -> PackedVector2Array:
	var playback := stream.instantiate_playback()
	playback.start(from)
	return playback.mix_audio(1.0, int(length * rate))

func _peak(wave: PackedVector2Array) -> float:
	var high := 0.0
	for v in wave:
		high = maxf(high, maxf(absf(v.x), absf(v.y)))
	return high

## Vergleicht den Übergang vom Ende zum Anfang mit der halben Sekunde davor und danach: Verhältnis der größten Sprünge von einem Wert
## zum nächsten und Unterschied der Lautstärke in dB
func _seam(stream: AudioStream) -> Vector2:
	var length := stream.get_length()
	if stream is AudioStreamWAV:
		length = float(stream.loop_end) / stream.mix_rate
	var wave := _mix(stream, length - 0.5, 1.0)
	var at := int(0.5 * rate)
	var usual := 0.0
	var here := 0.0
	var before := 0.0
	var after := 0.0
	for i in range(1, wave.size()):
		var step := absf(wave[i].x - wave[i - 1].x)
		if absi(i - at) < 40:
			here = maxf(here, step)
		else:
			usual = maxf(usual, step)
		if i < at:
			before += wave[i].x * wave[i].x
		else:
			after += wave[i].x * wave[i].x
	return Vector2(here / usual, absf(linear_to_db(before / after)) / 2.0)

# ---------------------------------------------------------------- Schritte

## Die Schritte kommen so oft, wie die Beine der Figur es vormachen, im Stand gar nicht
func _check_steps() -> void:
	var player: Player = main.player
	player.position = Terrain.on(-45, 5, 0.1)
	main.camera_rig.yaw = -PI / 2
	await test.ticks(5)
	var hidden: Array = test._hide_people(player.position, 60.0)
	test._fast(4)
	await test.ticks(40)
	heard.clear()
	await test.ticks(90)
	check("Im Stand kein Schritt", _own_steps().is_empty(), "%d" % _own_steps().size())
	var moves: AnimationPlayer = player.figure.find_children("*", "AnimationPlayer", true, false)[0]
	for keys: Array in [["vor"], ["vor", "rennen"]]:
		for key: String in keys:
			Input.action_press(key)
		await test.ticks(20)
		heard.clear()
		var beats := 0.0
		for i in 150:
			await test.ticks(1)
			beats += 2.0 * moves.get_playing_speed() / moves.current_animation_length / 60.0
		var steps := _own_steps().size()
		check("Schritte im Takt der Beine", absf(steps - beats) <= 1.0 and steps > 4, "%s: %d Schritte, die Beine machen %.1f" % ["rennen" if keys.size() > 1 else "laufen", steps, beats])
		for key: String in keys:
			Input.action_release(key)
		player.position = Terrain.on(-45, 5, 0.1)
	var who: Passerby = Crowd.people.filter(func(p): return p is not Walker and p.leader == null and p.mates.is_empty())[0]
	who.away = false
	who.stand(Crowd.flat(player.position) + Vector2(3, -6), Vector2.DOWN)
	who.head_for(Crowd.flat(player.position) + Vector2(3, 6))
	heard.clear()
	var way := 0.0
	for i in 300:
		var from := who.here
		await test.ticks(1)
		way += who.here.distance_to(from)
	var heard_steps := _heard("schritt")
	check("Passanten hört man gehen", heard_steps > 5 and absf(way / maxf(heard_steps, 1) - 0.7) < 0.2, "%d Schritte auf %.1f m" % [heard_steps, way])
	test._fast(1)
	test._show_people(hidden)
	var deck: Array = main.city.data.stege.filter(func(s): return s[5] == "holz" and Vector2(s[0], s[1]).distance_to(Vector2(229, -127)) < 12.0)[0]
	var middle := (Vector2(deck[0], -deck[1]) + Vector2(deck[2], -deck[3])) / 2.0
	var grounds := [Terrain.on(-45, 5), Terrain.walk(middle.x, middle.y), Terrain.on(-298, 315), Terrain.on(-760, 581)].map(sound.surface)
	check("Schritte klingen nach dem Untergrund", grounds == ["stein", "holz", "wiese", "kies"], "Rathausplatz %s, Steg %s, Park %s, Gleisbett %s" % grounds)

# ---------------------------------------------------------------- Das eigene Auto

## Auf einer leeren Platte hoch über der Stadt: Anfahren, Hupe, Rutschen und eine Wand
func _check_car() -> void:
	var ground := StaticBody3D.new()
	for box: Array in [[Vector3(400, 2, 400), Vector3(0, 299, 0)], [Vector3(60, 6, 2), Vector3(0, 303, -150)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = box[0]
		shape.position = box[1]
		ground.add_child(shape)
	main.add_child(ground)
	# Kein Taxi: Bei dessen Drehzahl löschen sich die Grundtöne zweier Aufnahmen manchmal aus, dann misst _pitch die Oktave
	var car: Car = main.cars.filter(func(c: Car): return c.model == "kompakt")[0]
	var parked := car.global_transform
	car.global_transform = Transform3D(Basis(), Vector3(0, 300.05, 100))
	main.player.global_position = car.to_global(Vector3(-1.7, 0.1, 0))
	await test.ticks(10)
	_key(KEY_H, true)
	await test.ticks(4)
	check("Zu Fuß hupt nichts", not sound._horn.playing)
	_key(KEY_H, false)
	heard.clear()
	main.toggle_car()
	await test.ticks(60)
	check("Tür und Motor beim Einsteigen", main.car == car and _heard("tuer") == 1 and absf(sound.rpm - 850.0) < 30.0, "%d U/min im Leerlauf" % sound.rpm)
	_key(KEY_H, true)
	await test.ticks(6)
	var hoots := sound._horn.playing
	_key(KEY_H, false)
	await test.ticks(6)
	check("Taste H hupt, solange sie gedrückt ist", hoots and not sound._horn.playing)
	var ear := AudioEffectCapture.new()
	ear.buffer_length = 1.0
	var bus := AudioServer.get_bus_index("Spieler")
	AudioServer.add_bus_effect(bus, ear)
	var record := AudioEffectRecord.new()
	record.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, record)
	record.set_recording_active(true)
	Input.action_press("vor")
	var quarter := rate / 4  # eine Viertelsekunde
	var tones := []
	var due := []
	for speed: float in [3.0, 5.2]:
		for i in 30:
			car.linear_velocity = Vector3(0, 0, -speed)
			await test.ticks(1)
		ear.clear_buffer()
		for i in 120:  # gemischt wird in echter Zeit, die Takte können nach einem Ruckler schneller laufen
			if ear.get_frames_available() >= quarter:
				break
			car.linear_velocity = Vector3(0, 0, -speed)
			await test.ticks(1)
		tones.append(_pitch(ear.get_buffer(mini(ear.get_frames_available(), quarter))))
		due.append(sound.rpm / 30.0 * pow(1250.0 / car.spec.mass, 0.2))  # vier Zylinder zünden zweimal je Umdrehung
	var fits: bool = absf(tones[0] / due[0] - 1.0) < 0.05 and absf(tones[1] / due[1] - 1.0) < 0.05
	check("Motor wird mit dem Tempo höher", fits and due[1] / due[0] > 1.5 and sound.gear == 0, "bei 11 km/h %.0f Hz, bei 19 km/h %.0f Hz, nach der Drehzahl %.0f und %.0f Hz" % (tones + due))
	var highest := 0.0
	var gears := {}
	for i in 150:
		await test.ticks(1)
		highest = maxf(highest, sound.rpm)
		gears[sound.gear] = true
	check("Der Motor schaltet hoch", gears.size() >= 3 and highest < 5300.0, "%d Gänge, höchstens %d U/min" % [gears.size(), highest])
	check("Beim Fahren quietscht nichts", not sound._skid.playing)
	await _check_curves(car)
	Input.action_press("springen")
	Input.action_press("links")
	var squeal := 0.0
	car.linear_velocity = -car.global_basis.z * 20.0
	for i in 60:
		await test.ticks(1)
		squeal = maxf(squeal, _skid())
	Input.action_release("springen")
	Input.action_release("links")
	check("Reifen quietschen beim Rutschen", squeal > 0.2, "mit Handbremse bei 72 km/h bis %.0f dB" % linear_to_db(squeal))
	for impact: Array in [[2.5, "aufprall_klein"], [15.0, "aufprall_gross"]]:
		car.global_transform = Transform3D(Basis(), Vector3(0, 300.05, -149.0 + car.size.z / 2.0 + 1.0))
		car.angular_velocity = Vector3.ZERO
		car.linear_velocity = Vector3.ZERO
		await test.ticks(20)
		heard.clear()
		car.linear_velocity = Vector3(0, 0, -impact[0])
		sound._velocity = car.linear_velocity  # dieser Schubs zählt nicht als Aufprall
		await test.ticks(50)
		check("Aufprall", _heard("aufprall") == 1 and _heard(impact[1]) == 1, "mit %.0f km/h %s" % [impact[0] * 3.6, ", ".join(heard.map(func(h): return h[0]))])
	record.set_recording_active(false)
	record.get_recording().save_to_wav(test.folder + "/ton.wav")
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	AudioServer.remove_bus_effect(bus, 0)
	car.linear_velocity = Vector3.ZERO
	main.toggle_car()
	await test.ticks(40)
	check("Nach dem Aussteigen ist der Motor aus", not sound._motor.any(func(p): return p.playing))
	car.global_transform = parked
	main.player.position = Terrain.on(-37, 13, 0.1)
	ground.free()
	await test.ticks(5)

func _skid() -> float:
	return sound._skid.volume_linear if sound._skid.playing else 0.0

## Fahren wie mit der Tastatur: bei 50 km/h kurz nach links tippen, dann eine Kurve nach rechts. Danach geradeaus, dabei das Gas
## immer wieder loslassen und ein Rad kurz vom Boden heben. Das Auto soll dabei klingen, als wäre nichts.
func _check_curves(car: Car) -> void:
	var start := Transform3D(Basis(), Vector3(100, 300.05, 150))
	car.global_transform = start
	car.angular_velocity = Vector3.ZERO
	car.linear_velocity = Vector3(0, 0, -13.9)  # nur einmal: Wer das Tempo in jedem Takt setzt, drückt die Federung zusammen
	var squeal := 0.0
	for i in 200:
		_hold("links", i >= 60 and i < 75)
		_hold("rechts", i >= 100 and i < 170)
		_hold("vor", car.linear_velocity.length() < 13.9)
		await test.ticks(1)
		if i >= 40:
			squeal = maxf(squeal, _skid())
	check("In gewöhnlichen Kurven quietscht nichts", squeal < 0.04, "höchstens %.0f dB" % linear_to_db(maxf(squeal, 0.001)))
	car.global_transform = start
	car.angular_velocity = Vector3.ZERO
	var shifts := 0
	var gaps := 0
	var lifted := false
	for i in 280:
		if i % 40 == 0:
			car.linear_velocity = Vector3(0, 0, -10.0)
		_hold("vor", i % 40 < 20)
		car._wheels[0].wheel_rest_length = 0.0 if i >= 170 and i < 182 else Car.REST
		var before := sound.gear
		await test.ticks(1)
		if i >= 80:
			shifts += int(sound.gear != before)
			lifted = lifted or not car._wheels[0].is_in_contact()
			gaps += int(not sound._tyres.playing)
	Input.action_release("vor")
	check("Wer das Gas antippt, bringt den Motor nicht zum Schalten", shifts <= 1, "%d-mal in gut drei Sekunden" % shifts)
	check("Hebt ein Rad ab, rollt das Auto hörbar weiter", lifted and gaps == 0, "%d Takte ohne Rollgeräusch" % gaps)

func _hold(action: String, down: bool) -> void:
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()  # sonst kommt sie erst beim nächsten Bild an, und bis dahin können acht Takte vergehen

## Grundton in Hertz: die kürzeste Verschiebung, bei der sich die Welle fast so gut mit sich selbst deckt wie bei der besten
func _pitch(wave: PackedVector2Array) -> float:
	const THIN := 16
	var x := PackedFloat32Array()
	for i in wave.size() / THIN:
		var sum := 0.0
		for k in THIN:
			sum += wave[i * THIN + k].x
		x.append(sum)
	var fits := PackedFloat32Array()
	for shift in range(0, rate / THIN / 40):
		var sum := 0.0
		for i in x.size() - shift:
			sum += x[i] * x[i + shift]
		fits.append(sum / (x.size() - shift))
	var best := 0.0
	for shift in range(rate / THIN / 250, fits.size()):
		best = maxf(best, fits[shift])
	for shift in range(rate / THIN / 250, fits.size() - 1):
		if fits[shift] > 0.5 * best and fits[shift] >= fits[shift - 1] and fits[shift] >= fits[shift + 1]:
			return rate / float(THIN) / shift
	return 0.0

# ---------------------------------------------------------------- Warnungen

## Die Bahn klingelt, wenn die Spielfigur auf ihrem Gleis steht, und sonst nicht
func _check_bell() -> void:
	var at := Terrain.on(15, 100)
	var tram: Tram = main.trams[0]
	var s := tram.curve.get_closest_offset(Vector3(at.x, 0, at.z))
	var on := Crowd.flat(tram.curve.sample_baked(s))
	var along := (Crowd.flat(tram.curve.sample_baked(s + 1.0)) - on).normalized()
	var hidden: Array = test._hide_people(at, 160.0)
	test._fast(4)
	for aside: float in [0.0, 3.5]:
		main.player.position = Terrain.on(-37, 13, 0.1)
		for t: Tram in main.trams:
			while t != tram and Crowd.flat(t.curve.sample_baked(t.offset)).distance_to(on) < 200.0:
				t.offset = fposmod(t.offset + 100.0, t.curve.get_baked_length())
		tram.offset = s - 50.0
		tram._speed = 8.0
		tram._wait = 0.0
		await test.ticks(12)  # Wer schon dort steht, wo eben noch eine versetzte Bahn war, den schleudert sie kilometerweit fort
		var spot := on + Vector2(-along.y, along.x) * aside
		main.player.position = Terrain.on(spot.x, spot.y, 0.05)
		heard.clear()
		var start := Engine.get_physics_frames()
		await test.ticks(420)
		var rings := heard.filter(func(h): return h[0] == "bahn_glocke").map(func(h): return (h[2] - start) / 60.0)
		if aside == 0.0:
			check("Die Bahn klingelt vor der Spielfigur", rings.size() == 2 and rings[1] - rings[0] > 3.9, "nach " + ", ".join(rings.map(func(t): return "%.1f s" % t)))
		else:
			check("Neben dem Gleis klingelt sie nicht", rings.is_empty() and tram.offset > s, "%d-mal, die Bahn fährt vorbei" % rings.size())
	test._fast(1)
	test._show_people(hidden)

## Autos hupen erst nach fünf Sekunden und höchstens alle sechs, ob die Spielfigur im Weg steht oder ihr Auto
func _check_horns() -> void:
	main.traffic.limit = 0
	var from := Vector2(60, -186)  # Karlstraße
	var hidden: Array = test._hide_people(Terrain.on(from.x, from.y), 160.0)
	var car: Car = main.cars[0]
	var parked := car.global_transform
	test._fast(4)
	for driving: bool in [false, true]:
		main.player.position = Terrain.on(from.x, from.y - 12.0, 0.1)
		await test.ticks(10)
		var d: Driver = test._lone_car(from, Vector2.RIGHT)
		var ahead := d.path(20.0)
		if driving:
			car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Terrain.on(ahead.x, ahead.y, 0.1))
			main.player.position = car.to_global(Vector3(-1.7, 0.1, 0))
			await test.ticks(2)
			main.toggle_car()
		else:
			main.player.position = Terrain.on(ahead.x, ahead.y, 0.05)
		heard.clear()
		var stood := 0
		for i in 1200:
			await test.ticks(1)
			stood = 0 if d.speed > 0.0 else stood + 1
			if stood == 740:
				break
		var stop := Engine.get_physics_frames() - stood
		var hoots := heard.filter(func(h): return h[0] == "hupe").map(func(h): return (h[2] - stop) / 60.0)
		var good: bool = hoots.size() == 2 and hoots[0] > 4.8 and hoots[0] < 6.5 and hoots[1] - hoots[0] > 5.9
		check("Autos hupen, wenn das Auto im Weg steht" if driving else "Autos hupen, wenn die Spielfigur im Weg steht", good, "nach " + ", ".join(hoots.map(func(t): return "%.1f s" % t)))
		if driving:
			main.toggle_car()
		else:
			car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Terrain.on(ahead.x, ahead.y, 0.1))
			await test.ticks(70)  # so lange dauert es, bis der Verkehr abgestellte Autos kennt
		main.player.position = Terrain.on(d.here.x + 3.0, d.here.y - 3.5, 0.1)
		heard.clear()
		await test.ticks(340)
		check("Wer nur daneben steht, wird nicht angehupt", _heard("hupe") == 0 and d.stood > 5.6, "%d-mal, das Auto wartet hinter einem abgestellten" % _heard("hupe"))
		car.global_transform = parked
	test._fast(1)
	test._show_people(hidden)
	main.traffic.limit = Traffic.MOST

## Ein Zug kommt an Gleis 2 oder 3 an, hält und fährt ab: Er rollt hörbar ein, im Stand summt nur die Lok, die Türen zischen,
## piepen und fallen zu, und beim Anfahren zieht der Antrieb an
func _check_trains() -> void:
	var station: Dictionary = Platforms.list.filter(func(p: Dictionary) -> bool: return p.name == "2/3")[0]
	var spot := Platforms.spot(station, Platforms.along(station, Platforms.MIDDLE), 0.5)
	main.player.position = Terrain.walk(spot.x, spot.y) + Vector3.UP * 0.1
	var t: Train = null
	for i in 6000:
		var near := Railway.trains.filter(func(o: Train) -> bool: return o.route.track in station.tracks and not o.served and o.stop - o.front < 90.0 and o.speed > 5.0)
		if near:
			t = near[0]
			break
		main.railway._run(0.25)
	if t == null:
		check("Zug für die Tonprobe gefunden", false)
		return
	await test.ticks(60)
	heard.clear()
	test._fast(6)
	var roll := [0.0, 0.0, 0.0]  # am lautesten beim Einfahren, im Stand, beim Ausfahren
	var hum := [0.0, 0.0, 0.0]
	var stood := 0.0
	for i in 60 * 150:
		await test.ticks(1)
		if t.served and (t.speed > 9.0 or not is_instance_valid(t)):
			break
		for pair: Sound.Pair in sound._trains:
			if pair.who == t and pair.wanted:
				var phase := 0 if t.wait <= 0.0 and not t.served and t.doors == 0.0 else (1 if t.speed == 0.0 else 2)
				stood += float(phase == 1) / 60.0
				if phase != 1 or stood > 1.0:
					hum[phase] = maxf(hum[phase], pair.loops[0].volume_linear if pair.loops[0].playing else 0.0)
					roll[phase] = maxf(roll[phase], pair.loops[1].volume_linear if pair.loops[1].playing else 0.0)
	test._fast(1)
	var own := heard.filter(func(h: Array) -> bool: return t.exits().any(func(door: Array) -> bool: return door[0].distance_to(h[1]) < 1.1))
	var doors := own.map(func(h: Array) -> String: return h[0]).filter(func(id: String) -> bool: return id.begins_with("zug_"))
	check("Zug rollt hörbar ein und aus, im Stand summt er nur", roll[0] > 0.1 and roll[1] == 0.0 and roll[2] > 0.1 and hum[1] > 0.02 and hum[2] > hum[1] * 1.5, "Rollen %.2f, %.2f, %.2f, Antrieb %.2f, %.2f, %.2f" % (roll + hum))
	check("Türen zischen, piepen und schließen", doors == ["zug_tueren_auf", "zug_piepen", "zug_tueren_zu"], ", ".join(doors))
	heard.clear()
	t.whistled.emit()
	check("Der Pfiff kommt vom Zug", _heard("zug_pfiff") == 1 and heard[-1][1].distance_to(t.route.at(t.front)) < 3.0)

# ---------------------------------------------------------------- Uhr, Stummschalten, Zahl der Töne

func _check_clock() -> void:
	var bus := AudioServer.get_bus_index("Glocken")
	main.player.position = Terrain.on(-37, 13, 0.1)
	sound._due.clear()
	for p: Node in sound._all:
		if p.bus == "Glocken":
			p.stop()  # kurz nach zwölf und nach sechs läuten sie sonst noch nach der echten Uhr
	for i in 120:
		if AudioServer.get_bus_peak_volume_left_db(bus, 0) < -60.0:
			break
		await test.get_tree().process_frame
	test._fast(8)
	for time: Array in [[13, 38, 0, 0, 60], [13, 45, 3, 0, 320], [14, 0, 4, 2, 880]]:
		heard.clear()
		sound.clock = func(): return {hour = time[0], minute = time[1]}
		var level := -200.0
		for i in time[4]:
			await test.ticks(1)
			level = maxf(level, AudioServer.get_bus_peak_volume_left_db(bus, 0))
		var struck := [_heard("perlach_viertel"), _heard("perlach_stunde")]
		check("Um %d:%02d schlägt es richtig" % time.slice(0, 2), struck == time.slice(2, 4) and _heard("dom") == 0 and (level > -40.0) == (time[2] > 0), "%d Viertel, %d Stunden, lautester Schlag %.0f dBFS" % (struck + [level]))
	sound.strike(12, 0)
	var due := sound._due.map(func(entry): return entry[1])
	sound._due.clear()
	check("Mittags zwölf Schläge und Geläut", due.count("perlach_stunde") == 12 and due.slice(-2) == ["dom", "st_ulrich"], "%d Schläge, dann %s" % [due.count("perlach_stunde"), " und ".join(due.slice(-2))])
	test._fast(1)

func _check_mute() -> void:
	var seen := []
	for i in 2:
		_key(KEY_M, true)
		_key(KEY_M, false)
		for k in 3:
			await test.get_tree().process_frame
		seen.append([AudioServer.is_bus_mute(0), main.hud._hint.text])
	check("Taste M schaltet den Ton aus und wieder an", seen == [[true, "Ton aus"], [false, "Ton an"]], str(seen))

## Alle auf einmal anfordern: Mehr als die Grenze dürfen nicht laufen
func _check_limit() -> void:
	for p: Node in sound._all:
		if p.stream:
			sound._loop(p, 0.004)
	check("Zahl der Töne bleibt in der Grenze", sound._all.size() > Sound.MOST and sound.voices() == Sound.MOST and most <= Sound.MOST, "%d Abspieler, auf einmal höchstens %d, in den Prüfungen davor %d" % [sound._all.size(), sound.voices(), most])
	for p: Node in sound._all:
		p.stop()
