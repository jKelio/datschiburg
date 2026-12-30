class_name Savegame
extends Node
## Spielstand: geschaffte Missionen, Geld, Führerschein-Punkte, Restzeit eines Entzugs, bezahlte Taxifahrten und ein gekauftes
## Stück Datschi. Standort, Autos, eine laufende Fahrt und die laufende Mission sind nicht dabei, die beginnen von vorn.
## Gespeichert wird von selbst, sobald sich einer der Werte ändert, dazu beim Beenden. Ohne open() liest und schreibt er nichts.
## Nur im Hauptthread benutzen. Abnahmekriterien: production/epics/datschiburg/story-005-spielstand.md
##
## var savegame := Savegame.new()
## savegame.main = self
## add_child(savegame)            # nach taxi, missions und licence: Er sieht ihre Änderungen noch im selben Takt
## savegame.open(Savegame.PATH)

const PATH := "user://spielstand.json"
const VERSION := 1   # read() nimmt nur genau diese: Wer das Format ändert, zählt hoch und rechnet dort ältere Stände um
const TICK := 10.0   # während eines Entzugs kommt die Restzeit alle so viele Sekunden in die Datei
## Höchstwerte, darüber oder unter null ist der Stand kaputt
const MOST := {missions = 3, money = 1e12, points = Licence.LIMIT, banned = Licence.BAN, rides = 1e12}

var main: Node            # main.gd
var path := ""            # diese Datei wird gelesen und geschrieben, leer heißt keine
var restart := _restart   # so beginnt „Neues Spiel“ von vorn, die Prüfung setzt hier ihren Zähler ein
var _written := {}        # so steht es in der Datei

## Nur ein gewöhnlicher Start benutzt den echten Spielstand: nicht --test und --fotos, auch kein Skript mit --script, das die
## Spielszene lädt. main_scene sagt, ob sie als Hauptszene läuft.
## Savegame.normal_start(OS.get_cmdline_args(), OS.get_cmdline_user_args(), get_tree().current_scene == self)
static func normal_start(engine_args: PackedStringArray, user_args: PackedStringArray, main_scene: bool) -> bool:
	return main_scene and not ("--test" in user_args or "--fotos" in user_args or "--script" in engine_args or "-s" in engine_args)

## Den Stand aus file ins Spiel holen und ab jetzt dorthin speichern. Einmal je Start, gleich nach dem Aufbau: Personen und
## Dinge der Missionen stellt missions.gd erst hin, wenn die Stadt steht
## savegame.open(Savegame.PATH)
func open(file: String) -> void:
	path = file
	var from := file if FileAccess.file_exists(file) else file + ".tmp"  # dort liegt er, wenn es beim Umbenennen abstürzte
	var found := FileAccess.file_exists(from)
	var state := read(from) if found else {}
	if not state.is_empty():
		_apply(state)
		if from != file:
			DirAccess.rename_absolute(from, file)  # nicht mit write(): Das leert zuerst diese einzige Kopie
	elif found:
		push_warning("Der Spielstand %s ist beschädigt, das Spiel beginnt neu. Die Datei bleibt als Kopie liegen." % from)
		if not _keep(from, "beschaedigt"):
			path = ""  # lieber gar nicht speichern als die alte Datei überschreiben
	_written = _state()
	if found and state.is_empty():
		write()

## Der Inhalt einer Spielstanddatei, leer, wenn er nicht zu gebrauchen ist
## var cents: int = Savegame.read(Savegame.PATH).get("money", 0)
static func read(file: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file)) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	var version: Variant = data.get("version")
	if not (version is float or version is int) or version != VERSION or not data.get("datschi") is bool:
		return {}
	for field: String in MOST:
		var value: Variant = data.get(field)
		if not (value is float or value is int) or not (value >= 0 and value <= MOST[field]):
			return {}
	return data

## Jetzt speichern. Erst daneben schreiben, dann umbenennen: So hinterlässt ein Absturz keine halbe Datei. Dazwischen
## nachlesen, denn ist die Platte voll, meldet Godot beim Schreiben nichts
## savegame.write()
func write() -> void:
	if path.is_empty():
		return
	_written = _state()  # auch wenn es schiefgeht: Der nächste Versuch kommt mit der nächsten Änderung
	var text := JSON.stringify(_written, "\t")
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()
	if file == null or FileAccess.get_file_as_string(path + ".tmp") != text or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		push_warning("Der Spielstand ließ sich nicht speichern: %s" % path)

## „Neues Spiel“: den Stand als Kopie aufheben und frisch starten. Falsch, wenn er sich nicht aufheben ließ, dann bleibt alles
## if not savegame.start_over(): print("nichts passiert")
func start_over() -> bool:
	if not path.is_empty():
		write()  # die Kopie bekommt den letzten Stand
		if FileAccess.file_exists(path) and not _keep(path, "alt"):
			return false
		DirAccess.remove_absolute(path + ".tmp")  # ein Rest davon käme beim nächsten Start als Spielstand zurück
		path = ""  # beim Beenden wird nichts mehr geschrieben
	restart.call()
	return true

func _physics_process(_delta: float) -> void:
	if path.is_empty():
		return
	var ban := _ban_left()
	if main.missions.done != _written.missions or main.taxi.money != _written.money or main.licence.points != _written.points \
			or main.taxi.rides != _written.rides or (main.missions.snack != null) != _written.datschi \
			or (ban > 0.0) != (_written.banned > 0.0) or absf(ban - _written.banned) >= TICK:
		write()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:  # Fenster geschlossen oder Alt+F4
		write()

func _state() -> Dictionary:
	return {version = VERSION, missions = main.missions.done, money = main.taxi.money, points = main.licence.points,
		banned = _ban_left(), rides = main.taxi.rides, datschi = main.missions.snack != null}

## Ein aufgeschobener Entzug zählt schon voll, sonst käme man ihm durch Beenden davon. Ebenso, solange der Wagen noch bremst
func _ban_left() -> float:
	return Licence.BAN if main.licence.pending or main.licence.seizing else main.licence.banned

func _apply(state: Dictionary) -> void:
	main.taxi.money = int(state.money)
	main.taxi.rides = int(state.rides)
	main.hud.show_money(main.taxi.money)
	main.licence.points = int(state.points)
	main.licence.banned = float(state.banned)
	main.missions.restore(int(state.missions), state.datschi)

## Die Datei unter neuem Namen daneben aufheben, frühere Kopien bleiben
func _keep(file: String, why: String) -> bool:
	var stem := "%s_%s_%s" % [path.get_basename(), why, Time.get_datetime_string_from_system().replace(":", "-")]
	var copy := stem + ".json"
	var number := 2
	while FileAccess.file_exists(copy):
		copy = "%s_%d.json" % [stem, number]
		number += 1
	return DirAccess.rename_absolute(file, copy) == OK

## Beenden und neu starten. Anders als beim Neuladen der Szene bleibt so nichts in den statischen Variablen zurück.
## Laut Godot wirkt set_restart_on_exit nicht, wenn das Spiel aus dem Editor gestartet wurde: Dann schließt es sich nur
func _restart() -> void:
	var args := OS.get_cmdline_args()
	if OS.has_feature("editor"):  # aus dem Quelltext gestartet: --path und andere Schalter der Engine stehen nicht in args
		args = PackedStringArray(["--path", ProjectSettings.globalize_path("res://")]) + args
	if not OS.get_cmdline_user_args().is_empty():
		args = args + PackedStringArray(["--"]) + OS.get_cmdline_user_args()
	OS.set_restart_on_exit(true, args)
	get_tree().quit()
