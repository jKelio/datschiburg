class_name Signals
extends Node3D
## Die Ampeln: Jede Anlage aus ampeln.json schaltet für sich. Grün bekommt, wer am längsten wartet, Phasen, auf die niemand
## wartet, entfallen. Fußgänger bekommen es nur, wenn jemand am Bordstein steht. Kommt eine Straßenbahn, wird rechtzeitig
## alles rot, was ihr Gleis kreuzt. Sie selbst hält nicht an der Ampel.

enum {RED, READY, GREEN, AMBER}  # READY ist Rot-Gelb

const BEAT := 6           # so viele Takte liegen zwischen zwei Blicken der Steuerung
const SHORT := 8.0        # so lange hat eine Phase mindestens Grün
const MOST := 22.0        # und so lange höchstens, wenn noch jemand wartet
const BRISK := 15.0       # dasselbe bei drei Phasen
const STROLL := 7.0       # so lange haben Fußgänger Grün
const HURRY := 5.0        # kürzer ist kein Grün
const AHEAD := 20.0       # so früh weiß die Ampel von einer Bahn, die hinter den Autos kommt
const BESIDE := 10.0      # so weit nach der gemeinsamen Spur kreuzt eine Bahn niemanden, der hinter ihr fährt
const TAIL := Tram.LENGTH + 2.0 * Tram.NOSE  # so lang ist eine Bahn
const LATE := 4.0         # nach so vielen Sekunden bekommen Fußgänger in dieser Phase kein Grün mehr, wenn andere warten
const PATIENT := 45.0     # wer so lange wartet, kommt schneller an die Reihe
const SHOW := [0.0, 1.0, 0.0, 3.0]  # Dauer von Rot-Gelb und Gelb
const CLEAR := 2.0        # danach ist noch alles rot
const CHANGE: float = SHOW[AMBER] + CLEAR  # so lange dauert ein Wechsel der Phase
const SOONER := 6.0       # könnten die anderen so viel früher fahren, dann wechselt eine Phase noch vor ihrem Grün
const LONGER := 20.0      # ebenso, wenn sie genauso bald könnten und so viel länger warten
const WALKING := 1.2      # mit diesem Tempo räumen Fußgänger die Fahrbahn, in m/s
const GONE := 1.5         # kam so lange niemand mehr, ist die Zufahrt leer
const WIDE := 3.4         # halbe Breite, auf der man einen Überweg betritt
const BARELY := 2.0       # wer bei Rot noch nicht weiter auf der Fahrbahn ist, tritt zurück
const LATEST := 2.5       # so lange nach dem Ende von Grün kann man eben erst losgegangen sein
const CELL := 14.0        # so weit ist es höchstens von der Mitte eines Überwegs bis zum Bordstein
const REACH := 300.0      # weiter weg vom Spieler fährt niemand, dort ruhen die Anlagen

class Group:
	var plant: Plant
	var against: Array[Group] = []
	var halts := []          # [[Fahrspur, Meter], ...], leer bei einem Überweg
	var waits := []          # [[Bogen, Meter], ...], dort lassen Linksabbieger den Gegenverkehr durch
	var a := Vector2.INF     # Bordsteine eines Überwegs (x, z)
	var b := Vector2.INF
	var rails := PackedVector2Array()  # hier kreuzt eine Straßenbahn
	var shared := Vector2.INF  # bis hierher fährt sie auf derselben Spur und wartet hinter den Autos
	var masts := []
	var state := RED
	var since := 60.0        # so lange schon
	var clearing := CLEAR    # so lange nach dem Ende von Grün und Gelb bleiben die anderen noch gesperrt
	var quiet := 60.0        # so lange kam niemand mehr
	var asked := 0.0         # so lange wartet schon jemand
	var free := 0.0          # so lange steht dem Grün schon nichts mehr im Weg
	var trams := PackedVector2Array()  # von wann bis wann kreuzende Bahnen diese Gruppe sperren, in Sekunden ab jetzt
	var tram := false        # deswegen darf sie jetzt nicht Grün haben
	var shut := 0.0          # und zwar noch so lange
	var open := INF          # danach ist so lange keine Bahn unterwegs
	var pushed := false      # gleich kommt hier eine Bahn mit

	func is_walk() -> bool:
		return a != Vector2.INF

	## So viele Meter hinter dem Bordstein ist jemand, der in Richtung way hinüberwill
	func depth(at: Vector2, way: Vector2) -> float:
		var over := (b - a).normalized()
		return (at - a).dot(over) if way.dot(over) > 0.0 else (b - at).dot(over)

	## Wartet hier jemand? Ein langer Überweg hält alle anderen lange auf, dort sammeln sich die Leute erst.
	func is_due() -> bool:
		return asked > (maxf(0.0, 2.0 * (clearing - 10.0)) if is_walk() else 0.0)

	## Sperrt eine Bahn diese Gruppe länger, als der Wechsel ohnehin dauert?
	func is_shut() -> bool:
		return tram and shut > CHANGE

	## So lange dauert es noch, bis alle geräumt haben, denen sie in die Quere kommt
	func delay() -> float:
		return against.reduce(func(most, o): return maxf(most, o.left()), 0.0)

	## So lange dauert es noch, bis die anderen fahren dürfen, wenn es hier jetzt Rot wird
	func left() -> float:
		match state:
			RED:
				return clearing - since
			AMBER:
				return clearing + SHOW[AMBER] - since
		return clearing + (maxf(STROLL - since, 0.0) if is_walk() else SHOW[AMBER])

	## Sind alle rot, denen sie in die Quere kommt, und haben geräumt? Autos dürfen schon um early früher Rot-Gelb haben.
	func is_clear(early := 0.0) -> bool:
		return against.all(func(o): return o.state == RED and o.since + early >= o.clearing)

	func turn(to: int) -> void:
		state = to
		since = 0.0
		plant.changed = true

class Plant:
	var at := Vector2.ZERO
	var groups: Array[Group] = []
	var phases := []       # je Phase die Gruppen, die Grün haben
	var phase := 0
	var next := -1         # diese kommt gleich, die Fußgänger räumen schon
	var time := 0.0        # so lange hatte die Phase schon Grün
	var limit := MOST      # so lange darf sie es haben, wenn andere warten
	var changed := true    # Lampen neu stellen

static var hero_waits := false  # der Spieler steht vor Rot, im Auto vor der Haltlinie oder zu Fuß am Bordstein
static var plants: Array[Plant] = []
static var _walks := {}    # Feld -> Überwege, deren Mitte darin liegt

var _ways := {}  # Strecke einer Bahn -> [[Meter, Gruppe, ob sie dort auf derselben Spur fährt], ...]
var _awake: Array[Plant] = []
var _beat := 0
var _lamps := SignalLamps.new()

static func prepare() -> void:
	if not plants.is_empty():
		return
	for row: Dictionary in (load("res://assets/stadt/ampeln.json") as JSON).data:
		var plant := Plant.new()
		plant.at = Vector2(row.ort[0], -row.ort[1])
		for entry: Dictionary in row.gruppen:
			var g := Group.new()
			g.plant = plant
			g.masts = entry.masten
			for p: Array in entry.gleise:
				g.rails.append(Vector2(p[0], -p[1]))
			if entry.has("halte"):
				g.halts = entry.halte
				g.waits = entry.warten
				if entry.mit:
					g.shared = Vector2(entry.mit[0], -entry.mit[1])
			else:
				g.a = Vector2(entry.von[0], -entry.von[1])
				g.b = Vector2(entry.nach[0], -entry.nach[1])
				g.clearing = maxf(CLEAR, g.a.distance_to(g.b) / WALKING)
				_walks.get_or_add(Vector2i(((g.a + g.b) / 2.0 / CELL).floor()), []).append(g)
			plant.groups.append(g)
		for i in plant.groups.size():
			plant.groups[i].against.assign(row.gruppen[i].gegen.map(func(k): return plant.groups[k]))
		plant.phases = row.phasen.map(func(phase): return phase.map(func(k): return plant.groups[k]))
		plants.append(plant)

## Standorte aller Masten: [Modell, Ost, Nord, Blickrichtung in Grad, Streckung], wie bei den anderen Möbeln
static func masts() -> Array:
	prepare()
	var all := []
	for plant in plants:
		for g in plant.groups:
			for mast: Array in g.masts:
				all.append(mast + [1.0])
	return all

func _ready() -> void:
	add_child(_lamps)
	_lamps.setup()

func _physics_process(delta: float) -> void:
	_beat += 1
	if _beat % BEAT == 0:
		var at := Crowd.flat(Passerby.viewer)
		_awake = plants.filter(func(plant): return plant.at.distance_squared_to(at) < REACH * REACH)
		_watch_trams(at)
		_note_player(at)
	for i in range(_beat % BEAT, _awake.size(), BEAT):  # reihum, damit nicht alles in einen Takt fällt
		_step(_awake[i], delta * BEAT)
		if _awake[i].changed:
			_awake[i].changed = false
			_lamps.show_plant(_awake[i])

# ---------------------------------------------------------------- Schaltung

func _step(plant: Plant, delta: float) -> void:
	for g in plant.groups:
		g.since += delta
		g.quiet += delta
		g.asked = 0.0 if g.state == GREEN or g.quiet > GONE and not g.pushed else g.asked + delta
		if g.is_walk():
			g.free = 0.0 if g.tram or not g.is_clear() else g.free + delta
	var now: Array = plant.phases[plant.phase]
	var going := _going(now)
	if going.any(func(g): return g.state == GREEN) or not now.any(func(g): return g.is_due() and not g.tram):
		plant.time += delta
	var next := _longest(plant, now)
	if _is_over(plant, now, going, next):
		plant.phase = maxi(next, 0)
		plant.next = -1
		plant.time = 0.0
		now = plant.phases[plant.phase]
	var wanted := plant.groups.any(func(g): return g.asked > 0.0 and g not in now)
	for g in plant.groups:
		var go: bool = g in now
		if g.is_walk() and g.against:
			if plant.next >= 0 and g not in plant.phases[plant.next]:
				go = false
			elif g.state == RED and wanted and g.free > LATE and plant.time > maxf(LATE, plant.limit - STROLL - g.clearing + CHANGE):
				go = false  # so spät hielte es die anderen auf
			go = go or g.against.all(func(o): return o.shut > g.clearing + (STROLL if g.state == RED else 0.0))  # die Autos stehen ohnehin wegen einer Bahn
			go = go and g.quiet < GONE or g.since < STROLL if g.state == GREEN else go and g.is_due()
		_switch(g, go and not g.tram)

## Um wen es in dieser Phase geht: die Autos. Hält gerade eine Bahn alle auf oder gibt es keine, dann um die Fußgänger.
static func _going(now: Array) -> Array:
	var free := now.filter(func(g): return not g.is_shut())
	var cars := free.filter(func(g): return not g.is_walk())
	return cars if cars else free.filter(func(g): return g.against and (g.asked > 0.0 or g.state == GREEN))

## Ist es Zeit für eine andere Phase? Wer keine Autos mehr hat, gibt früher ab. Fußgänger bekommen ihr Rot so früh, dass
## ihre Räumzeit nicht alle aufhält.
func _is_over(plant: Plant, now: Array, going: Array, next: int) -> bool:
	plant.next = -1
	var busy := going.any(func(g): return g.quiet < GONE)
	if next < 0 and (plant.phase == 0 or now.any(func(g): return g.quiet < GONE and not g.is_walk())):
		return false
	if now.any(func(g): return g.pushed) and plant.time < 2.0 * MOST:
		return false  # hier kommt gleich eine Bahn hinter den Autos
	var after: Array = plant.phases[maxi(next, 0)]
	var rest := 0.0
	for g: Group in now:
		if g.is_walk() and g not in after:
			rest = maxf(rest, g.left() - CHANGE)
	if after.any(func(g): return g.pushed and g not in now):  # dort braucht eine Bahn freie Fahrt
		plant.next = maxi(next, 0)
		return rest <= 0.0
	if going.is_empty():
		return true  # eine Bahn sperrt hier alles
	if going[0].is_walk():
		return plant.time >= STROLL
	if going.all(func(g): return g.state == RED):  # etwa nach einer Bahn, oder ein langer Überweg räumt noch
		var sooner := _soonest(going) - _soonest(after)
		if sooner > SOONER or sooner > -2.0 and _longest_wait(after) > _longest_wait(going) + LONGER:
			return true
	var urgent := after.any(func(g): return g.asked > PATIENT and g not in now and not g.is_walk())
	plant.limit = SHORT if urgent or not busy else MOST if plant.phases.size() < 3 else BRISK
	if going.any(func(g): return g.asked > 0.0 and not urgent or g.state != RED and g.since < HURRY):
		return false  # wer an der Reihe ist, bekommt sein Grün
	if plant.time + rest < plant.limit:
		return false
	plant.next = maxi(next, 0)
	return rest <= 0.0

## So lange dauert es, bis hier das erste wartende Auto fahren kann, INF, wenn keines wartet
static func _soonest(groups: Array) -> float:
	var cars := groups.filter(func(g): return not g.is_walk() and g.asked > 0.0 and not g.is_shut())
	return cars.reduce(func(least, g): return minf(least, g.delay()), INF)

static func _longest_wait(groups: Array) -> float:
	return groups.reduce(func(most, g): return most if g.is_walk() or g.is_shut() else maxf(most, g.asked), 0.0)

## Die Phase, auf die jemand am längsten wartet, -1, wenn niemand wartet. Autos zählen doppelt, sie sind mehrere. Wer vor
## der nächsten Bahn nicht mehr hinüberkäme, wartet besser gleich, bis sie vorbei ist.
static func _longest(plant: Plant, now: Array) -> int:
	var held := now.any(func(g): return not g.is_walk() and g.asked > 0.0)  # sie kommen als Nächste, sobald die Bahn weg ist
	var best := -1
	var most := 0.0
	for i in plant.phases.size():
		if i == plant.phase:
			continue
		var worth := 0.0
		for g: Group in plant.phases[i]:
			if g.is_shut() or g in now or not g.is_due():
				continue
			if g.open < INF and g.open < HURRY + g.delay():
				continue
			if not g.is_walk():
				worth = maxf(worth, 2.0 * g.asked + (200.0 if g.pushed else 0.0)) + 0.01
			elif not held or g.asked > PATIENT:
				worth = maxf(worth, g.asked) + 0.01
		if worth > most:
			most = worth
			best = i
	return best

## go: Soll diese Gruppe Grün haben? Bis dahin müssen alle rot sein, denen sie in die Quere kommt, und geräumt haben.
static func _switch(g: Group, go: bool) -> void:
	match g.state:
		GREEN:
			if not go and (g.since >= HURRY or g.tram):
				g.turn(RED if g.is_walk() else AMBER)
		AMBER:
			if g.since >= SHOW[AMBER]:
				g.turn(RED)
		READY:
			if g.since >= SHOW[READY]:
				g.turn(GREEN if go else RED)
		RED:
			if go and g.is_clear(0.0 if g.is_walk() else SHOW[READY]):
				g.turn(GREEN if g.is_walk() else READY)

# ---------------------------------------------------------------- Wer kommt?

## Wo die Strecken der Bahnen Zufahrten und Überwege kreuzen
func _way(t: Tram) -> Array:
	var key := [t.curve.point_count, t.curve.get_point_position(0), t.curve.get_point_position(t.curve.point_count - 1)]
	if not _ways.has(key):
		var found := []
		for plant in plants:
			for g in plant.groups:
				for p in g.rails:
					_note(t.curve, p, g, false, found)
				if g.shared != Vector2.INF:
					_note(t.curve, g.shared, g, true, found)
		found.sort_custom(func(x, y): return x[0] < y[0])
		_ways[key] = found
	return _ways[key]

static func _note(curve: Curve3D, at: Vector2, g: Group, along: bool, found: Array) -> void:
	var p := Vector3(at.x, 0.0, at.y)
	var s := curve.get_closest_offset(p)
	if curve.sample_baked(s).distance_to(p) > 1.0:
		return
	if along:  # nur wer in dieselbe Richtung fährt
		var way := Crowd.flat(curve.sample_baked(s + 1.0) - curve.sample_baked(s - 1.0))
		var lane := Traffic.lanes[g.halts[0][0]]
		var k := clampi(int(g.halts[0][1] / lane.step), 0, lane.points.size() - 2)
		if way.dot(lane.points[k + 1] - lane.points[k]) < 0.0:
			return
	found.append([s, g, along])

func _watch_trams(at: Vector2) -> void:
	for plant in _awake:
		for g in plant.groups:
			g.trams.clear()
			g.pushed = false
	for t in Crowd.trams:
		if t.is_stuck() or not t.is_near(at, REACH + 160.0):
			continue  # sie wartet auf etwas anderes, dann soll wenigstens der übrige Verkehr weiterkommen
		var near := _way(t).filter(func(spot): return spot[0] > t.offset - TAIL + Tram.NOSE and spot[0] < t.offset + 130.0)
		var with := {}  # Zufahrten, auf denen sie selbst fährt -> bis hierher: Die Autos davor sind vor ihr über die Kreuzung
		for spot: Array in near:
			if spot[2]:
				with[spot[1]] = spot[0]
				var time := t.time_to(spot[0])
				spot[1].pushed = spot[1].pushed or time > 0.0 and time < AHEAD
		for spot: Array in near:
			var g: Group = spot[1]
			var until: float = with.get(g, -INF)
			if t.time_to(until) <= 0.0 and spot[0] > until + BESIDE:
				var lead: float = minf(g.clearing, 10.0) if g.is_walk() else CHANGE
				g.trams.append(Vector2(t.time_to(spot[0]) - lead - 1.5, t.time_to(spot[0] + TAIL) - 1.5))  # bis jemand losgefahren ist, ist sie weiter
	for plant in _awake:
		for g in plant.groups:
			block(g)

## Bahnen, die kurz hintereinander kommen, sperren eine Gruppe am Stück. Wer schon Grün hat, behält es bis zuletzt.
static func block(g: Group) -> void:
	g.shut = 0.0
	g.open = INF
	var soon := INF
	g.trams.sort()
	for span in g.trams:
		if span.y <= 0.0:
			continue  # schon vorbei
		if span.x > g.shut + HURRY:
			g.open = span.x - g.shut
			break
		soon = minf(soon, span.x)
		g.shut = maxf(g.shut, span.y)
	g.tram = g.shut > 0.0 and (g.state == RED or soon <= 0.0)

## Auch der Spieler wird bemerkt, im Auto vor der Haltlinie und zu Fuß am Bordstein
func _note_player(at: Vector2) -> void:
	hero_waits = false
	for plant in _awake:
		if plant.at.distance_squared_to(at) > 6400.0:
			continue
		for g in plant.groups:
			var there := g.is_walk() and Traffic.hero == null and minf(g.a.distance_to(at), g.b.distance_to(at)) < 2.2
			if Traffic.hero:
				var ahead := Crowd.flat(-Traffic.hero.global_basis.z)
				for halt: Array in g.halts:
					var lane := Traffic.lanes[halt[0]]
					var k := clampi(int(halt[1] / lane.step), 0, lane.points.size() - 2)
					var to := lane.points[k] - at
					there = there or to.length_squared() < 700.0 and to.dot(ahead) > -2.0 and (lane.points[k + 1] - lane.points[k]).normalized().dot(ahead) > 0.6
			if there:
				g.quiet = 0.0
				hero_waits = hero_waits or g.state != GREEN

# ---------------------------------------------------------------- Zu Fuß

static func walks_near(at: Vector2) -> Array[Group]:
	var found: Array[Group] = []
	var cell := Vector2i((at / CELL).floor())
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			found.append_array(_walks.get(Vector2i(x, y), []))
	return found

## Der Überweg, den man mit den nächsten Schritten in Richtung way betritt, falls er gerade nicht Grün hat. So viele
## Meter vor dem Bordstein bleibt man stehen. Auch wer erst ein paar Schritte weit ist, soll bei Rot nicht hinüber.
static func barrier(at: Vector2, way: Vector2, before: float) -> Group:
	for g in walks_near(at):
		if g.state == GREEN:
			continue
		var over := (g.b - g.a).normalized()
		if absf((at - g.a).cross(over)) > WIDE or absf(way.dot(over)) < 0.45:
			continue
		var deep := g.depth(at, way)
		if deep > -before and deep < (BARELY if g.state == RED and g.since > LATEST else 0.2):
			return g
	return null

## Der Überweg, auf dessen Fahrbahn dieser Punkt liegt
static func walk_at(at: Vector2) -> Group:
	for g in walks_near(at):
		var over := g.b - g.a
		var along := (at - g.a).dot(over.normalized())
		if along > 0.0 and along < over.length() and absf((at - g.a).cross(over.normalized())) < WIDE:
			return g
	return null

## Der Überweg, auf dem dieses Stück eines Fußwegs liegt
static func walk_along(from: Vector2, to: Vector2) -> Group:
	var way := (to - from).normalized()
	for g in walks_near((from + to) / 2.0) if from.distance_to(to) < CELL else walks_near(from) + walks_near(to):
		var over := (g.b - g.a).normalized()
		var s := (from - g.a).dot(over)
		var e := (to - g.a).dot(over)
		var first := maxf(minf(s, e), 0.0)
		var last := minf(maxf(s, e), g.a.distance_to(g.b))
		if absf(way.dot(over)) > 0.7 and last - first > 1.0 and absf((from.lerp(to, inverse_lerp(s, e, (first + last) / 2.0)) - g.a).cross(over)) < 2.5:
			return g
	return null
