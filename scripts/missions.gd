class_name Missions
extends Node
## Die ersten drei Missionen aus „Zwetschgenzeit“. Prüferin und Bäckerin steigen über taxi.gd ein und aus, Marktfrau,
## Mann von der Bahn und die Schläger sind Passanten mit festem Aussehen. Nichts wird markiert, Wege beschreiben die Leute
## nur mit Worten.
## Spielplan: design/game-brief.md, Abnahme: production/epics/datschiburg/story-003-erste-missionen.md

enum Step {
	EXAM_WAIT,     # Mission 1 beginnt beim ersten Halten mit dem Taxi
	EXAM,          # die Prüferin sitzt im Wagen und nennt ihre Ziele
	BAKER_WAIT,    # bestanden, die Bäckerin steigt ein
	TO_MARKET,     # Mission 2: mit der Bäckerin zum Stadtmarkt
	ASK,           # die Marktfrau ansprechen
	TO_BAKERY,     # die Bäckerin heimfahren, dort gibt es den Datschi
	FETCH,         # das Stück bei ihr holen
	BRING,         # und der Marktfrau bringen
	STATION_WAIT,  # frei fahren, Mission 3 beginnt am Hauptbahnhof
	TRAIN,         # auf dem Bahnsteig auf die Ladung warten
	LOAD,          # die Kiste zum Wagen tragen
	DRIVE,         # die Zeit läuft
	ARRIVED,       # rechtzeitig da, die Bäckerin kommt an den Wagen
	FAILED,        # misslungen, neu am Hauptbahnhof
	DONE,          # alle drei geschafft
}
## Welcher Schritt auf welchen folgen darf
const NEXT := {Step.EXAM_WAIT: [Step.EXAM], Step.EXAM: [Step.BAKER_WAIT], Step.BAKER_WAIT: [Step.TO_MARKET], Step.TO_MARKET: [Step.ASK],
	Step.ASK: [Step.TO_BAKERY], Step.TO_BAKERY: [Step.FETCH], Step.FETCH: [Step.BRING], Step.BRING: [Step.STATION_WAIT],
	Step.STATION_WAIT: [Step.TRAIN], Step.TRAIN: [Step.LOAD], Step.LOAD: [Step.DRIVE], Step.DRIVE: [Step.FAILED, Step.ARRIVED],
	Step.ARRIVED: [Step.DRIVE, Step.DONE], Step.FAILED: [Step.DRIVE], Step.DONE: []}

const DAYS := 7                 # so viele Tage sind es zu Beginn bis zum Friedensfest, jede geschaffte Mission kostet einen
const EXAM := ["Dom", "Zeughaus", "St. Ulrich"]  # Ziele der Prüfung, Namen aus Taxi.BUILDINGS
const MARKET := Vector2(-264, 54)   # Bauernmarkt auf dem Stadtmarkt (x, z), abseits der Fußwege
const MARKET_LOOK := Vector2(-0.86, -0.51)  # dorthin schaut die Marktfrau: nach Nordwesten zum Weg vom Ernst-Reuter-Platz
const MARKET_REACH := 80.0          # bis auf den Ernst-Reuter-Platz und die Fuggerstraße, näher führt keine Fahrspur heran
const SQUARE := "Ernst-Reuter-Platz" # wo unten rechts dieser Name steht, ist man ebenfalls am Markt
const MOVED := 3.0                  # so weit muss das Taxi gefahren sein, damit die Bäckerin am Markt wieder ein- oder aussteigt (m)
const PAY := [2000, 3000, 6000]     # das zahlen die drei Missionen (Cent)
const BAKERY := Vector2(230, -73.7) # vor dem Laden in der Barfüßerstraße, über dem im Spiel „Bäckerei“ steht (fassade.gdshader lost es je Haus aus)
const BAKERY_REACH := 16.0
const PLATFORM := -40.0             # hier wartet der Mann von der Bahn: Bahnsteig 1, Meter ab der Mitte des Bahnhofs
const STAND := Vector2(-800, 320)   # Bahnhofsvorplatz, dort steht nach einem Neustart das Taxi
const TALK := 2.5                   # so nah muss man zu Fuß an jemanden heran (m)
const GLANCE := 10.0                # wer auf einen wartet, schaut einen ab dieser Nähe an (m)
const LIMIT := 300.0                # so viel Zeit hat die Ladung (s). Autos des Verkehrs brauchen auf erlaubten Wegen 226 bis 240 s
const SAFE_BLOW := 2.5              # Stöße bis zu dieser Stärke übersteht die Ladung (m/s)
const CRUSH := 9.0                  # darüber leidet sie um so viele Prozent je m/s
const HANDOVER := 0.8               # so lange wandert etwas von Hand zu Hand (s)
const REACHES := 1.15               # so nah kommt einem, wer einem etwas gibt (m)
const HESITATE := 3.0               # so lange versucht er, so nah heranzukommen (s)
const GRAB := 0.25                  # so lange greifen die Arme danach oder sinken wieder (s)
const CARRY := Vector2(1.05, 0.40)  # so hoch und so weit vor der Körpermitte trägt man es, bei der Größe aus figur.glb (m)
const PATIENCE := 12.0              # so lange versucht jemand, an seinen Platz zu kommen (s)
const CALL := 30                    # nur alle so viele Takte nach dem Zug rufen, solange das Gleis belegt ist
const TRAIN_AHEAD := 1100.0         # so weit vor dem Bahnhof setzt der gerufene Zug ein, dort sieht ihn niemand
const PRICE := 300                  # so viel kostet ein Stück Datschi außerhalb der Missionen (Cent)
const EATS := 4.0                   # so lange isst ein Fahrgast daran (s)
const LAP := Vector3(0, 0.67, 0.06) # dort liegt es auf seinem Schoß, bei der Größe aus figur.glb (m)
const ON_STALL := Vector3(0.32, 0.93, 0.0)  # dort liegt das Stück der Marktfrau an ihrem Stand

# Die Kiste durch die Autotür. Stellen neben der Tür als (Abstand vom Blech, Meter hinter ihrer Hinterkante), Blicke in
# Vierteldrehungen: 0 nach vorn, 1 zum Wagen, 2 nach hinten
const LOADS := "[E] Kiste einladen"
const BEHIND := Vector2(0.50, 0.72)     # hier steht man, während sie auf- und zugeht
const AROUND := Vector2(1.10, 0.25)     # dorthin biegt sich der Weg um die offene Tür herum
const OPENING := Vector2(0.38, -0.27)   # in der Öffnung: Von hier stellt man die Kiste hinein oder nimmt sie heraus
const INSIDE := 0.45                    # so weit innen steht sie dann, ab dem Blech (m)
const BACKWARDS := Vector2(1.0, -0.25)  # heraus geht es rückwärts, denn drehen kann man sich mit ihr erst weiter draußen
const OUTSIDE := Vector2(1.05, 0.45)
const AT_DOOR := 1.9                    # so nah an BEHIND steht man an der Tür (m)
const CORNER := 0.75                    # mit diesem Abstand geht es um die Ecken des Wagens (m)
const WALKS := 1.4                      # so schnell geht man dabei (m/s)
const LIFT := 0.03                      # so hoch geht es dabei über die Schwelle (m)
const BENT := 1.4                       # so weit beugt man sich in den Wagen (Bogenmaß)
const GRIPS := 0.35                     # so lange greift man nach der Kiste (s)
const RISES := 0.45                     # so lange richtet man sich mit leeren Händen auf (s)
const TURNS := 4.0                      # schneller dreht sich niemand aus einer Mission, sonst schwenkt mit, was er trägt (rad/s)

const LOOKS := {
	examiner = {body = "frau2", parts = ["kopf_dutt", "oben_blazer", "unten_rock_ballerina"], skin = "c4977f", hair = "31261f", top = "2a3142", pants = "36373b", shoes = "26211f"},
	baker = {body = "frau3", parts = ["kopf_bob_kinn", "oben_bluse", "unten_stufenrock_stiefelette"], skin = "cfa891", hair = "7f664e", top = "e9e8e4", pants = "67303a", shoes = "4d3727"},
	market = {body = "frau4", parts = ["kopf_dutt", "oben_strick", "unten_langrock_stiefelette"], skin = "c4977f", hair = "a8a39c", top = "6f3a36", pants = "2c3646", shoes = "26211f"},
	porter = {body = "mann3", parts = ["kopf_scheitel", "oben_sakko", "unten_anzughose_halbschuh"], skin = "c4977f", hair = "5a534c", top = "23304a", pants = "23304a", shoes = "241c19", tie = "7a2230"},
}
const THUGS := [  # die Schläger der Backkette, alle in Dunkel
	{body = "mann1", parts = ["kopf_kurz_muetze", "oben_jacke", "unten_jeans_turnschuh"], skin = "c4977f", hair = "2a211c", top = "1e1f23", pants = "24262b", shoes = "26272b", hat = "1e1f23"},
	{body = "mann2", parts = ["kopf_stoppel_kappe_bart", "oben_jacke", "unten_jeans_boots"], skin = "bb8c74", hair = "1f1a17", top = "25221f", pants = "2b2d33", shoes = "241c19", hat = "1e1f23"},
	{body = "mann5", parts = ["kopf_stoppel_bart", "oben_sakko", "unten_jeans_turnschuh"], skin = "a87a62", hair = "1b1919", top = "1f2126", pants = "22242a", shoes = "26272b"},
]
const BAKER_STORY := [
	"„Grüß Gott! Ich bin die Bäckerin aus dem Lechviertel.“",
	"„Mein Rezept ist weg! Das Datschi-Rezept von der Urgroßmutter.“",
	"„Zum Friedensfest soll ich den größten Datschi aller Zeiten backen.“",
	"„Die Marktfrau mit den Schupfnudeln weiß was. Am Stadtmarkt.“",
	"„Am Königsplatz vorbei zum Theater, dort in die Grottenau und gleich rechts.“",
	"„Halten Sie am Ernst-Reuter-Platz. Der Markt ist gleich hinter dem Parkhaus.“",
]

## Hält mit beiden Händen fest, was getragen wird: Die Handflächen liegen seitlich an, die Finger zeigen nach vorn, Schultern
## und Ellbogen folgen. Läuft nach der Bewegung, influence blendet die Arme ein und aus. Das Modell blickt nach +Z, links ist +X.
class Arms extends SkeletonModifier3D:
	var item: Node3D

	func _process_modification_with_delta(_delta: float) -> void:
		var bones := get_skeleton()
		var held := bones.global_transform.affine_inverse() * item.global_position
		var half: float = item.get_meta("width") / 2.0
		var across := (bones.global_basis.inverse() * item.global_basis.x).normalized()  # von einer Hand zur anderen
		if across.x < 0.0:
			across = -across
		var lying := Basis(across, Vector3.UP, across.cross(Vector3.UP))
		for side: float in [1.0, -1.0]:
			var end := "_l" if side > 0.0 else "_r"
			var upper := bones.find_bone("upperarm" + end)
			var lower := bones.find_bone("lowerarm" + end)
			var hand := bones.find_bone("hand" + end)
			var fingers := lying * Vector3(-0.15 * side, -0.2, 1.0).normalized()
			var palm := fingers.cross(Vector3.UP).normalized()  # zeigt nach links, die linke Hand liegt also mit dem Rücken nach außen
			var grip := Basis(palm, fingers, palm.cross(fingers))
			var wrist := held + lying * Vector3(side * (half + 0.03), -0.03, 0.0) - fingers * 0.09
			var shoulder := bones.get_bone_global_pose(upper)
			var long := bones.get_bone_rest(lower).origin.length()
			var short := bones.get_bone_rest(hand).origin.length()
			var reach := (long + short) * 0.995
			# Steht es weit weg, fassen die Hände weiter vorn an, und die Schultern gehen mit
			wrist -= lying.z * clampf(wrist.distance_to(shoulder.origin) - reach, 0.0, 0.11)
			shoulder.origin += shoulder.origin.direction_to(wrist) * clampf(wrist.distance_to(shoulder.origin) - reach, 0.0, 0.07)
			bones.set_bone_global_pose(upper, shoulder)
			var way := wrist - shoulder.origin
			var far := clampf(way.length(), 0.1, reach)
			way = way.normalized()
			var along := (long * long - short * short + far * far) / (2.0 * far)
			var out := Vector3(0.45 * side, -1.0, -0.35)  # dorthin zeigt der Ellbogen: hinunter und etwas nach außen
			var elbow := shoulder.origin + way * along + (out - way * out.dot(way)).normalized() * sqrt(maxf(long * long - along * along, 0.0))
			_aim(bones, upper, lower, elbow)
			_aim(bones, lower, hand, shoulder.origin + way * far)
			bones.set_bone_global_pose(hand, Transform3D(grip, bones.get_bone_global_pose(hand).origin))

	## Den Knochen so drehen, dass der nächste bei to ansetzt
	func _aim(bones: Skeleton3D, bone: int, next: int, to: Vector3) -> void:
		var pose := bones.get_bone_global_pose(bone)
		var now := bones.get_bone_global_pose(next).origin - pose.origin
		bones.set_bone_global_pose(bone, Transform3D(Basis(Quaternion(now.normalized(), (to - pose.origin).normalized())) * pose.basis, pose.origin))

## Beugt den Oberkörper vor und geht in die Knie, die Füße bleiben stehen (Bogenmaß). Läuft nach der Bewegung und vor den Armen
class Stoop extends SkeletonModifier3D:
	var lean := 0.0
	var squat := 0.0  # so weit gehen die Oberschenkel nach vorn und die Unterschenkel zurück

	func _process_modification_with_delta(_delta: float) -> void:
		var bones := get_skeleton()
		var legs := []  # [Knochen, wie er steht, so weit dreht er sich]
		for end: String in ["_l", "_r"]:
			for part: Array in [["thigh", -squat], ["calf", squat], ["foot", 0.0]]:
				var bone := bones.find_bone(part[0] + end)
				legs.append([bone, bones.get_bone_global_pose(bone).basis, part[1]])
		var down := (bones.get_bone_rest(legs[1][0]).origin.length() + bones.get_bone_rest(legs[2][0]).origin.length()) * (1.0 - cos(squat))
		for part: String in ["pelvis", "spine_01", "spine_02", "spine_03"]:
			var bone := bones.find_bone(part)
			var pose := bones.get_bone_global_pose(bone)
			bones.set_bone_global_pose(bone, Transform3D(Basis(Vector3.RIGHT, lean / 4.0) * pose.basis, pose.origin + Vector3.DOWN * down))
			down = 0.0  # der Rücken sinkt mit dem Becken
		for leg: Array in legs:
			bones.set_bone_global_pose(leg[0], Transform3D(Basis(Vector3.RIGHT, leg[2]) * leg[1], bones.get_bone_global_pose(leg[0]).origin))

var main: Node                # main.gd
var taxi: Taxi
var step := Step.EXAM_WAIT
var done := 0                 # geschaffte Missionen
var exam := 0                 # so viele Ziele der Prüfung sind erreicht
var examiner: Passerby
var baker: Passerby
var market: Passerby
var porter: Passerby          # der Mann von der Bahn
var thugs: Array[Traveller] = []
var train: Train              # der Zug mit der Ladung
var crate: Node3D             # die Ladung, sobald sie aus dem Zug ist
var cargo: Car                # in diesem Wagen liegt sie
var health := 100.0           # Zustand der Ladung in Prozent
var left := 0.0               # Restzeit (s)
var item: Node3D              # was gerade getragen, übergeben oder verladen wird
var market_spot := Vector2.ZERO
var bakery_spot := Vector2.ZERO
var porter_spot := Vector2.ZERO
var _station: Dictionary      # Bahnsteig 1
var _stall: Node3D            # Stand der Marktfrau
var _piece: Node3D            # das Stück Datschi für sie, liegt vor der Bäckerei bereit
var _anchor: Callable         # dorthin gehört item: gibt seine Lage im Raum
var _holder: Figure           # wer es in den Armen hält, sonst null
var _giver: Figure            # wer es gerade hinreicht, sonst null
var _from := Transform3D()    # von dort kommt es
var _way := 1.0               # 0 bis 1, wie weit item dorthin ist
var _turned := false          # es liegt dort andersherum. Kiste und Datschi sehen von beiden Seiten gleich aus, so drehen sie sich nie weit
var _rise := 0.0              # so hoch ist der Bogen dorthin (m)
var _lets_go := 0.5           # ab diesem Teil des Wegs lässt der Geber los
var _arms := {}               # Figur -> Arms
var _bulk: CollisionShape3D   # was die Spielfigur trägt, steckt nicht in Wänden und Autos
var _hesitated := 0.0         # so lange kommt schon jemand auf einen zu, um einem etwas zu geben (s)
var _worker: CollisionObject3D  # wer die Kiste gerade ein- oder auslädt oder abstellt: die Spielfigur oder die Bäckerin
var _plan: Array = []         # die Schritte dazu, die noch kommen: [Sekunden, Callable(Anteil 0 bis 1)]
var _clock := 0.0             # so lange läuft der erste davon
var _stoop: Stoop
var _squat := 0.0             # so weit geht es dabei in die Knie
var _side := 1.0              # auf dieser Seite des Wagens: 1 rechts, -1 links
var _lay := 1.0               # auf dieser Seite im Wagen steht die Kiste
var _route: Array[Vector2] = []  # so geht die Bäckerin um den Wagen herum, die letzte Stelle ist das Ziel
var _leaving: Array[Passerby] = []  # verschwinden, sobald sie niemand mehr sieht
var _spots: Array[Vector2] = []  # wo sich die Schläger aufstellen
var _sent := {}               # Schläger, die schon an ihren Platz geschickt sind (Nummer -> true)
var _ticks := 0
var _told := false            # die Bäckerin hat zum Heimfahren schon etwas gesagt
var _cab_at := Vector2.ZERO   # hier stand das Taxi, als zuletzt jemand Gebuchtes ein- oder ausstieg
var _telling := false         # die Marktfrau erzählt noch. Wohin es geht, steht erst danach auf dem Bildschirm
var _door := -1               # Tür, aus der die Ladung kommt
var _exit := -1               # Tür der Schläger
var _holding := false         # der Zug ist da, seine Türen für Kiste und Schläger sind gewählt
var _released := false        # er muss auf niemanden mehr warten
var _stopped := 0.0           # so lange steht der Wagen an der Bäckerei, oder jemand ist schon unterwegs (s)
var _put_down := false        # die Kiste steht vor dem Laden
var _restart := false
var snack: Node3D             # das gekaufte Stück Datschi, das man bei sich hat
var _snack_from := Transform3D()  # von dort kommt es
var _snack_way := 1.0         # 0 bis 1, wie weit es unterwegs ist

func setup(game: Node) -> void:
	main = game
	taxi = main.taxi
	main.hud.show_days(DAYS)

## Aus dem Spielstand: so viele Missionen sind geschafft, und vielleicht hat man ein gekauftes Stück Datschi bei sich. Gleich
## nach setup aufrufen, Personen und Dinge stellt dann _prepare so hin. Die laufende Mission beginnt von vorn.
## main.missions.restore(2, true)
func restore(count: int, piece: bool) -> void:
	done = count
	main.hud.show_days(DAYS - done)
	if piece and snack == null:
		snack = _datschi()
		main.add_child(snack)
		snack.global_transform = _hands(main.player).orthonormalized()
		_snack_from = snack.global_transform

## Die Leute aufstellen. Erst, wenn die Kollision der Stadt steht
func _prepare() -> void:
	taxi.story = self
	if done == 0:
		examiner = _person(LOOKS.examiner)
		taxi.booked = examiner
	market_spot = _free_spot(MARKET)
	market = _person(LOOKS.market, market_spot, MARKET_LOOK)
	_stall = _put_up(_booth(), Vector3(1.36, 0.9, 0.6), market_spot + MARKET_LOOK, MARKET_LOOK)
	bakery_spot = _free_spot(BAKERY, 1.2)  # auf dem Gehweg, dahinter ist gleich das Schaufenster
	var table := _put_up(_table(), Vector3(1.0, 0.8, 0.5), bakery_spot + Vector2(1.05, 0.35), Vector2.UP)
	_piece = _datschi()
	table.add_child(_piece)
	_piece.position = Vector3(0.36, 0.8, 0.0)
	_station = Platforms.list.filter(func(s: Dictionary): return s.name == "1")[0]
	porter_spot = _on_platform(PLATFORM, 0.5)
	porter = _person(LOOKS.porter, porter_spot, (_station.from - _station.to).normalized())
	if done > 0:
		_resume()

## Nach done geschafften Missionen steht alles so, wie es der Ablauf hinterlässt
func _resume() -> void:
	step = [Step.BAKER_WAIT, Step.STATION_WAIT, Step.DONE][done - 1]  # kein Übergang, darum nicht über _go
	if done == 1:  # die Prüferin ist weg, die Bäckerin steigt beim nächsten Halt ein
		baker = _person(LOOKS.baker)
		taxi.booked = baker
	else:  # die Bäckerin steht vor ihrem Laden, das Stück vom Tisch liegt bei der Marktfrau
		baker = _person(LOOKS.baker, bakery_spot, Vector2.UP if done == 2 else Vector2.DOWN)
		_piece.global_transform = _stall.global_transform * Transform3D(Basis(), ON_STALL)
	if done == 3:  # die Kiste steht vor dem Laden, die Bäckerin schaut zu ihr
		crate = _crate()
		main.add_child(crate)
		crate.global_position = _crate_spot()
		_put_down = true
	taxi.quest = _quest()
	if step == Step.STATION_WAIT:
		main.hud.show_order("Hauptbahnhof")

## Stelle auf Bahnsteig 1: Meter ab der Mitte des Bahnhofs, dann 0 bis 1 quer
func _on_platform(metres: float, across: float) -> Vector2:
	return Platforms.spot(_station, Platforms.along(_station, Platforms.MIDDLE) + metres, across)

## Die nächste freie Stelle abseits der Straße, um die ringsum room Meter Platz sind
static func _free_spot(near: Vector2, room := 2.0) -> Vector2:
	for ring in 30:
		var count := maxi(1, ring * 6)
		for k in count:
			var p := near + Vector2.from_angle(TAU * k / count) * ring
			var at := Terrain.walk(p.x, p.y)
			if Crowd.on_road(p) or Crowd.is_wet(p) or not Crowd.is_free(at) or not Crowd.is_outside(at) or not Crowd.near(p, 1.5).is_empty():
				continue
			if [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].all(func(d: Vector2): return Crowd.clear(at, d, room) > room - 0.1):
				return p
	return near

## Ein Mensch mit festem Aussehen. Ohne Stelle bleibt er unsichtbar, bis taxi.gd ihn beim Halten hinstellt
func _person(look: Dictionary, at := Vector2.INF, ahead := Vector2.DOWN) -> Passerby:
	var p := Passerby.new()
	p.center = at if at.is_finite() else Vector2.ZERO
	p.radius = 0.3
	p.waits = true
	p.away = not at.is_finite()
	_join(p, look)
	if at.is_finite():
		p.stand(at, ahead)
	return p

func _join(who: Passerby, look: Dictionary) -> void:
	who.knows_way = false
	who.bold = true
	who.turns = TURNS
	main.crowd.add(who, 1955)
	who.figure.free()
	who.figure = Figure.new()
	who.add_child(who.figure)
	who.figure.setup(look)
	who.figure.advance(0.0, true)

## Niemand sieht ihn mehr. Wer noch in einer Zugtür steht, bleibt, sonst führe der Zug nie ab
func _out_of_sight(who: Passerby) -> bool:
	return not who.visible and not (who is Traveller and (who as Traveller).state == Traveller.PASSING)

# ---------------------------------------------------------------- Ablauf

func _go(next: Step) -> void:
	assert(next in NEXT[step])
	step = next
	_stopped = 0.0
	taxi.quest = _quest()

## Dorthin will man in diesem Schritt ohne Fahrgast, danach kann man Passanten fragen
func _quest() -> Dictionary:
	match step:
		Step.ASK, Step.BRING:
			return _place("Stadtmarkt", market_spot)
		Step.FETCH, Step.DRIVE:
			return _place("Bäckerei im Lechviertel", bakery_spot)
		Step.STATION_WAIT:
			return _building("Hauptbahnhof")
		Step.TRAIN:
			return _place("Bahnsteig 1", porter_spot)
	return {}

func _physics_process(delta: float) -> void:
	_ticks += 1
	if _ticks < 4:
		return
	if market == null:
		_prepare()
	if _restart:
		_again()
	if _plan:
		_play(delta)
	_carry(delta)
	if _worker is Passerby:
		_worker.figure.advance(delta, true)  # erst jetzt, damit die Hände an der Kiste liegen
	if _route.size() > 1 and baker.here.distance_to(_route[0]) < 0.6:
		_route.pop_front()
		_send(baker, _route[0])
	for who: Passerby in _leaving.filter(_out_of_sight):
		_leaving.erase(who)
		main.crowd.remove(who)
		who.queue_free()
	taxi.closed = step not in [Step.EXAM_WAIT, Step.STATION_WAIT, Step.FAILED, Step.DONE]
	taxi.loaded = step == Step.FAILED and cargo == taxi.cab
	if taxi.loaded and taxi.state == Taxi.State.BOARDING and (cargo.doors.x if taxi._side > 0.0 else cargo.doors.y) == 1.0:
		_lay = move_toward(_lay, -taxi._side, delta * 2.0 / HANDOVER)  # die Kiste steht noch hinten: Der Fahrgast schiebt sie hinüber
	# Die Bäckerin wartet am Markt. War man seitdem aus dem Taxi oder ist man gefahren, kommt sie beim nächsten Halt wieder
	if step in [Step.ASK, Step.TO_BAKERY] and taxi.state == Taxi.State.FREE \
			and (main.car != taxi.cab or Crowd.flat(taxi.cab.global_position).distance_to(_cab_at) > MOVED):
		taxi.booked = baker
	match step:
		Step.TO_MARKET:
			if _at(market):  # zu Fuß hingegangen, ohne nah genug zu halten
				_go(Step.ASK)
				taxi.target = {}
		Step.ASK:
			if _at(market):
				_ask_market()
			elif taxi.state == Taxi.State.RIDING and taxi.target.is_empty() and Crowd.flat(taxi.cab.global_position).distance_to(_cab_at) > MOVED:
				taxi.target = _market_place()  # wieder eingestiegen und gefahren: Beim nächsten Halt am Markt steigt sie aus
		Step.TO_BAKERY:
			if not _told and taxi.state == Taxi.State.RIDING and main.car == taxi.cab:
				_told = true
				main.hud.talk(["„Die will Datschi? Daheim steht ein frisches Blech.“", "„Ins Lechviertel: den Perlachberg hinunter, geradeaus zur Barfüßerkirche.“",
					"„Der Laden ist rechts an der Straße, Bäckerei steht drüber.“"])
		Step.FETCH:
			if _at(baker):
				if item == null:  # erst nimmt sie das Stück vom Tisch, dann gibt sie es her
					item = _piece
					_give(_hands.bind(baker), baker.figure)
				elif _comes(baker, delta):
					_fetch()
		Step.BRING:
			if _way >= 1.0 and baker.center != bakery_spot:
				_send(baker, bakery_spot)
			if _at(market):
				_bring()
		Step.STATION_WAIT:
			if _telling and main.hud.is_ending():
				_telling = false
				if taxi.state not in [Taxi.State.RIDING, Taxi.State.ALIGHTING]:  # sonst steht dort das Ziel eines Fahrgasts
					main.hud.show_order("Hauptbahnhof")
			var here: Vector3 = main.car.global_position if main.car else main.player.global_position
			var stands: bool = main.car == null or main.car.linear_velocity.length() < Taxi.STILL  # Vorbeifahren zählt nicht
			if stands and taxi.state == Taxi.State.FREE and not main.licence.is_revoked() and Taxi.reached(_building("Hauptbahnhof"), Crowd.flat(here)):
				_start_third()
		Step.TRAIN:
			_unload(delta)
			_line_up()
		Step.LOAD:
			_line_up()
		Step.DRIVE:
			_drive(delta)
		Step.ARRIVED:
			_hand_over(delta)
		Step.DONE:
			if not _put_down and _is_there():
				_put_down = true
				_set_down()
			elif not _put_down and not baker.is_walking() and _ticks % CALL == 0:
				_walk_to(bakery_spot)  # sie kam nicht durch
	_greet()
	main.hud.show_mission(_title())

func _title() -> String:
	match step:
		Step.EXAM_WAIT:
			return "Mission 1: Taxischein" if taxi.scripted else ""
		Step.EXAM:
			return "Mission 1: Taxischein"
		Step.BAKER_WAIT:  # geschafft, sobald die Prüferin draußen ist
			return "Mission 1: Taxischein" if taxi.state == Taxi.State.ALIGHTING else ""
		Step.TO_MARKET, Step.ASK, Step.TO_BAKERY, Step.FETCH, Step.BRING:
			return "Mission 2: Die Marktfrau weiß was"
		Step.STATION_WAIT:
			return "Mission 2: Die Marktfrau weiß was" if _telling else "Mission 3: Am Hauptbahnhof geht es weiter"
		Step.TRAIN, Step.LOAD:
			return "Mission 3: Zwetschgen am Gleis"
		Step.DRIVE, Step.ARRIVED:
			return "Zwetschgen am Gleis   %d:%02d   Ladung %d %%" % [ceili(left) / 60, ceili(left) % 60, ceili(health)]
		Step.FAILED:
			return "Zwetschgen am Gleis   misslungen"
	return ""

## Steht man zu Fuß bei ihm, und ist die letzte Übergabe durch? Wer noch im Taxi sitzt, steht nicht im Baum
func _at(who: Passerby) -> bool:
	return main.car == null and _way >= 1.0 and who.is_inside_tree() and who.visible and main.player.global_position.distance_to(who.global_position) < TALK

## Wer auf einen wartet, schaut einen an
func _greet() -> void:
	var here := Crowd.flat(main.car.global_position if main.car else main.player.global_position)
	for who: Passerby in [market, baker, porter] + thugs:
		if who != null and who.is_inside_tree() and who.here.distance_to(here) < GLANCE:
			who.watch(here)

## Eine Mission ist geschafft: Sie zahlt und kostet einen Tag. Zurück kommt die Zeile, die das sagt
func _complete(title: String) -> String:
	var pay: int = PAY[done]
	taxi.money += pay
	main.hud.show_money(taxi.money)
	done += 1
	main.hud.show_days(DAYS - done)
	return "Mission geschafft: %s. Dafür gibt es %s." % [title, Hud.euro(pay)]

func _building(id: String) -> Dictionary:
	return taxi.places.filter(func(p: Dictionary): return p.name == id)[0]

## Ein Ziel, das kein Bau aus der Liste ist
func _place(id: String, at: Vector2, reach := 0.0) -> Dictionary:
	return {name = id, ask = id, spots = PackedVector2Array([at]), building = false, reach = reach}

## Der Stadtmarkt als Ziel: beim Stand und auf dem ganzen Platz davor
func _market_place() -> Dictionary:
	var place := _place("Stadtmarkt", MARKET, MARKET_REACH)
	place.area = func(at: Vector2): return main.hud.place_at(at) == SQUARE
	return place

## Dorthin will die Bäckerin
func _destination(place: Dictionary) -> void:
	taxi.target = place
	taxi.leaving = false  # auch wenn sie eben nicht aussteigen konnte: erst wieder am neuen Ziel
	main.hud.show_order(place.name)

func _exam_target() -> void:
	taxi.target = _building(EXAM[exam])
	main.hud.show_order(EXAM[exam])

# ---------------------------------------------------------------- Was taxi.gd über gebuchte Fahrgäste meldet

## Die Tür ist zu, er sitzt
func seated() -> void:
	_cab_at = Crowd.flat(taxi.cab.global_position)
	match step:
		Step.EXAM_WAIT:
			_go(Step.EXAM)
			_exam_target()
			main.hud.talk(["„Ortskundeprüfung: drei Ziele, und kein Navi.“", "„Zum Dom, bitte.“"])
		Step.BAKER_WAIT:
			_go(Step.TO_MARKET)
			_destination(_market_place())
			main.hud.talk(BAKER_STORY)
		Step.ASK:
			taxi.target = {}  # wieder eingestiegen: Aussteigen will sie erst, wenn man inzwischen gefahren ist

## Das Taxi steht am Ziel. Wahr heißt: Der Fahrgast steigt aus
func arrived() -> bool:
	match step:
		Step.EXAM:
			exam += 1
			if exam < EXAM.size():
				_exam_target()
				main.hud.talk(["„Richtig. Und jetzt: %s.“" % taxi.target.ask])
				return false
			_go(Step.BAKER_WAIT)
			var passed := _complete("Taxischein")
			main.hud.show_order("")
			main.hud.talk(["„Bestanden! Hier ist Ihr Taxischein.“", passed])
		Step.TO_MARKET:
			_go(Step.ASK)
			main.hud.show_order("Marktfrau fragen")
			main.hud.talk(["„Da wären wir. Ich warte hier beim Taxi.“", "„Die Marktfrau steht am Stand mit dem Schild ‚Schupfnudeln‘.“"])
		Step.TO_BAKERY:
			_go(Step.FETCH)
			main.hud.talk(["„So, daheim. Kommen Sie, ich geb Ihnen ein Stück mit.“"])
	return true

## Er ist draußen und wieder ein Passant
func left_taxi() -> void:
	_cab_at = Crowd.flat(taxi.cab.global_position)
	match step:
		Step.BAKER_WAIT:
			_leaving.append(examiner)
			baker = _person(LOOKS.baker)
			taxi.booked = baker
		Step.ASK, Step.TO_BAKERY:  # am Markt bleibt die Bäckerin beim Taxi stehen
			_send(baker, baker.here)
		_:  # sie ist daheim und bleibt vor ihrem Laden
			main.hud.show_order("Datschi bei der Bäckerin holen")
			_send(baker, bakery_spot)

# ---------------------------------------------------------------- Mission 2: Datschi

## Dorthin gehen und dort bleiben
func _send(who: Passerby, to: Vector2) -> void:
	who.center = to
	who.head_for(to)

func _ask_market() -> void:
	_go(Step.TO_BAKERY)
	_told = false
	_destination(_place("Bäckerei im Lechviertel", BAKERY, BAKERY_REACH))
	main.hud.talk(["„Schupfnudeln? Ach, Sie kommen wegen dem Rezept.“", "„Ohne ein Stück Datschi sag ich gar nix.“"])

func _fetch() -> void:
	_go(Step.BRING)
	_give(_carried, main.player.figure)
	main.hud.show_order("Marktfrau am Stadtmarkt")
	main.hud.talk(["„Da, noch warm. Für die Marktfrau, nicht für unterwegs!“"])

func _bring() -> void:
	market.point(Crowd.flat(main.player.global_position) - market.here, HANDOVER + 0.4)
	_give(func() -> Transform3D: return _stall.global_transform * Transform3D(Basis(), ON_STALL), null)
	_go(Step.STATION_WAIT)
	var passed := _complete("Die Marktfrau weiß was")
	_telling = true
	main.hud.show_order("")
	main.hud.talk(["„Datschi! Und was für einer.“", "„Ein paar Herren aus München haben nach den Zwetschgen gefragt.“",
		"„Die kommen heute mit dem Zug: Hauptbahnhof, Bahnsteig 1.“", passed])

# ---------------------------------------------------------------- Mission 3: Zwetschgen

func _start_third() -> void:
	_go(Step.TRAIN)
	train = null
	_holding = false
	_released = false
	main.hud.show_order("Bahnsteig 1")
	main.hud.talk(["Am Hauptbahnhof. Die Ladung kommt auf Bahnsteig 1.", "Zu Fuß rechts am Bahnhofsgebäude vorbei."])

## Die Türen auf Bahnsteig 1, die nächste an der Stelle at zuerst
func _doors(at: Vector2) -> Array:
	var doors := train.exits()
	var here := range(doors.size()).filter(func(i: int): return Platforms.under(Crowd.flat(doors[i][0]) + doors[i][1] * 0.8) == _station)
	here.sort_custom(func(a: int, b: int): return Crowd.flat(doors[a][0]).distance_to(at) < Crowd.flat(doors[b][0]).distance_to(at))
	return here

## Der Zug kommt, die Schläger steigen aus, der Mann von der Bahn holt die Kiste aus der Tür und gibt sie weiter
func _unload(delta: float) -> void:
	if not _holding:
		if train == null or not is_instance_valid(train) or train.served:
			if _ticks % CALL == 0:
				train = main.railway.call_train(0, TRAIN_AHEAD)  # Zeile 0 im Fahrplan: der EC auf Gleis 1
		elif train.is_boarding():
			var doors := _doors(porter_spot)
			_door = doors[0]
			_exit = doors[1]
			_holding = true
			train.busy += 1  # so bleiben die Türen offen
			_send(porter, _outside(_door))
			_spots = _gather(porter.center)
		return
	if thugs.size() < THUGS.size() and train.take_door(_exit):
		var who := Traveller.make(_station, Platforms.along(_station, Crowd.flat(train.exits()[_exit][0])))
		_join(who, THUGS[thugs.size()])
		who.alight(train, train.exits()[_exit])
		thugs.append(who)
	if _way < 1.0:
		return
	if crate != null and not _released and thugs.size() == THUGS.size():
		_released = true
		train.busy -= 1  # alle sind draußen und die Kiste ist beim Mann von der Bahn: Gleis 1 wird wieder frei
	if crate == null:
		_stopped += delta
		if porter.here.distance_to(_outside(_door)) < 1.2 or _stopped > PATIENCE:
			var door: Array = train.exits()[_door]
			crate = _crate()
			item = crate
			main.add_child(item)
			item.global_position = door[0] - Vector3(door[1].x, -0.7, door[1].y) * 0.5
			_give(_hands.bind(porter), porter.figure)
	elif _released and _comes(porter, delta):  # nicht früher, sonst fehlten Schläger, und niemand gäbe den Zug frei
		_give(_carried, main.player.figure)
		_go(Step.LOAD)
		main.hud.show_order("Zum Wagen")
		main.hud.talk(["„Ihre Zwetschgen! Ab damit zur Bäckerin, und ja nichts zerdrücken.“", "„Die drei dort? Sind mit dem Zug gekommen. Backkette aus München.“"])

## Die Schläger stellen sich draußen zusammen, bleiben stehen und schauen zur Kiste
func _line_up() -> void:
	for i in thugs.size():
		var who := thugs[i]
		if who.state != Traveller.WAITING:
			continue
		var spot := _spots[i]
		if who.here.distance_to(spot) < 1.0:
			if who.is_walking():
				who.wait(600.0)
			who.watch(porter.here)
		elif not _sent.has(i) or not who.is_walking():
			_sent[i] = true
			who.along = Platforms.along(_station, spot)  # dort will er auch bleiben, wenn er nicht ganz hinkommt
			who.radius = 1.0
			who.head_for(spot)

## Wo sich die Schläger aufstellen: ein paar Schritte neben dem Mann von der Bahn, ohne Pfeiler dazwischen
func _gather(from: Vector2) -> Array[Vector2]:
	var eye := Terrain.walk(from.x, from.y) + Vector3.UP * 1.6
	var there := Platforms.along(_station, from)
	var spots: Array[Vector2] = []
	for side: float in [1.0, -1.0]:
		spots.clear()
		for step in 6:  # 5 bis 10 m entfernt
			for across: float in [0.5, 0.65, 0.35]:
				var p := Platforms.spot(_station, there + side * (5.0 + step), across)
				if spots.size() < THUGS.size() and spots.all(func(q: Vector2): return q.distance_to(p) > 1.2) and _in_sight(eye, p):
					spots.append(p)
		if spots.size() == THUGS.size():
			return spots
	for i in range(spots.size(), THUGS.size()):
		spots.append(_on_platform(PLATFORM + 5.0 + i * 1.2, 0.5))
	return spots

## Ist dort Platz, und sieht man von eye aus jemanden, auch wenn er einen halben Schritt daneben steht?
func _in_sight(eye: Vector3, p: Vector2) -> bool:
	var along := (_station.to - _station.from).normalized() as Vector2
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	return Crowd.is_free(Terrain.walk(p.x, p.y)) and [-0.5, 0.0, 0.5].all(func(off: float):
		var q := p + along * off
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, Terrain.walk(q.x, q.y) + Vector3.UP * 1.3, 1)).is_empty())

## Stelle vor einer Tür des Zugs
func _outside(door: int) -> Vector2:
	var exit: Array = train.exits()[door]
	return Crowd.flat(exit[0]) + exit[1] * 1.1

## Die Kiste steht im Wagen, die Tür ist zu
func _load(car: Car) -> void:
	cargo = car
	health = 100.0
	left = LIMIT
	_leaving.append_array(thugs)  # sie gehen, sobald niemand mehr hinschaut
	thugs.clear()
	cargo.jolted.connect(_on_jolt)
	_anchor = _in_car.bind(car)
	_holder = null
	_go(Step.DRIVE)
	main.hud.show_order("Bäckerei im Lechviertel")
	main.hud.talk(["Ab ins Lechviertel, die Zeit läuft! Harte Stöße zerdrücken die Zwetschgen."])

func _drive(delta: float) -> void:
	left = maxf(0.0, left - delta)
	if left == 0.0:
		_fail("Die Zeit ist um.")
		return
	var there := Crowd.flat(cargo.global_position).distance_to(BAKERY) < BAKERY_REACH
	_stopped = _stopped + delta if there and cargo.linear_velocity.length() < Taxi.STILL else 0.0
	if _stopped >= Taxi.HOLD:
		_go(Step.ARRIVED)
		_route.clear()
		_call_baker()
		main.hud.talk(["„Da sind Sie ja! Einen Moment, ich komm an den Wagen.“"])

## Rechtzeitig da: Die Bäckerin kommt an die Tür, hinter der die Kiste steht, und nimmt sie heraus. Wer vorher wieder
## wegfährt, für den läuft die Zeit weiter
func _hand_over(delta: float) -> void:
	if _plan:
		return
	if cargo.linear_velocity.length() > Taxi.DRIVES or Crowd.flat(cargo.global_position).distance_to(BAKERY) > BAKERY_REACH + 1.0:
		_walk_to(bakery_spot)
		_go(Step.DRIVE)
	elif _is_there() and cargo.linear_velocity.length() < Taxi.STILL and _has_room(cargo, _side, baker):
		_take_out()
	elif baker.is_walking() and not _route.is_empty():
		_stopped = 0.0
	else:  # sie kommt nicht heran: noch einmal, und wer im Weg steht, kann derweil Platz machen
		_stopped += delta
		if _ticks % CALL == 0:
			_call_baker()
		if _stopped > Taxi.PASSING:
			_stopped = -Taxi.PASSING
			main.hud.say("„Da komm ich nicht an die Tür. Fahren Sie ein Stück weiter!“")

## Ein harter Stoß zerdrückt einen Teil der Ladung, solange die Zeit läuft
func _on_jolt(blow: float, was: float) -> void:
	if step != Step.DRIVE:
		return
	var hurt := (maxf(blow - SAFE_BLOW, 0.0) - maxf(was - SAFE_BLOW, 0.0)) * CRUSH
	if hurt <= 0.0:
		return
	health = maxf(0.0, health - hurt)
	if health == 0.0:
		_fail("Die Zwetschgen sind hin, alles Mus.")
	elif was <= SAFE_BLOW:
		main.hud.say("Autsch, die Zwetschgen!")

func _fail(why: String) -> void:
	cargo.jolted.disconnect(_on_jolt)
	_go(Step.FAILED)
	main.hud.show_order("")
	main.hud.talk([why, "Mit N (Gamepad: B) geht es am Hauptbahnhof neu los."])

## Auf Tastendruck nach einem Misserfolg: Das Taxi steht am Bahnhof, die Ladung ist heil, die Uhr neu
func restart() -> void:
	_restart = step == Step.FAILED  # getan wird es im nächsten Physiktakt wie alles in den Missionen

func _again() -> void:
	_restart = false
	if step != Step.FAILED:
		return
	taxi.drop()
	main.licence.defer()
	var cab: Car = taxi.cab if taxi.cab else main.cars[0]
	if main.car:
		main.car.linear_velocity = Vector3.ZERO
		main.toggle_car()
	cab.wake()
	for d in Traffic.cars:
		if d.visible and Crowd.flat(d.global_position).distance_to(STAND) < 30.0:
			d.leave()
	main.put_on_road(cab, STAND)
	cab.linear_velocity = Vector3.ZERO
	cab.angular_velocity = Vector3.ZERO
	cab.forget_jolt()
	main.player.global_position = cab.to_global(Vector3(-cab.size.x / 2.0 - 0.6, 0, 0))
	main.toggle_car()
	_lay = 1.0
	_load(cab)
	_turned = false
	_way = 1.0

# ---------------------------------------------------------------- Die Kiste durch die Autotür
# Der Wagen, um den es geht, ist cargo. Gerechnet wird nur in _physics_process, im Pausenmenü steht darum alles still.

## Stelle neben der Tür auf dieser Seite des Wagens
static func _by_door(car: Car, side: float, spot: Vector2) -> Vector2:
	return Crowd.flat(car.to_global(Vector3(side * (car.size.x / 2.0 + spot.x), 0, car.spec.door.z + spot.y)))

## Umgekehrt: wo jemand neben der Tür seiner Seite steht
static func _from_door(car: Car, at: Vector3) -> Vector2:
	var p := car.to_local(at)
	return Vector2(absf(p.x) - car.size.x / 2.0, p.z - car.spec.door.z)

## In der Öffnung schaut man zu der Stelle, an der die Kiste steht oder stehen soll
func _facing(car: Car) -> float:
	var crate_at: Vector3 = _in_car_local(car).origin
	return 1.0 - atan2(car.spec.door.z + OPENING.y - crate_at.z, OPENING.x + INSIDE) / (PI / 2.0)

static func _arc(from: Vector2, over: Vector2, to: Vector2, u: float) -> Vector2:
	return from.lerp(over, u).lerp(over.lerp(to, u), u)

## Geht die Tür auf dieser Seite auf, und kann who dahinter, davor und in der Öffnung stehen?
func _has_room(car: Car, side: float, who: CollisionObject3D) -> bool:
	return taxi.door_fits(car, side, who) and [BEHIND, _arc(BEHIND, AROUND, OPENING, 0.5), OPENING].all(func(spot: Vector2):
		return taxi.can_stand(_by_door(car, side, spot), car, who))

## Was unten steht, wenn man mit der Kiste an diesen Wagen kommt. Vordere Türen gehen nur beim Beifahrer auf
func stow_hint(car: Car) -> String:
	if car == null or _plan or _way < 1.0 or car.linear_velocity.length() > Taxi.STILL:
		return ""
	var here: Vector3 = main.player.global_position
	var spot := _from_door(car, here)
	var side := signf(car.to_local(here).x)
	var rear: bool = car.spec.has("back")
	if spot.x < 0.2 or spot.distance_to(BEHIND) > AT_DOOR or not rear and side < 0.0:
		return "Kiste einladen: an der hinteren Tür" if rear else "Kiste einladen: an der Beifahrertür"
	var way := _by_door(car, side, BEHIND) - Crowd.flat(here)
	if not _has_room(car, side, main.player) or Crowd.clear(here, way, way.length(), main.player) < way.length() - 0.05:
		return "Hier ist kein Platz für die Autotür"
	return LOADS

## Mit der Kiste hinter die Tür treten, sie geht auf, um sie herum in die Öffnung, die Kiste hineinstellen, zurück, Tür zu
func stow(car: Car) -> void:
	if stow_hint(car) != LOADS:
		return
	var player: Player = main.player
	cargo = car
	_side = signf(car.to_local(player.global_position).x)
	_lay = _side
	var from := _from_door(car, player.global_position)
	var turn := wrapf(_turn_of(player), -2.8, 1.2)  # vom Wagen weg, mit der Kiste ginge es sonst durch ihn hindurch
	var turning := maxf(absf(turn) * 0.3, 0.01)
	var time := maxf(from.distance_to(BEHIND) / WALKS, turning)
	var back := OPENING.distance_to(BEHIND) / WALKS
	var leaving := back * 0.6 + Taxi.DOOR_TIME
	var facing := _facing(car)
	player.set_physics_process(false)
	_start(player, _in_car(car), [
		[time, func(u: float): _lead(from.lerp(BEHIND, u), lerpf(turn, 0.0, minf(u * time / turning, 1.0)))],
		[Taxi.DOOR_TIME, func(u: float): car.open_door(_side, u)],
		[1.1, func(u: float): _lead(_arc(BEHIND, AROUND, OPENING, u), facing * smoothstep(0.0, 1.0, u))],
		[0.0, func(_u: float): _give(_in_car.bind(car), null, LIFT, INF)],
		[HANDOVER, func(u: float): _bend(u)],
		[RISES, _rise_up],
		[leaving, func(u: float):
			_lead(OPENING.lerp(BEHIND, minf(u * leaving / back, 1.0)), lerpf(facing, 2.0, minf(u * leaving / 0.35, 1.0)))
			car.open_door(_side, minf((1.0 - u) * leaving / Taxi.DOOR_TIME, 1.0))],
		[0.0, func(_u: float):
			_shut()
			_load(car)],
	])
	taxi.shield(car, _side)

## Die Bäckerin zu der Tür schicken, hinter der die Kiste steht. Geht dort nichts, zieht sie die Kiste über die Rückbank
## zur anderen
func _call_baker() -> void:
	for side: float in ([_lay, -_lay] if cargo.spec.has("back") else [1.0]):
		if _has_room(cargo, side, baker) and _walk_to(_by_door(cargo, side, BEHIND)):
			_side = side
			return

## Sie nimmt die Kiste aus dem Wagen. So lange bleibt er stehen
func _take_out() -> void:
	var from := _from_door(cargo, baker.global_position)
	var turn := wrapf(_turn_of(baker), -2.0, 2.0)
	var time := maxf(from.distance_to(BEHIND) / WALKS, 0.3)
	var facing := _facing(cargo)
	var plan := [
		[time, func(u: float): _lead(from.lerp(BEHIND, u), lerpf(turn, 0.0, u))],
		[Taxi.DOOR_TIME, func(u: float): cargo.open_door(_side, u)],
		[OPENING.distance_to(BEHIND) / WALKS, func(u: float): _lead(BEHIND.lerp(OPENING, u), facing * smoothstep(0.0, 1.0, u))],
		[0.0, func(_u: float): _holder = baker.figure],  # sie greift schon danach, während sie sich bückt
		[RISES, func(u: float): _bend(u)],
	]
	if _lay != _side:
		plan.append([Taxi.SLIDE, func(u: float): _lay = lerpf(-_side, _side, smoothstep(0.0, 1.0, u))])
	const OUT := 1.4
	plan.append_array([
		[GRIPS, func(_u: float): pass],
		[0.0, func(_u: float): _give(_hands.bind(baker), baker.figure, LIFT)],
		[HANDOVER, func(u: float): _bend(1.0 - u)],
		[OUT, func(u: float):
			_lead(_arc(OPENING, BACKWARDS, OUTSIDE, u), lerpf(facing, 2.2, smoothstep(0.35, 1.0, u)))
			cargo.open_door(_side, minf((1.0 - u) * OUT / Taxi.DOOR_TIME, 1.0))],
		[0.0, func(_u: float):
			_shut()
			_delivered()],
	])
	_route.clear()
	cargo.held = true
	baker.led = true
	_start(baker, _in_car(cargo), plan)
	taxi.shield(cargo, _side)

func _delivered() -> void:
	cargo.held = false
	cargo.jolted.disconnect(_on_jolt)
	_go(Step.DONE)
	_walk_to(bakery_spot)
	var passed := _complete("Zwetschgen am Gleis")
	main.hud.show_order("")
	main.hud.talk(["„Zwetschgen! Und fast alle heil. Sie sind ein Schatz.“" if health > 70.0 else "„Zwetschgen! Arg gedrückt, aber für den Datschi reicht es.“",
		"„Jetzt fehlt nur noch das Rezept.“", passed])

## Hier steht die Kiste am Ende: vor dem Laden
func _crate_spot() -> Vector3:
	return Terrain.on(bakery_spot.x, bakery_spot.y + 0.75, 0.105)

## Daheim stellt sie die Kiste vor ihren Laden
func _set_down() -> void:
	var from := baker.position
	var yaw := baker.rotation.y
	var home := Terrain.walk(bakery_spot.x, bakery_spot.y)
	var spot := Transform3D(Basis(), _crate_spot())
	var time := maxf(from.distance_to(home) / WALKS, 0.4)
	baker.led = true
	_start(baker, spot, [
		[time, func(u: float): baker.lead(from.lerp(home, u), lerp_angle(yaw, PI, u))],
		[0.0, func(_u: float): _give(func() -> Transform3D: return spot, null, 0.0, INF)],
		[HANDOVER, func(u: float): _bend(u)],
		[RISES, _rise_up],
		[0.0, func(_u: float): _finish()],
	])

## who führt diese Schritte aus und bückt sich dabei bis dorthin, wo die Kiste steht oder stehen soll
func _start(who: CollisionObject3D, crate_at: Transform3D, plan: Array) -> void:
	_worker = who
	_plan = plan
	_clock = 0.0
	var high: float = (crate_at.origin.y - who.global_position.y) / who.figure.build()
	_squat = acos(1.0 - clampf(0.76 - high, 0.0, 0.7) / 0.86)
	_stoop = Stoop.new()
	var bones: Skeleton3D = who.figure.find_children("*", "Skeleton3D", true, false)[0]
	bones.add_child(_stoop)
	bones.move_child(_stoop, 0)

## Fertig: Wer das getan hat, geht wieder selbst
func _finish() -> void:
	_plan.clear()
	_stoop.queue_free()
	if _worker == baker:
		baker.led = false
	else:
		main.player.velocity = Vector3.ZERO
		main.player.set_physics_process(true)
	_worker = null

func _shut() -> void:
	cargo.open_door(_side, 0.0)
	taxi.unshield()
	_finish()

## Den Ablauf um delta weiterführen. Wer dabei vorankommt, macht Schritte, rückwärts laufen sie andersherum
func _play(delta: float) -> void:
	var before := _worker.global_position
	_clock += delta
	while _plan and _clock >= _plan[0][0]:
		_clock -= _plan[0][0]
		_plan.pop_front()[1].call(1.0)
	if _plan.is_empty():
		return
	_plan[0][1].call(_clock / _plan[0][0])
	var pace := Crowd.flat(_worker.global_position - before) / delta
	var figure: Figure = _worker.figure
	if pace.length() > 0.2:
		var ahead := pace.dot(Crowd.flat(-_worker.global_basis.z)) > -0.1
		figure.play("Walk", pace.length() * (1.0 if ahead else -1.0) / Figure.PACE.Walk / figure.scale.x)
	else:
		figure.play("Idle")
	if _worker == main.player:
		main.player.velocity = Vector3(pace.x, 0, pace.y)  # danach richten sich die Schrittgeräusche

func _bend(u: float) -> void:
	_stoop.lean = BENT * smoothstep(0.0, 1.0, u)
	_stoop.squat = _squat * smoothstep(0.0, 1.0, u)

## Die Hände lassen erst halb aufgerichtet los, vorher schwängen die Arme durch die Autotür
func _rise_up(u: float) -> void:
	_bend(1.0 - u)
	if u > 0.5:
		_giver = null

## Wer lädt, steht jetzt hier neben der Tür und schaut dorthin
func _lead(spot: Vector2, turn: float) -> void:
	var p := _by_door(cargo, _side, spot)
	var yaw := cargo.global_rotation.y + _side * turn * PI / 2.0
	if _worker == baker:
		baker.lead(Terrain.walk(p.x, p.y), yaw)
	else:
		_worker.global_position = Terrain.walk(p.x, p.y)
		_worker.rotation.y = yaw

## Wohin er gerade schaut, in Vierteldrehungen
func _turn_of(who: Node3D) -> float:
	return (who.global_rotation.y - cargo.global_rotation.y) * _side / (PI / 2.0)

## Die Bäckerin dorthin schicken, wenn nötig um den Wagen herum. Falsch, wenn es keinen freien Weg gibt
func _walk_to(goal: Vector2) -> bool:
	var corners := [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)].map(func(c: Vector2):
		return Crowd.flat(cargo.to_global(Vector3(c.x * (cargo.size.x / 2.0 + CORNER), 0, c.y * (cargo.size.z / 2.0 + CORNER)))))
	var routes := [[goal]]
	for i in 4:
		routes.append([corners[i], goal])
		for k: int in [1, 3]:
			routes.append([corners[i], corners[(i + k) % 4], goal])
	var long := func(route: Array) -> float:
		var at := baker.here
		var sum := 0.0
		for p: Vector2 in route:
			sum += at.distance_to(p)
			at = p
		return sum
	routes.sort_custom(func(a: Array, b: Array): return long.call(a) < long.call(b))
	for route: Array in routes:
		var at := baker.here
		var free := true
		for p: Vector2 in route:
			var far := at.distance_to(p)
			free = free and Crowd.clear(Terrain.walk(at.x, at.y), p - at, far) > far - 0.1
			at = p
		if free:
			_route.assign(route)
			_send(baker, _route[0])
			return true
	return false

func _is_there() -> bool:
	return _route.size() == 1 and baker.here.distance_to(_route[0]) < 0.6

# ---------------------------------------------------------------- Was man trägt und übergibt

## Steht man zu Fuß bei ihm, kommt er die letzten Schritte heran und gibt einem, was er hält. Wahr, sobald er nah genug ist
## oder nicht näher kommt
func _comes(who: Passerby, delta: float) -> bool:
	if not _at(who):
		_hesitated = 0.0
		return false
	_hesitated += delta
	if who.global_position.distance_to(main.player.global_position) > REACHES and _hesitated < HESITATE:
		_send(who, Crowd.flat(main.player.global_position))
		return false
	_hesitated = 0.0
	_send(who, who.here)
	return true

## item wandert in einem Bogen dorthin, wo anchor es haben will. Wer es bisher hält, lässt nach dem Teil lets_go des Wegs
## los, bei INF erst, wenn _giver wieder null ist
func _give(anchor: Callable, holder: Figure, rise := 0.25, lets_go := 0.5) -> void:
	_from = item.global_transform.orthonormalized()
	_anchor = anchor
	_turned = _from.basis.z.dot((anchor.call() as Transform3D).basis.z) < 0.0
	_giver = _holder
	_holder = holder
	_rise = rise
	_lets_go = lets_go
	_way = 0.0

func _carry(delta: float) -> void:
	if item != null:
		_way = minf(1.0, _way + delta / HANDOVER)
		var at: Transform3D = _anchor.call().orthonormalized()
		if _turned:
			at.basis = at.basis.rotated(at.basis.y, PI)
		var u := smoothstep(0.0, 1.0, _way)
		item.global_transform = Transform3D(_from.basis.slerp(at.basis, u), _from.origin.lerp(at.origin, u) + Vector3.UP * sin(PI * _way) * _rise)
	var player: Player = main.player
	var snack_held := _move_snack(delta)
	if _holder == player.figure and _worker != player or snack_held:
		if _bulk == null:
			_bulk = CollisionShape3D.new()
			_bulk.shape = SphereShape3D.new()
			_bulk.shape.radius = 0.26
			player.add_child(_bulk)
		_bulk.position = Vector3(0, CARRY.x, -0.34 * (_snack_way if snack_held else _way))
		if _way < 1.0 and _giver != null and main.car == null:  # man dreht sich zu dem, der es einem gibt
			var to: Vector3 = _giver.global_position - player.global_position
			player.rotation.y = lerp_angle(player.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-10.0 * delta))
	elif _bulk != null:
		_bulk.queue_free()
		_bulk = null
	for figure: Variant in _arms.keys():
		if not is_instance_valid(figure):
			_arms.erase(figure)
	var seller: Figure = baker.figure if snack != null and _snack_way < 0.5 else null  # sie reicht gerade ein Stück
	var buyer: Figure = player.figure if snack_held else null
	for who: Figure in [_holder, seller, buyer]:
		if who != null and not _arms.has(who):
			var arms := Arms.new()
			arms.influence = 0.0
			who.find_children("*", "Skeleton3D", true, false)[0].add_child(arms)
			_arms[who] = arms
	for figure: Figure in _arms:
		var arms: Arms = _arms[figure]
		var holds: bool = item != null and (figure == _holder and _way > 0.4 or figure == _giver and _way < _lets_go) and not (figure == main.player.figure and main.car != null)
		if holds:
			arms.item = item
		elif figure == seller or figure == buyer and _snack_way > 0.4:
			arms.item = snack
			holds = true
		arms.influence = move_toward(arms.influence, float(holds), delta / GRAB)
		arms.active = arms.influence > 0.0

# ---------------------------------------------------------------- Datschi kaufen

## Kann die Bäckerin einem gerade ein Stück verkaufen? Erst seit sie nach Mission 2 vor ihrem Laden steht, nicht während
## einer Mission und nur, wenn man noch keines hat
func sells() -> bool:
	return step in [Step.STATION_WAIT, Step.FAILED, Step.DONE] and snack == null and _plan.is_empty() and (step != Step.DONE or _put_down) \
		and baker != null and _at(baker) and baker.here.distance_to(bakery_spot) < 1.5

func buy() -> void:
	if taxi.money < PRICE:
		main.hud.say("„Ein Stück kostet %s. Kommen Sie wieder, wenn Sie’s beisammen haben.“" % Hud.euro(PRICE))
		return
	taxi.money -= PRICE
	main.hud.show_money(taxi.money)
	snack = _datschi()
	main.add_child(snack)
	snack.global_transform = _hands(baker).orthonormalized()
	_snack_from = snack.global_transform
	_snack_way = 0.0
	main.hud.say("„Da, frisch vom Blech. Damit wird jeder wieder friedlich.“")

## Das gekaufte Stück wandert einem Fahrgast auf den Schoß, und er isst es auf. Wahr, wenn man eines dabeihatte
func soothe(figure: Figure) -> bool:
	if snack == null or not snack.visible:
		return false
	var piece := snack
	snack = null
	piece.reparent(figure)  # ist er weg, ist es das Stück auch
	var from := piece.transform.orthonormalized()
	var lap := Transform3D(Basis(), LAP * figure.build())
	var way := piece.create_tween()
	way.tween_method(func(u: float):
		piece.transform = from.interpolate_with(lap, smoothstep(0.0, 1.0, u)).translated(Vector3.UP * sin(PI * u) * 0.25), 0.0, 1.0, HANDOVER)
	way.tween_property(piece, "scale", Vector3.ONE * 0.05, EATS)
	way.tween_callback(piece.queue_free)
	return true

## Das gekaufte Stück: in den Händen oder auf dem Beifahrersitz. Braucht eine Mission gerade dieselbe Stelle, ist es so
## lange weggepackt. Wahr, wenn die Spielfigur es in den Händen hält
func _move_snack(delta: float) -> bool:
	if snack == null:
		return false
	var busy: bool = _holder == main.player.figure or _worker == main.player or step == Step.LOAD  # die Hände sind voll
	var taken: bool = main.car != null and main.car == cargo and not main.car.spec.has("back") and step in [Step.DRIVE, Step.ARRIVED, Step.FAILED]
	snack.visible = not (taken if main.car != null else busy)
	_snack_way = minf(1.0, _snack_way + delta / HANDOVER)
	var to := _carried().orthonormalized()
	var u := smoothstep(0.0, 1.0, _snack_way)
	snack.global_transform = Transform3D(_snack_from.basis.slerp(to.basis, u), _snack_from.origin.lerp(to.origin, u) + Vector3.UP * sin(PI * _snack_way) * 0.25)
	return snack.visible and main.car == null

## Vor dem Bauch von jemandem, der eine figure hat
func _hands(who: Node3D) -> Transform3D:
	return who.global_transform * Transform3D(Basis(), Vector3(0, CARRY.x, -CARRY.y) * who.figure.build())

## Bei der Spielfigur: in den Händen, im Wagen auf dem Beifahrersitz. Mit der Kiste steigt sie nicht ein
func _carried() -> Transform3D:
	if main.car == null:
		return _hands(main.player)
	var seat: Vector3 = main.car.spec.seat
	return main.car.global_transform * Transform3D(Basis(), Vector3(-seat.x, seat.y + _cushion(main.car) + 0.021, seat.z + 0.1))

## Die Kiste im Wagen: wo hintere Türen aufgehen, auf der Rückbank, sonst auf dem Beifahrersitz. Sie steht längs, so passt
## sie vor die Lehne
func _in_car(car: Car) -> Transform3D:
	return car.global_transform * _in_car_local(car)

func _in_car_local(car: Car) -> Transform3D:
	var feet: Vector3 = car.spec.get("back", car.spec.seat)
	return Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(_lay * (car.size.x / 2.0 - INSIDE), feet.y + _cushion(car) + 0.105, feet.z + 0.05))

## So hoch liegt das Polster über den Füßen dessen, der dort sitzt, im Cabrio ist es niedriger
static func _cushion(car: Car) -> float:
	return 0.52 if car.spec.has("open") else 0.56

## Ein Gegenstand aus einfachen Körpern, jeder als [Netz, Stelle oder Lage, Farbe]. Je Farbe entsteht eine Fläche
static func _model(id: String, parts: Array) -> MeshInstance3D:
	var tools := {}
	for part: Array in parts:
		var tool: SurfaceTool = tools.get_or_add(part[2], SurfaceTool.new())
		tool.append_from(part[0], 0, part[1] if part[1] is Transform3D else Transform3D(Basis(), part[1]))
	var model := MeshInstance3D.new()
	model.name = id
	model.mesh = ArrayMesh.new()
	for color: String in tools:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(color)
		material.roughness = 0.8
		tools[color].set_material(material)
		tools[color].commit(model.mesh)
	return model

static func _box(x: float, y: float, z: float) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = Vector3(x, y, z)
	return box

## Ein länglicher runder Körper: Zwetschgen und Schupfnudeln, die Enden zeigen nach ±Y
static func _oval(width: float, length: float) -> SphereMesh:
	var oval := SphereMesh.new()
	oval.radius = width / 2.0
	oval.height = length
	oval.radial_segments = 8
	oval.rings = 4
	return oval

## Ein Stück Zwetschgendatschi auf Papier, die Früchte liegen in Reihen wie Dachziegel. Das Original kommt ohne Streusel aus
static func _datschi() -> Node3D:
	var parts := [[_box(0.23, 0.003, 0.17), Vector3(0, -0.019, 0), "e4dfd3"], [_box(0.2, 0.025, 0.14), Vector3(0, -0.005, 0), "bd8f4e"]]
	var plum := _oval(0.026, 0.044)
	for i in 8:
		for k in 3:
			parts.append([plum, Transform3D(Basis.from_euler(Vector3(PI / 2.0 - 0.3, 0, 0)).scaled(Vector3(1, 0.6, 1)), Vector3(-0.087 + i * 0.025, 0.011, -0.044 + k * 0.044)), ["64203a", "7c2c3c", "531a35"][(i + k * 2) % 3]])
	var piece := _model("Datschi", parts)
	piece.set_meta("width", 0.23)
	return piece

## Eine Obststeige voller Zwetschgen, die Bretter mit Fugen
static func _crate() -> Node3D:
	var parts := [[_box(0.5, 0.11, 0.34), Vector3(0, -0.045, 0), "24142c"]]  # was man durch die Fugen von den unteren sieht
	for s: float in [-1.0, 1.0]:
		for i in 2:
			parts.append([_box(0.525, 0.066, 0.011), Vector3(0, -0.07 + i * 0.081, s * 0.18), ["a3845a", "937449"][int(s > 0.0) ^ i]])
			parts.append([_box(0.011, 0.066, 0.36), Vector3(s * 0.257, -0.07 + i * 0.081, 0), ["9a7b50", "a3845a"][i]])
			parts.append([_box(0.028, 0.17, 0.028), Vector3(s * 0.238, -0.02, (i - 0.5) * 0.32), "8a6c44"])
	var plum := _oval(0.036, 0.048)
	for i in 12:
		for k in 8:
			var n := i * 8 + k
			parts.append([plum, Transform3D(Basis.from_euler(Vector3(PI / 2.0 + sin(n * 2.1) * 0.5, n * 2.4, 0)), Vector3(-0.225 + i * 0.041, 0.024 + sin(n * 1.7) * 0.009, -0.147 + k * 0.042)),
				["3a2147", "472a50", "2e1c42"][n * 7 % 3]])
	var crate := _model("Kiste", parts)
	crate.set_meta("width", 0.525)
	return crate

## Etwas auf den Boden stellen, sein +Z zeigt nach look. An den Kasten size stößt jeder, Passanten schauen in Brusthöhe
## und brauchen eine höhere, unsichtbare Wand
func _put_up(model: Node3D, size: Vector3, at: Vector2, look: Vector2) -> Node3D:
	for layer: int in [1, Furniture.SHY]:
		var body := StaticBody3D.new()
		body.collision_layer = layer
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(size.x, size.y if layer == 1 else Furniture.CHEST, size.z)
		shape.position.y = shape.shape.size.y / 2.0
		body.add_child(shape)
		model.add_child(body)
	model.position = Terrain.on(at.x, at.y)
	model.rotation.y = atan2(look.x, look.y)
	main.add_child(model)
	return model

## Der Tisch vor der Bäckerei mit einem Blech Datschi. Rechts daneben ist Platz für das einzelne Stück
static func _table() -> Node3D:
	var parts := [[_box(1.0, 0.03, 0.5), Vector3(0, 0.765, 0), "cfc4ae"], [_box(0.62, 0.012, 0.4), Vector3(-0.14, 0.786, 0), "2b2d30"], [_box(0.58, 0.022, 0.36), Vector3(-0.14, 0.8, 0), "bd8f4e"]]
	for x: float in [-0.46, 0.46]:
		for z: float in [-0.21, 0.21]:
			parts.append([_box(0.04, 0.75, 0.04), Vector3(x, 0.375, z), "b7a98d"])
	var plum := _oval(0.026, 0.044)
	for i in 21:
		for k in 8:
			parts.append([plum, Transform3D(Basis.from_euler(Vector3(PI / 2.0 - 0.3, 0, 0)).scaled(Vector3(1, 0.6, 1)), Vector3(-0.4 + i * 0.026, 0.814, -0.154 + k * 0.044)), ["64203a", "7c2c3c", "531a35"][(i + k * 2) % 3]])
	return _model("Tisch", parts)

## Der Stand der Marktfrau: Tisch mit einer Pfanne Schupfnudeln, darüber ein gestreiftes Dach mit Schild, damit man ihn
## von weitem findet. +Z zeigt zu den Kunden
static func _booth() -> Node3D:
	var parts := [[_box(1.3, 0.55, 0.012), Vector3(0, 0.6, 0.3), "33543f"]]  # Tuch zu den Kunden hin
	for i in 4:
		parts.append([_box(1.36, 0.03, 0.148), Vector3(0, 0.885, -0.225 + i * 0.15), ["7a5a3c", "856544", "72533a"][i % 3]])
	const SLOPE := 0.28  # Neigung des Dachs, vorn ist es höher
	for x: float in [-0.66, 0.66]:
		for z: float in [-0.27, 0.27]:
			var high := 2.2 + (z + 0.2) * tan(SLOPE)
			parts.append([_box(0.05, high, 0.05), Vector3(x, high / 2.0, z), "6b4e34"])
	var slope := Basis(Vector3.RIGHT, -SLOPE)
	for i in 8:
		parts.append([_box(0.22, 0.015, 1.55), Transform3D(slope, Vector3(-0.77 + i * 0.22, 2.2, -0.2)), ["e6e0d0", "3f6b4c"][i % 2]])
	parts.append([_box(1.76, 0.2, 0.012), Vector3(0, 2.33, 0.56), "e6e0d0"])
	var pan := CylinderMesh.new()
	pan.top_radius = 0.26
	pan.bottom_radius = 0.22
	pan.height = 0.06
	parts.append([pan, Vector3(-0.3, 0.93, 0), "26282a"])
	var noodle := _oval(0.022, 0.085)
	for i in 70:
		var far := 0.22 * sqrt((i + 0.5) / 70.0)
		parts.append([noodle, Transform3D(Basis.from_euler(Vector3(PI / 2.0 + sin(i * 2.3) * 0.35, i * 1.7, 0)), Vector3(-0.3 + cos(i * 2.4) * far, 0.985 - far * 0.09, sin(i * 2.4) * far)),
			["c99a4a", "b98538", "d3a95c"][i % 3]])
	var stand := _model("Marktstand", parts)
	var board := Label3D.new()
	board.text = "Schupfnudeln"
	board.font_size = 96
	board.pixel_size = 0.0016
	board.modulate = Color("2c4a36")
	board.outline_size = 0
	board.shaded = true
	board.double_sided = false
	board.position = Vector3(0, 2.33, 0.568)
	stand.add_child(board)
	return stand
