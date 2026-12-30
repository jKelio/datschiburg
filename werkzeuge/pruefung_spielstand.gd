extends RefCounted
## Prüfungen des Spielstands: godot --path . -- --test --nur-spielstand
## Gespeichert wird hier nur in eine eigene Datei. Den Neustart prüft ein zweites Spiel ohne Fenster, das mit --neustart=<Fall>
## dieselbe Datei lädt: So ist dort wirklich nichts mehr aus dem ersten Lauf da.

const FILE := "user://pruefung_spielstand.json"
const SCRIPT := "user://pruefung_messskript.gd"
const REPORT := "user://pruefung_neustart.txt"  # die Zeilen des zweiten Spiels, seine Ausgabe verdreht unter Windows die Umlaute
## So lädt ein Messskript das Spiel
const MEASURE := """extends SceneTree
func _initialize() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	_run()
func _run() -> void:
	while current_scene == null or not current_scene.is_node_ready():
		await process_frame
	print("PFAD[%s]" % current_scene.savegame.path)
	quit()
"""

var test: Node
var main: Node
var tree: SceneTree
var save: Savegame
var input: RefCounted  # Tasten, Gamepad und Maus aus pruefung_menue.gd
var _said: PackedStringArray = []

func run(node: Node) -> void:
	test = node
	main = test.main
	tree = test.get_tree()
	save = main.savegame
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--neustart="):
			await _after_restart(a.trim_prefix("--neustart="))
			_write_text(REPORT, "\n      ".join(_said))
			return
	input = load("res://werkzeuge/pruefung_menue.gd").new()
	input.test = test
	var real := _fingerprint(Savegame.PATH)
	var nodes: Array = [main.missions, main.licence, main.taxi]
	var modes := nodes.map(func(n: Node): return n.process_mode)
	var before := [main.taxi.money, main.taxi.rides]
	_check_real_file()
	_clear()
	await _check_autosave()
	await _check_ban()
	_check_broken()
	await _check_new_game()
	_check_restarts()
	save.path = ""
	_remove(FILE)
	_remove_copies()
	DirAccess.remove_absolute(SCRIPT)
	DirAccess.remove_absolute(REPORT)
	_clear()
	main.taxi.money = before[0]
	main.taxi.rides = before[1]
	main.hud.show_money(before[0])
	for i in nodes.size():
		nodes[i].process_mode = modes[i]
	check("Der echte Spielstand ist unangetastet", _fingerprint(Savegame.PATH) == real, real)

func check(label: String, ok: bool, info := "") -> void:
	test.check(label, ok, info)
	_said.append("%s  %s  %s" % ["OK    " if ok else "FEHLER", label, info])

# ---------------------------------------------------------------- Werkzeug

## Alles wie zu Spielbeginn, soweit es im Spielstand steht
func _clear() -> void:
	if main.missions.snack != null:
		main.missions.snack.free()
		main.missions.snack = null
	main.missions.done = 0
	main.taxi.money = 0
	main.taxi.rides = 0
	main.licence.reset()
	main.hud.show_money(0)
	main.hud.show_days(Missions.DAYS)

func _put(done: int, money: int, rides: int, points: int, banned: float, piece: bool) -> void:
	_clear()
	main.missions.restore(done, piece)
	main.taxi.money = money
	main.taxi.rides = rides
	main.licence.points = points
	main.licence.banned = banned

func _stored() -> Dictionary:
	return Savegame.read(FILE)

func _fingerprint(file: String) -> String:
	return "%s %d" % [FileAccess.get_md5(file), FileAccess.get_modified_time(file)] if FileAccess.file_exists(file) else "fehlt"

func _write_text(file: String, text: String) -> void:
	FileAccess.open(file, FileAccess.WRITE).store_string(text)

func _remove(file: String) -> void:
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(file + ".tmp")

## Die Kopien zu FILE aus diesem Anlass
func _copies(why: String) -> Array:
	var stem := "%s_%s_" % [FILE.get_file().get_basename(), why]
	return Array(DirAccess.get_files_at("user://")).filter(func(f: String): return f.begins_with(stem)).map(func(f: String): return "user://" + f)

func _remove_copies() -> void:
	for why: String in ["alt", "beschaedigt"]:
		for file: String in _copies(why):
			DirAccess.remove_absolute(file)

## Ein zweites Spiel ohne Fenster: [Rückgabewert, Ausgabe]
func _game(args: Array) -> Array:
	var output := []
	var all := ["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://")] + args
	var code := OS.execute(OS.get_executable_path(), all, output, true)
	return [code, "".join(output)]

func _into_cab() -> void:
	var cab: Car = main.cars[0]  # das Taxi am Start
	main.player.global_position = cab.to_global(Vector3(-cab.size.x / 2.0 - 0.6, 0, 0))
	main.toggle_car()

# ---------------------------------------------------------------- Im selben Spiel

## --test, --fotos und Skripte benutzen den echten Spielstand nicht
func _check_real_file() -> void:
	check("Mit --test ist kein Spielstand offen", save.path.is_empty(), save.path)
	var none := PackedStringArray()
	var cases := [Savegame.normal_start(none, none, true), not Savegame.normal_start(none, PackedStringArray(["--test"]), true),
		not Savegame.normal_start(none, PackedStringArray(["--fotos"]), true), not Savegame.normal_start(PackedStringArray(["--script", "x.gd"]), none, true),
		not Savegame.normal_start(PackedStringArray(["-s", "x.gd"]), none, true), not Savegame.normal_start(none, none, false)]
	check("Nur ein gewöhnlicher Start öffnet den echten Spielstand", not cases.has(false), str(cases))
	_write_text(SCRIPT, MEASURE)
	var ran := _game(["--script", ProjectSettings.globalize_path(SCRIPT)])
	check("Auch ein Messskript mit --script, das die Spielszene lädt, öffnet ihn nicht", "PFAD[]" in ran[1], "Rückgabewert %d" % ran[0])

## Jede Änderung kommt von selbst in die Datei
func _check_autosave() -> void:
	_remove(FILE)
	save.open(FILE)
	await test.ticks(10)
	check("Ohne Spielstand beginnt ein neues Spiel", main.missions.done == 0 and main.taxi.money == 0 and main.licence.points == 0 and not FileAccess.file_exists(FILE))
	main.missions._complete("Taxischein")
	await test.ticks(3)
	var got := _stored()
	check("Gespeichert nach einer Mission", got.get("missions") == 1 and got.get("money") == Missions.PAY[0], str(got))
	main.taxi.money += 850  # so bucht taxi.gd eine bezahlte Fahrt
	main.taxi.rides += 1
	await test.ticks(3)
	got = _stored()
	check("Gespeichert nach einer Fahrt", got.get("money") == Missions.PAY[0] + 850 and got.get("rides") == 1, str(got))
	main.licence._punish("rot")
	await test.ticks(3)
	check("Gespeichert nach jedem Punkt", _stored().get("points") == Licence.COST, str(_stored()))
	main.missions.restore(main.missions.done, true)
	await test.ticks(3)
	var had: Variant = _stored().get("datschi")
	main.missions.soothe(main.player.figure)  # verschenkt
	await test.ticks(3)
	check("Gespeichert, wenn man ein Stück Datschi bekommt und wenn man es hergibt", had == true and _stored().get("datschi") == false)

## Der Entzug: seine Restzeit, der aufgeschobene, das Zurückkaufen und das Speichern beim Beenden
func _check_ban() -> void:
	if main.car:
		main.toggle_car()
	main.licence.process_mode = Node.PROCESS_MODE_INHERIT
	for i in 3:
		main.licence._punish("rot")
	await test.ticks(3)
	check("Gespeichert beim Entzug", _stored().get("banned", 0.0) > Licence.BAN - 1.0, str(_stored()))
	test._fast(8)
	await test.ticks(int((Savegame.TICK + 2.0) * 60.0))
	test._fast(1)
	var got: float = _stored().get("banned", 0.0)
	check("Die Restzeit kommt während des Entzugs regelmäßig in die Datei", got < Licence.BAN - Savegame.TICK + 0.5 and absf(got - main.licence.banned) < Savegame.TICK + 0.1, "Datei %.1f, Spiel %.1f" % [got, main.licence.banned])
	main.licence.process_mode = Node.PROCESS_MODE_DISABLED
	var menu: PauseMenu = main.pause_menu
	menu._quit.pressed.disconnect(tree.quit)  # sonst wäre hier Schluss
	save.write()
	main.licence.banned -= 1.5  # weniger als TICK: Von selbst käme das nicht in die Datei
	await input._key(KEY_ESCAPE)
	var old: float = _stored().banned
	await input._click(input._middle(menu._quit))
	check("„Beenden“ im Pausenmenü speichert", old != _stored().banned and is_equal_approx(_stored().banned, main.licence.banned), "%.1f, dann %.1f" % [old, _stored().banned])
	menu._quit.pressed.connect(tree.quit)
	await input._key(KEY_ESCAPE)
	main.licence.banned -= 1.5
	save.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check("Das Schließen des Fensters speichert", is_equal_approx(_stored().banned, main.licence.banned))
	main.licence.banned = 0.0
	main.licence.pending = true
	save.write()
	var deferred: float = _stored().banned
	main.licence.pending = false
	main.licence.seizing = true
	save.write()
	check("Ein aufgeschobener oder gerade beginnender Entzug steht voll im Spielstand", deferred == Licence.BAN and _stored().banned == Licence.BAN, "%.0f und %.0f" % [deferred, _stored().banned])
	main.licence.reset()
	main.licence.points = Licence.LIMIT
	main.licence.banned = 100.0
	main.taxi.money = 1000
	await test.ticks(3)
	main.licence.buy_back()
	await test.ticks(3)
	var bought := _stored()
	check("Gespeichert nach dem Zurückkaufen", bought.get("money") == 1000 - Licence.PRICE and bought.get("points") == 0 and bought.get("banned") == 0, str(bought))

## Kaputte Dateien: kein Absturz, alles wie neu, die alte Datei bleibt als Kopie. Und ein Absturz beim Speichern
func _check_broken() -> void:
	var good := JSON.stringify({version = 1, missions = 2, money = 5, points = 2, banned = 0, rides = 1, datschi = false})
	var cases := {"Zeichensalat": "}{ kein JSON", "abgeschnitten": good.left(20), "leer": "", "falscher Typ": good.replace("5", "\"viel\""),
		"unmöglicher Wert": good.replace("\"missions\":2", "\"missions\":7"), "neuere Version": good.replace("\"version\":1", "\"version\":99")}
	for id: String in cases:
		_clear()
		_remove_copies()
		_write_text(FILE, cases[id])
		save.open(FILE)
		var copies := _copies("beschaedigt")
		var kept: bool = copies.size() == 1 and FileAccess.get_file_as_string(copies[0]) == cases[id]
		check("Beschädigt (%s): neues Spiel, die Datei bleibt als Kopie" % id, main.missions.done == 0 and main.taxi.money == 0 and kept and _stored().get("money") == 0, str(copies))
	_clear()
	_remove(FILE)
	_write_text(FILE + ".tmp", good)
	save.open(FILE)
	check("Beim Umbenennen abgestürzt: Der Stand daneben zählt", main.missions.done == 2 and main.taxi.money == 5 and _stored().get("money") == 5)
	_clear()
	_write_text(FILE + ".tmp", "{\"vers")
	save.open(FILE)
	check("Beim Schreiben abgestürzt: Der alte Stand zählt", main.missions.done == 2 and main.taxi.money == 5)

## „Neues Spiel“: Rückfrage, ohne Bestätigung ändert sich nichts, mit ihr bleibt der alte Stand als Kopie
func _check_new_game() -> void:
	_remove_copies()
	_remove(FILE)
	_put(2, 4300, 3, 4, 0.0, false)
	main.hud.show_money(main.taxi.money)
	main.hud.show_licence(main.licence.points, main.licence.banned, false)  # licence.gd ruht hier
	main.hud.report("")  # sonst steht auf den Bildern noch die letzte Meldung
	save.path = FILE
	save.write()
	var menu: PauseMenu = main.pause_menu
	var restarts := [0]
	var restart := save.restart
	save.restart = func(): restarts[0] += 1
	var before := _fingerprint(FILE)
	var seen := []
	await input._key(KEY_ESCAPE)
	await test.shot("spielstand_menue")
	await input._key(KEY_DOWN)
	await input._key(KEY_DOWN)
	await input._key(KEY_ENTER)
	seen.append(menu._check.visible and not menu._list.visible and input._focus() == menu._cancel)
	await test.shot("spielstand_rueckfrage")
	await input._key(KEY_ENTER)
	seen.append(menu.visible and not menu._check.visible and input._focus() == menu._new)
	await input._key(KEY_ENTER)
	await input._key(KEY_ESCAPE)
	seen.append(menu.visible and tree.paused and not menu._check.visible)
	check("Mit Tasten: „Abbrechen“ ist vorgewählt, Enter und Esc brechen ab", not seen.has(false), str(seen))
	await input._key(KEY_ESCAPE)
	seen = []
	await input._pad(JOY_BUTTON_START)
	await input._pad(JOY_BUTTON_DPAD_DOWN)
	await input._pad(JOY_BUTTON_DPAD_DOWN)
	for out: JoyButton in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]:
		await input._pad(JOY_BUTTON_A)
		seen.append(menu._check.visible and input._focus() == menu._cancel)
		await input._pad(out)
		seen.append(menu.visible and tree.paused and not menu._check.visible)
	check("Mit dem Gamepad: A auf „Abbrechen“, B und Start brechen ab", not seen.has(false), str(seen))
	await input._click(input._middle(menu._new))
	var opened := menu._check.visible
	await test.ticks(3)
	await input._click(input._middle(menu._cancel))
	check("Mit der Maus abbrechen", opened and not menu._check.visible and menu.visible)
	check("Ohne Bestätigung ändert sich nichts", restarts[0] == 0 and _fingerprint(FILE) == before and _copies("alt").is_empty() and save.path == FILE and main.taxi.money == 4300)
	await input._click(input._middle(menu._new))
	await input._key(KEY_DOWN)
	await input._key(KEY_ENTER)
	var copies := _copies("alt")
	check("„Neu beginnen“ startet das Spiel neu", restarts[0] == 1 and not FileAccess.file_exists(FILE) and save.path.is_empty())
	check("Der alte Spielstand bleibt als Kopie", copies.size() == 1 and Savegame.read(copies[0]).get("money") == 4300, str(copies))
	await input._key(KEY_ESCAPE)
	await input._key(KEY_ESCAPE)
	main.taxi.money = 1
	save.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await test.ticks(3)
	check("Danach schreibt das alte Spiel nichts mehr", not FileAccess.file_exists(FILE) and not tree.paused)
	save.restart = restart

# ---------------------------------------------------------------- Beenden und neu starten

## Ein zweites Spiel lädt, was dieses gespeichert hat
func _check_restarts() -> void:
	# [Fall, Prüfung, Missionen, Geld, Fahrten, Punkte, Entzug, Datschi]
	var cases := [["eins", "Neustart nach Mission 1", 1, 2000, 0, 2, 0.0, false],
		["zwei", "Neustart mitten in Mission 3, mit Entzug und Datschi", 2, 4321, 3, 8, 120.0, true],
		["drei", "Neustart nach allen drei Missionen", 3, 11000, 5, 0, 0.0, false],
		["mitten", "Neustart mitten in Mission 1", 0, 850, 1, 0, 0.0, false],
		["kaputt", "Start mit beschädigtem Spielstand", -1, 0, 0, 0, 0.0, false]]
	for c: Array in cases:
		_remove(FILE)
		_remove_copies()
		if c[2] < 0:
			_write_text(FILE, "}{")
		else:
			_put(c[2], c[3], c[4], c[5], c[6], c[7])
			main.missions.step = Missions.Step.DRIVE  # der Schritt steht nicht im Spielstand
			save.path = FILE
			save.write()
			save.path = ""
			main.missions.step = Missions.Step.EXAM_WAIT
		DirAccess.remove_absolute(REPORT)
		var ran := _game(["--", "--test", "--nur-spielstand", "--neustart=" + c[0]])
		print("      ", FileAccess.get_file_as_string(REPORT))
		check(c[1], ran[0] == 0 and "ERGEBNIS: 0 Fehler" in ran[1], "Rückgabewert %d" % ran[0])

## Läuft im zweiten Spiel: Ist alles so da, wie es gespeichert war?
func _after_restart(case: String) -> void:
	save.open(FILE)
	for node: Node in [main.missions, main.licence, main.taxi]:
		node.process_mode = Node.PROCESS_MODE_INHERIT
	await test.ticks(60)
	var m: Missions = main.missions
	var values := [m.done, main.taxi.money, main.taxi.rides, main.licence.points]
	var got := "Schritt %s, Werte %s, Entzug %.1f" % [Missions.Step.keys()[m.step], values, main.licence.banned]
	var days: String = main.hud._days.text
	match case:
		"eins":
			check("Missionen, Geld, Punkte wieder da", values == [1, 2000, 0, 2] and days.begins_with("Noch 6 "), got)
			check("Die Prüferin ist weg, die Bäckerin wartet", m.step == Missions.Step.BAKER_WAIT and m.examiner == null and main.taxi.booked == m.baker, got)
			_into_cab()
			test._fast(4)
			for i in 3600:
				if m.step == Missions.Step.TO_MARKET:
					break
				await test.ticks(1)
			test._fast(1)
			check("Sie steigt beim ersten Halt ein", m.step == Missions.Step.TO_MARKET, Missions.Step.keys()[m.step])
		"zwei":
			check("Missionen, Geld, Punkte, Fahrten wieder da", values == [2, 4321, 3, 8] and days.begins_with("Noch 5 "), got)
			check("Die Restzeit des Entzugs bleibt", main.licence.banned > 118.0 and main.licence.banned <= 120.0, got)
			var left: float = main.licence.banned
			tree.paused = true
			await test.ticks(120)
			tree.paused = false
			check("Angehalten läuft sie nicht weiter", left - main.licence.banned < 0.05, "%.2f s" % (left - main.licence.banned))
			_into_cab()
			check("Ans Steuer darf man nicht", main.car == null)
			check("Mission 3 wartet von vorn", m.step == Missions.Step.STATION_WAIT and main.taxi.quest.get("name") == "Hauptbahnhof" and m.crate == null, got)
			main.player.global_position = Terrain.on(m.bakery_spot.x, m.bakery_spot.y - 3.0, 0.1)  # Passanten sieht man nur in der Nähe
			await test.ticks(60)
			check("Die Bäckerin steht vor dem Laden", m.baker.visible and m.baker.here.distance_to(m.bakery_spot) < 0.3, "%.2f m" % m.baker.here.distance_to(m.bakery_spot))
			check("Das Stück Datschi ist in den Händen", m.snack != null and m.snack.visible and m.snack.global_position.distance_to(main.player.global_position) < 1.5)
		"drei":
			check("Missionen, Geld, Fahrten wieder da", values == [3, 11000, 5, 0] and days.begins_with("Noch 4 "), got)
			check("Alles steht wie nach Mission 3", m.step == Missions.Step.DONE and m.crate != null and m.crate.global_position.distance_to(Terrain.on(m.bakery_spot.x, m.bakery_spot.y + 0.75, 0.105)) < 0.05, got)
			main.player.global_position = Terrain.on(m.bakery_spot.x, m.bakery_spot.y - 1.2, 0.1)
			await test.ticks(30)
			check("Die Bäckerin verkauft Datschi", m.sells())
		"mitten":
			check("Geld und Fahrten wieder da", values == [0, 850, 1, 0], got)
			check("Mission 1 beginnt von vorn", m.step == Missions.Step.EXAM_WAIT and m.exam == 0 and m.examiner != null and main.taxi.booked == m.examiner, got)
		"kaputt":
			check("Das Spiel beginnt neu", m.step == Missions.Step.EXAM_WAIT and values == [0, 0, 0, 0], got)
			check("Die alte Datei liegt als Kopie daneben", _copies("beschaedigt").size() == 1)
