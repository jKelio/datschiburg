class_name Licence
extends Node
## Führerschein: Punkte für rote Ampeln und Unfälle, Entzug bei acht, Rückkauf, Verfall nach sauberem Fahren. Meldet auch
## grobes Fahren, danach richten sich Trinkgeld und Fahrgast (taxi.gd).
## Abnahmekriterien: production/epics/datschiburg/story-004-fuehrerschein-punkte.md

## So grob ist man gefahren: "rot", "unfall" oder "bremsen"
signal offence(kind: String)

const LIMIT := 8             # bei so vielen Punkten ist der Führerschein weg
const COST := 2              # Punkte je Verstoß
const BAN := 180.0           # so lange darf man dann nicht ans Steuer (s)
const CLEAN := 300.0         # so lange am Steuer ohne Verstoß, dann verfällt ein Punkt (s)
const PRICE := 300           # dafür bekommt man ihn sofort zurück (Cent)
const IMPACT := 2.75         # so schnell muss man auf ein Hindernis treffen, damit es ein Unfall ist (m/s, knapp 10 km/h)
const WALL := 0.5            # was flacher liegt, ist eine Rampe oder ein Fußboden und kein Hindernis (Höhe der Flächennormale)
const CONTACTS := 16         # so viele Berührungen des Wagens meldet die Physik je Takt
const AFTERMATH := 3.0       # so lange nach dem letzten Stoß gehört alles zum selben Unfall (s)
const FAST := 16.7           # aus mehr als 60 km/h voll gebremst ist grob (m/s)
const SHED := 5.0            # wenn dabei mindestens so viel Tempo verloren geht (m/s)
const OVERLAP := 2.5         # so nah an der Mitte einer Fahrspur ist man wenigstens mit einem Rad auf ihr (m)
const LEVEL := 5.0           # so weit versetzt liegen die Haltlinien benachbarter Spuren höchstens (m)
const PAINT := 0.3           # so weit hinter dem Haltepunkt der Spur liegt die Mitte der gemalten Linie (m)
const CREEP := 0.5           # langsamer zählt die Linie noch nicht, erst wenn man wieder schneller wird (m/s)
const AGAIN := 60.0          # erst so weit weg von einer Anlage zählt sie noch einmal (m)
const REASONS := {rot = "bei Rot über die Haltlinie", unfall = "Unfall"}

var main: Node               # main.gd
var points := 0
var banned := 0.0            # so lange ist der Führerschein noch weg (s)
var pending := false         # acht Punkte während einer Mission: Der Entzug kommt danach
var seizing := false         # der Wagen bremst bis zum Stand, dann steigt man aus
var clean := 0.0             # so lange ging es am Steuer ohne Verstoß
var _car: Car                # dieses Auto fährt man gerade
var _axle := Vector2.INF     # hier war seine Vorderachse zuletzt
var _crash := 0.0            # so lange läuft der letzte Unfall noch
var _braked_from := -1.0     # Tempo zu Beginn der Bremsung, -1 ohne, INF, wenn sie schon gemeldet ist
var _ran: Signals.Plant      # diese Anlage hat gerade gezählt

## Darf man nicht ans Steuer?
func is_revoked() -> bool:
	return seizing or banned > 0.0

## Was man ohne Führerschein an einem Auto liest
func hint() -> String:
	if main.taxi.money < PRICE:
		return "Ohne Führerschein darfst du nicht ans Steuer. Zurückkaufen kostet %s" % Hud.euro(PRICE)
	return "[E] Führerschein zurückkaufen, %s" % Hud.euro(PRICE)

func buy_back() -> void:
	if main.taxi.money < PRICE:
		return
	main.taxi.money -= PRICE
	main.hud.show_money(main.taxi.money)
	_give_back()

## Läuft eine Mission, die man nicht ohne Auto zu Ende bringt? Nach der Prüfung ist Schluss, sobald die Prüferin
## ausgestiegen ist, die Bäckerin wartet dann, bis man wieder fahren darf. Eine misslungene läuft nicht mehr, sonst käme
## man mit acht Punkten davon, solange man sie nicht wiederholt
func in_mission() -> bool:
	var step: Missions.Step = main.missions.step
	if step == Missions.Step.BAKER_WAIT:
		return main.taxi.state != Taxi.State.FREE
	return step not in [Missions.Step.EXAM_WAIT, Missions.Step.STATION_WAIT, Missions.Step.FAILED, Missions.Step.DONE]

## Eine misslungene Mission beginnt neu: Dafür darf man noch einmal ans Steuer, der Entzug beginnt danach von vorn
func defer() -> void:
	if not is_revoked():
		return
	if _car:
		_car.seized = false
	seizing = false
	banned = 0.0
	pending = true
	main.hud.report("Für die Mission darfst du ans Steuer, danach ist der Führerschein weg.")

## Alles wie zu Spielbeginn
func reset() -> void:
	_watch(null)
	points = 0
	banned = 0.0
	pending = false
	seizing = false
	clean = 0.0
	_crash = 0.0
	_ran = null

func _physics_process(delta: float) -> void:
	var car: Car = main.car
	if car != _car:
		_watch(car)
	_crash = maxf(0.0, _crash - delta)
	if car:
		_see_crash(car)
		_see_red(car)
		_see_braking(car)
	if banned > 0.0:
		banned = maxf(0.0, banned - delta)
		if banned == 0.0:
			_give_back()
	elif seizing:
		_halt(car)
	elif pending and not in_mission():
		_revoke()
	elif car and points > 0 and not pending:
		clean += delta
		if clean >= CLEAN:
			clean = 0.0
			points -= 1
			main.hud.report("Sauber gefahren: Ein Punkt ist verfallen.")
	main.hud.show_licence(points, banned, car != null)

## Man ist ein- oder ausgestiegen
func _watch(car: Car) -> void:
	if _car:
		_car.max_contacts_reported = 0
		_car.seized = false
	_car = car
	_axle = Vector2.INF
	_braked_from = -1.0
	if car:
		car.max_contacts_reported = CONTACTS

## Ein Unfall ist, wenn der eigene Wagen etwas rammt. Das verrät nur die Berührung: Am Tempo allein sieht ein Aufprall
## genauso aus wie eine scharfe Kurve oder eine Bodenwelle. Der Boden zählt nie, auch nicht die unsichtbare Grenze der Karte.
## Wer gerammt wird, bekommt nichts, auch wenn ihn das noch gegen eine Wand schiebt
func _see_crash(car: Car) -> void:
	var state := PhysicsServer3D.body_get_direct_state(car.get_rid())
	var hit := false
	var guilty := false
	for i in state.get_contact_count():
		var body := state.get_contact_collider_object(i)
		var normal := state.get_contact_local_normal(i)  # zeigt vom Hindernis zum Wagen
		if body == Terrain.body or absf(normal.y) > WALL:
			continue
		var own := -state.get_contact_local_velocity_at_position(i).dot(normal)  # wie der andere: vor dem Stoß gemessen
		var other := state.get_contact_collider_velocity_at_position(i).dot(normal)
		if own + other >= IMPACT:
			hit = true
			guilty = guilty or own >= IMPACT
	if hit:
		if guilty and _crash <= 0.0:
			_punish("unfall")
		_crash = AFTERMATH

## Die Vorderräder überfahren eine Haltlinie in Fahrtrichtung. Wer nur mit der Nase darüber hält, bekommt nichts. Es zählt
## nur, wenn alle Spuren, auf denen der Wagen dabei fährt, Rot oder Rot-Gelb haben: Wer Grün hat, bekommt nie Punkte, auch
## wenn es daneben rot ist
func _see_red(car: Car) -> void:
	var ahead := Crowd.flat(-car.global_basis.z).normalized()
	var axle: Vector2 = Crowd.flat(car.global_position) + ahead * car.spec.axles[0]
	if _ran and axle.distance_to(_ran.at) > AGAIN:
		_ran = null
	if axle.distance_to(_axle) > 3.0:  # gerade eingestiegen oder versetzt
		_axle = axle
		return
	if car.forward_speed() < CREEP:
		if (axle - _axle).dot(ahead) < 0.0:  # rückwärts
			_axle = axle
		return
	var last := _axle
	_axle = axle
	var over: Signals.Plant  # über eine ihrer roten Linien ging es in diesem Takt
	var free := false
	for plant in Signals.plants:
		if plant.at.distance_squared_to(axle) > 6400.0:
			continue
		for g in plant.groups:
			for halt: Array in g.halts:
				var lane := Traffic.lanes[halt[0]]
				var k := clampi(int(halt[1] / lane.step), 0, lane.points.size() - 2)
				var way := (lane.points[k + 1] - lane.points[k]).normalized()
				var line: Vector2 = lane.points[k] + way * (float(halt[1]) - k * lane.step + PAINT)
				var along := (axle - line).dot(way)
				if way.dot(ahead) < 0.7 or absf(way.cross(axle - line)) > OVERLAP or absf(along) > LEVEL:
					continue
				if g.state != Signals.RED and g.state != Signals.READY:
					free = true
				elif along >= 0.0 and (last - line).dot(way) < 0.0:
					over = plant
	if over and not free and over != _ran:
		_ran = over
		_punish("rot")

## Mit der Tastatur bremst man immer voll. Grob ist das erst aus hohem Tempo, aus Stadttempo anzuhalten kostet nichts
func _see_braking(car: Car) -> void:
	if not car.braking or _crash > 0.0 or seizing:
		_braked_from = -1.0
	elif _braked_from < 0.0:
		_braked_from = car.forward_speed()
	elif _braked_from > FAST and _braked_from != INF and _braked_from - car.forward_speed() > SHED:
		_braked_from = INF  # gemeldet, bis man die Bremse loslässt
		offence.emit("bremsen")

## Wird der Verstoß gesehen? Bis es Streifen gibt, immer. Die Aufgabe „Verfolger und Polizeistreife“ ändert nur diese Stelle
func _is_seen() -> bool:
	return true

## Der Fahrgast merkt es in jedem Fall, aber zuletzt: Kostet es den Führerschein, muss er ohnehin aussteigen und isst nicht
## vorher noch den Datschi auf
func _punish(kind: String) -> void:
	_add_points(kind)
	offence.emit(kind)

func _add_points(kind: String) -> void:
	var added := mini(COST, LIMIT - points)
	if not _is_seen() or banned > 0.0 or added <= 0:
		return
	clean = 0.0
	points += added
	var text := "+%d Punkte: %s" % [added, REASONS[kind]]
	var full := points == LIMIT and not pending and not seizing
	if full and in_mission():
		pending = true
		text += ". Nach der Mission ist der Führerschein weg."
	elif full:
		text += ". Der Führerschein ist weg!"
		_revoke()
	main.hud.report(text)

## Wer gerade fährt, dessen Wagen bremst, und ein gewöhnlicher Fahrgast steigt mit aus
func _revoke() -> void:
	pending = false
	main.taxi.quit_ride("„Ohne Führerschein? Dann steig ich auch aus.“")
	if main.car:
		seizing = true
		main.car.seized = true
	else:
		_ban()

func _halt(car: Car) -> void:
	if car and car.linear_velocity.length() < 0.3:
		main.toggle_car()
	if main.car == null:
		seizing = false
		_ban()

func _ban() -> void:
	banned = BAN
	main.hud.report("Drei Minuten lang geht es nur zu Fuß weiter.")

func _give_back() -> void:
	banned = 0.0
	points = 0
	main.hud.report("Du hast deinen Führerschein wieder, die Punkte sind gelöscht.")
