class_name Lod2Import
## Baut die Häuser aus amtlichen 3D-Gebäuden (CityGML, LoD2) der Bayerischen Vermessungsverwaltung.
## Das Ergebnis liegt fertig in res://assets/stadt/haeuser, das Spiel braucht die großen Quelldateien also nicht.
## Liegen sie in res://daten/lod2 und hat sich etwas geändert, werden die Häuser beim Start neu gebaut.
## Fenster, Gauben, Kamine und Farben stehen nicht in den Daten. Bekannte Häuser beschreibt res://daten/fassaden.json. Dächer, Gauben,
## Kamine und manche Geschosszahl kommen aus daecher.json, vermessen im Luftbild (werkzeuge/dachdaten.py), die Läden aus OpenStreetMap.
## Es gilt: Foto vor OpenStreetMap vor Messung vor Schätzung. Alles andere wird passend ergänzt.

const FOLDER := "res://daten/lod2"
const BAKED := "res://assets/stadt/haeuser"
const KNOWN := "res://daten/fassaden.json"
const MEASURED := "res://assets/stadt/daecher.json"
const VERSION := 11  # erhöhen, wenn sich das Ergebnis ändert, sonst bleiben die alten Häuser stehen
const SOURCES := [KNOWN, MEASURED, "res://assets/stadt/stadt.json", "res://assets/stadt/boden_sdf.png", "res://assets/stadt/gelaende.res"]
const VIEW := 900.0  # so weit rund um das Spielgebiet stehen Häuser
# ETRS89/UTM32 -> Spielkoordinaten (Ursprung Rathausplatz, inklusive Meridiankonvergenz)
const E0 := 640566.823
const N0 := 5359049.318
const M := [0.99798338, 0.02471939, -0.02478216, 0.99981858]
const COLORS := ["f1e3c2", "e9cf9b", "ebc8ab", "e6cabd", "d3d8bf", "cbd1d3", "f3efe6", "dccfb0", "dfb482", "efdfb8", "e4d9cb", "f2e8d3"]
const COLORS_MODERN := ["e4dccb", "d9d4c8", "dcc7af", "ebe4d6"]
const COLORS_PUBLIC := ["f1e3c2", "efd9a8", "f3efe6", "e9c98b"]
const ROOFS := ["b0563a", "a65138", "984a36", "b8603f", "a5573f", "8c4a38"]
const GRAVEL := Color("8f9296")
const METAL := Color("8b9a96")
const COVERS := {ziegel = 1, blech = 2, kupfer = 2, kies = 3, bitumen = 4, gruen = 5}  # wie in dach.gdshader, 0 = nach der Neigung
const SHUTTERS := ["5a7560", "7d5f4c", "8e3b34"]  # Klappläden: grün, braun, rot, wie in fassade.gdshader
const STONE := Color("b9a98a")
const TRIM := Color("e6dfd0")
const CELL := 100.0  # Kantenlänge der Netze, in die die Häuser zusammengefasst werden
const GRID := 16.0   # Raster für die Suche nach Nachbarhäusern
# Nutzung nach dem Liegenschaftskataster
const CHURCHES := [3041, 3042, 3043, 3045]
const SHEDS := [2461, 2463, 2513, 2523]  # Parkhaus, Garage, Pumpwerk, Umformer
const CANOPY := 1610
const BRIDGE := 1800

class House:
	var id := ""       # amtliche Nummer
	var data := {}     # Eintrag aus daecher.json, leer = nicht vermessen
	var walls := []    # [[Außenring, Löcher], ...]
	var roofs := []    # [[Außenring, Löcher, Nummer der Fläche], ...]
	var plans: Array[PackedVector2Array] = []  # Grundriss (x, z)
	var use := 0
	var is_building := true  # false: Bauwerk wie Überdachung, Mauer oder Brücke
	var ground := INF  # Unterkante der Wände
	var foot := 0.0    # so weit reichen die Wände wirklich hinunter, bis unter das Gelände
	var top := -INF
	var centre := Vector2.ZERO
	var index := 0
	var dice := 0  # fester Zufallswert
	var tint := Color.WHITE
	var tile := Color.WHITE
	var style := 1
	var base := Color.WHITE   # Putz im Erdgeschoss
	var frame := Color(1, 1, 1, 0)  # Rahmen um die Fenster, durchsichtig = keiner
	var spacing := 2.8  # Abstand der Fensterachsen
	var floors := 0     # Zahl der Geschosse, 0 = nach Höhe
	var shutter := -1   # Farbe der Klappläden
	var dormers := -1   # Zahl der Gauben je Dachseite, -1 = nach Zufall
	var flags := 0      # 1 Quader, 2 Putzstreifen, 4 Verdachung, 8 dunkle Fenster, 16 Tor, 32 Bögen unten, 64 Bögen oben
	var glass := 8      # Fenstergröße in Achteln
	var ribs := INF     # höhere Wände bekommen Lisenen statt Fenster
	var bays := 0       # Zahl der Erker
	var crest := ""     # Giebelaufsatz: treppe oder schweif
	var main: Front     # Schauseite
	var main_cover := -2  # Platz der Hauptdachfläche in der Palette, wenn ihre Farbe vom Foto kommt

	func is_canopy() -> bool:
		return not is_building and use == CANOPY

	## Platz einer Dachfläche in der Palette, -1 = nicht vermessen
	func cover(face: int) -> int:
		var all: Variant = data.get("f", -1)
		return int(all[face]) if all is Array else int(all)

class Front:
	var normal: Vector3
	var along: Vector3
	var plane := 0.0   # Abstand der Wand vom Ursprung entlang der Normalen
	var from := INF
	var to := -INF
	var eaves := 0.0
	var gable := false
	var parts := []  # [[Außenring, Löcher, Nachbar davor?], ...]

## Geneigte Dachfläche mit eigenen Koordinaten: u entlang der Traufe, bergauf gesehen nach rechts, v waagrecht bergauf
class Slope:
	var face := 0
	var normal: Vector3
	var out: Vector3     # waagrecht bergab
	var along: Vector3
	var corner: Vector3  # Nullpunkt: Ecke unten links
	var rise := 0.0      # Steigung
	var height := -INF   # First über Traufe
	var outline: PackedVector2Array
	var holes := []
	var eaves: Array[PackedVector3Array] = []
	var color: Color

	func at(u: float, v: float, above := 0.0) -> Vector3:
		return corner + along * u - out * v + Vector3.UP * (v * rise + above)

	## Liegt das Rechteck ganz auf der Fläche?
	func holds(u: float, v: float, width: float, depth: float) -> bool:
		var box := PackedVector2Array()
		for p: Vector3 in [at(u - width / 2.0, v), at(u + width / 2.0, v), at(u + width / 2.0, v + depth), at(u - width / 2.0, v + depth)]:
			box.append(Vector2(p.x, p.z))
		return Geometry2D.clip_polygons(box, outline).is_empty() and holes.all(func(hole): return Geometry2D.intersect_polygons(box, hole).is_empty())

var _houses: Array[House] = []
var _grid := {}
var _cells := {}
var _map: Image
var _facts := {}  # Nummer des Hauses -> Eintrag aus fassaden.json
var _shops := {}  # Nummern der Häuser mit Laden oder Lokal
var _palette := []  # [[Deckung, Farbe], ...] aus daecher.json
var _count := 0
# Für den Selbsttest: größere Häuser im Spielgebiet, wie viele davon vermessen sind, und je Haus mit gezählten Gauben
# die Zahl auf dem Foto und die im Luftbild
var _large := 0
var _seen := 0
var _hits := PackedInt32Array()

## Häuser laden und bei Bedarf vorher neu bauen. Gibt ihre Zahl zurück.
static func run(city: City) -> int:
	var sources := {}
	if DirAccess.dir_exists_absolute(FOLDER):
		for file in DirAccess.get_files_at(FOLDER):
			if file.get_extension().to_lower() in ["gml", "xml"]:
				sources[file.get_basename()] = FOLDER + "/" + file
	var scenes := {}
	for file in ResourceLoader.list_directory(BAKED):
		if file.ends_with(".scn"):
			scenes[file.get_basename()] = load(BAKED + "/" + file).instantiate()
	if not sources.is_empty():
		_rebuild(city, sources, scenes)
	var amount := 0
	for id: String in scenes:
		city.add_child(scenes[id])
		amount += int(scenes[id].get_meta("haeuser"))
		for part: MeshInstance3D in scenes[id].get_children():
			city.paint(part)
			var box := part.get_aabb()
			if City.AREA.grow(5).intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)):
				city.solid(part)
	print("%d amtliche Gebäude geladen" % amount)
	return amount

## Kacheln neu bauen, deren Angaben sich seit dem letzten Mal geändert haben
static func _rebuild(city: City, sources: Dictionary, scenes: Dictionary) -> void:
	var stamp := (str(VERSION) + "".join(SOURCES.map(func(path): return FileAccess.get_md5(path)))).md5_text()
	var old := sources.keys().filter(func(id): return not scenes.has(id) or scenes[id].get_meta("stand", "") != stamp)
	if old.is_empty():
		return
	print("Baue die Häuser neu, das dauert etwa eine halbe Minute: %s" % ", ".join(old))
	Terrain.load_data()
	var map := (load("res://assets/stadt/boden_sdf.png") as Texture2D).get_image()
	var measured := _measurements()
	var builders: Array[Lod2Import] = []
	for id in old:
		builders.append(Lod2Import.new())
	var job := WorkerThreadPool.add_group_task(func(i: int): builders[i]._prepare(sources[old[i]], city.data, map, measured), old.size())
	WorkerThreadPool.wait_for_group_task_completion(job)
	DirAccess.make_dir_recursive_absolute(BAKED)
	for i in old.size():
		if scenes.has(old[i]):
			scenes[old[i]].free()
		scenes[old[i]] = builders[i]._finish(stamp)
		var packed := PackedScene.new()
		packed.pack(scenes[old[i]])
		ResourceSaver.save(packed, "%s/%s.scn" % [BAKED, old[i]], ResourceSaver.FLAG_COMPRESS)

static func to_local(e: float, n: float) -> Vector2:
	var de := e - E0
	var dn := n - N0
	return Vector2(M[0] * de + M[1] * dn, M[2] * de + M[3] * dn)  # Ost, Nord

## Alles, was rechnet. Läuft je Kachel in einem eigenen Thread.
func _prepare(path: String, data: Dictionary, map: Image, measured: Dictionary) -> void:
	_map = map
	_palette = measured.palette
	_parse(path)
	for house in _houses:
		house.data = measured.haeuser.get(house.id, {})
	_measure()
	_fill_grid()
	var known := _known()
	_assign(known.haeuser, known.get("gebiete", []), data.laeden)
	var landmarks := []  # von Hand gebaute Wahrzeichen nicht doppelt zeigen
	for area in data.auslassen:
		var poly := PackedVector2Array()
		for p in area:
			poly.append(Vector2(p[0], -p[1]))
		landmarks.append_array(Geometry2D.offset_polygon(poly, 2.0))
	for house in _houses:
		if not City.AREA.grow(VIEW).has_point(house.centre) or landmarks.any(func(poly): return Geometry2D.is_point_in_polygon(house.centre, poly)):
			continue
		if not house.is_building and house.use == BRIDGE:
			continue
		_count += 1
		if house.is_canopy():
			_canopy(house)
			continue
		_design(house)
		var fronts := _fronts(house)
		_choose_main(house, fronts)
		for front in fronts:
			_facade(house, front)
		var slopes: Array[Slope] = []
		for r in house.roofs:
			var slope := _roof(house, r)
			if slope and house.style != 0 and City.AREA.grow(60).has_point(house.centre):
				_eaves(house, slope)
				slopes.append(slope)
		_dormers(house, slopes)
		_chimneys(house, slopes)
		if house.is_building and house.top - house.ground > 5.0 and City.AREA.has_point(house.centre) and house.plans.reduce(func(sum, plan): return sum + _area(plan), 0.0) > 45.0:
			_large += 1
			_seen += int(house.data.has("f"))
	for key: Vector2i in _cells:
		for id: String in _cells[key]:
			_cells[key][id].index()

## Netze anlegen, das darf nur der Hauptthread
func _finish(stamp: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Haeuser"
	var blank := {}
	for key: Vector2i in _cells:
		var mesh := ArrayMesh.new()
		for id: String in _cells[key]:
			_cells[key][id].commit(mesh)
			if not blank.has(id):  # nur der Name zählt, City.paint setzt danach den Shader
				blank[id] = StandardMaterial3D.new()
				blank[id].resource_name = id
			mesh.surface_set_material(mesh.get_surface_count() - 1, blank[id])
		var part := MeshInstance3D.new()
		part.name = "Block_%d_%d" % [key.x, key.y]
		part.mesh = mesh
		root.add_child(part)
		part.owner = root
	root.set_meta("haeuser", _count)
	root.set_meta("gross", _large)
	root.set_meta("vermessen", _seen)
	root.set_meta("gauben", _hits)
	root.set_meta("stand", stamp)
	return root

# ---------------------------------------------------------------- Einlesen

## Liste der bekannten Häuser. Ein Tippfehler darin kostet nur die Farben, nicht die ganze Stadt.
static func _known() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(KNOWN))
	if data is Dictionary and data.get("haeuser") is Array:
		return data
	push_error("%s ist nicht lesbar, alle Häuser bekommen geschätzte Farben" % KNOWN)
	return {"haeuser": []}

## Aus der Luft vermessene Dächer. Fehlt die Datei, sehen die Häuser aus wie ohne Messung.
static func _measurements() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MEASURED))
	if data is Dictionary and data.get("haeuser") is Dictionary:
		return data
	push_error("%s ist nicht lesbar, alle Dächer werden geschätzt" % MEASURED)
	return {"palette": [], "haeuser": {}}

func _parse(path: String) -> void:
	var xml := XMLParser.new()
	if xml.open(path) != OK:
		push_error("LoD2: %s laesst sich nicht oeffnen" % path)
		return
	var house: House
	var kind := ""
	var face := 0  # zählt die Dachflächen wie daecher.json
	var outer := PackedVector3Array()
	var holes := []
	var ring := PackedVector3Array()
	var in_hole := false
	var reading := ""
	while xml.read() == OK:
		match xml.get_node_type():
			XMLParser.NODE_ELEMENT:
				var tag := xml.get_node_name().get_slice(":", xml.get_node_name().get_slice_count(":") - 1)
				match tag:
					"Building":
						house = House.new()
						house.id = xml.get_named_attribute_value_safe("gml:id").rsplit("_", true, 1)[-1]
						face = 0
					"WallSurface", "RoofSurface", "GroundSurface", "OuterCeilingSurface", "ClosureSurface": kind = tag
					"Polygon":
						outer = PackedVector3Array()
						holes = []
					"interior": in_hole = true
					"LinearRing": ring = PackedVector3Array()
					"posList", "pos", "function": reading = tag
			XMLParser.NODE_TEXT:
				if reading == "function" and house:  # zum Beispiel 31001_3041: Gebäude, Kirche
					house.is_building = xml.get_node_data().begins_with("31001")
					house.use = xml.get_node_data().get_slice("_", 1).to_int()
				elif reading in ["posList", "pos"]:
					var f := xml.get_node_data().split_floats(" ", false)
					for i in range(0, f.size() - 2, 3):
						var p := to_local(f[i], f[i + 1])
						ring.append(Vector3(p.x, f[i + 2] - Terrain.SEA, -p.y))
			XMLParser.NODE_ELEMENT_END:
				var tag := xml.get_node_name().get_slice(":", xml.get_node_name().get_slice_count(":") - 1)
				match tag:
					"posList", "pos", "function": reading = ""
					"interior": in_hole = false
					"LinearRing":
						if ring.size() > 1 and ring[0].distance_to(ring[-1]) < 0.002:
							ring.remove_at(ring.size() - 1)
						if in_hole: holes.append(ring)
						else: outer = ring
					"Polygon":
						if outer.size() >= 3 and house:
							match kind:
								"WallSurface": house.walls.append([outer, holes])
								"RoofSurface":  # senkrechte Dachflächen sind in Wirklichkeit Wände
									(house.walls if absf(_normal_raw(outer).normalized().y) < 0.02 else house.roofs).append([outer, holes, face])
									face += 1
								"GroundSurface": house.plans.append(_flat(outer))
					"Building":
						if not house.walls.is_empty() and not house.roofs.is_empty():
							house.index = _houses.size()
							_houses.append(house)
						house = null

static func _area(ring: PackedVector2Array) -> float:
	var sum := 0.0
	for i in ring.size():
		sum += ring[i].cross(ring[(i + 1) % ring.size()])
	return absf(sum) / 2.0

static func _flat(ring: PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in ring:
		out.append(Vector2(p.x, p.z))
	return out

## Höhen und Mittelpunkte bestimmen. Die Wände reichen danach bis unter das Gelände, damit nirgends ein Spalt bleibt.
func _measure() -> void:
	for house in _houses:
		for w in house.walls:
			for p: Vector3 in w[0]:
				house.ground = minf(house.ground, p.y)
		var n := 0
		for r in house.roofs:
			for p: Vector3 in r[0]:
				house.top = maxf(house.top, p.y)
				house.centre += Vector2(p.x, p.z)
				n += 1
		house.centre /= n
		house.dice = absi(hash(Vector2i(house.centre * 10.0)))
		house.foot = house.ground
		for plan in house.plans:
			for p in plan:
				house.foot = minf(house.foot, Terrain.height(p.x, p.y))
		house.foot -= 0.4
		for w in house.walls:
			var ring: PackedVector3Array = w[0]
			for i in ring.size():
				if ring[i].y < house.ground + 0.05:
					ring[i].y = house.foot
			w[0] = ring

## Grundrisse in ein Raster eintragen, damit Nachbarhäuser schnell gefunden werden
func _fill_grid() -> void:
	for i in _houses.size():
		for plan in _houses[i].plans:
			var box := Rect2(plan[0], Vector2.ZERO)
			for p in plan:
				box = box.expand(p)
			for x in range(floori(box.position.x / GRID), floori(box.end.x / GRID) + 1):
				for y in range(floori(box.position.y / GRID), floori(box.end.y / GRID) + 1):
					_grid.get_or_add(Vector2i(x, y), []).append([i, plan])

func _house_at(at: Vector2) -> int:
	for entry in _grid.get(Vector2i((at / GRID).floor()), []):
		if Geometry2D.is_point_in_polygon(at, entry[1]):
			return entry[0]
	return -1

## Bekannte Fassaden und Läden den Häusern zuordnen. Ein Laden ist oft an der Tür eingetragen, also knapp vor dem Haus.
func _assign(known: Array, areas: Array, shops: Array) -> void:
	for area: Dictionary in areas:  # Siedlungen mit einheitlichen Häusern
		var ring := PackedVector2Array()
		for p: Array in area.umriss:
			ring.append(Vector2(p[0], -p[1]))
		for house in _houses:
			if Geometry2D.is_point_in_polygon(house.centre, ring):
				_facts[house.index] = area
	for entry: Dictionary in known:
		var house := _house_at(Vector2(entry.ort[0], -entry.ort[1]))
		if house >= 0:
			_facts[house] = entry
	for p: Array in shops:
		var at := Vector2(p[0], -p[1])
		var house := _house_at(at)
		for i in 16:
			if house >= 0:
				break
			house = _house_at(at + Vector2.from_angle(TAU * i / 8.0) * (1.5 if i < 8 else 3.5))
		_shops[house] = true

## Steht an dieser Stelle ein anderes Haus, das mindestens so hoch ist?
func _covered(at: Vector2, own: int, height := 5.0) -> bool:
	for entry in _grid.get(Vector2i((at / GRID).floor()), []):
		if entry[0] != own and not _houses[entry[0]].is_canopy() and _houses[entry[0]].top > _houses[own].ground + height and Geometry2D.is_point_in_polygon(at, entry[1]):
			return true
	return false

## Liegt vor der Wand eine Straße oder ein Platz? Sonst ist es eine Hofseite.
func _at_street(from: Vector2, out: Vector2, own: int) -> bool:
	for away: float in [1.5, 3.0, 5.0, 7.5, 10.0]:
		var p := from + out * away
		if _covered(p, own):
			return false
		var pixel := Vector2i((p - City.AREA.position) / City.AREA.size * Vector2(_map.get_size()))
		if not Rect2i(Vector2i.ZERO, _map.get_size()).has_point(pixel):
			return true
		var c := _map.get_pixelv(pixel)
		if c.r > 0.5 or c.g > 0.5:
			return true
	return false

# ---------------------------------------------------------------- Gestaltung

## Putz, Ziegel, Fassadentyp und Zierrat: bekannte Häuser aus der Liste, sonst nach Nutzung, Läden und Zufall.
## Die Anteile beim Zufall stammen aus den rund 470 bekannten Häusern.
func _design(house: House) -> void:
	var pick := func(list: Array) -> Color: return Color(list[house.dice / 7 % list.size()])
	var luck := func(salt: int) -> float: return absi(hash(house.dice + salt)) % 1000 / 1000.0
	var flat := 0.0
	var area := 0.0
	var covers := {}  # Platz in der Palette -> Größe der steilen Dachflächen
	for r in house.roofs:
		var n := _normal_raw(r[0])
		area += absf(n.y)
		if absf(n.normalized().y) > 0.985:
			flat += absf(n.y)
		elif absf(n.normalized().y) < 0.945:
			covers[house.cover(r[2])] = covers.get(house.cover(r[2]), 0.0) + absf(n.y)
	house.tint = pick.call(COLORS)
	house.tile = Color(ROOFS[house.dice / 31 % ROOFS.size()])
	if not house.is_building:
		house.style = 0
		house.tint = STONE
	elif house.use in SHEDS or house.top - house.ground < 4.0:
		house.style = 0
	elif house.use in CHURCHES:
		house.style = 5
		house.tint = Color("f1ebdc")
	elif flat > area * 0.7 and area * 0.5 > 350.0:
		house.style = 3
		house.tint = pick.call(COLORS_MODERN)
	else:
		house.style = 2 if _shops.has(house.index) else 1
		if house.use >= 3000 and house.use < 4000:
			house.style = 1
			house.tint = pick.call(COLORS_PUBLIC)
	if house.style in [1, 2, 3]:
		house.tint = Color(house.data.get("w", house.tint.to_html(false)))
	house.floors = int(house.data.get("s", 0))
	house.spacing = 2.1 if house.style == 3 else 2.5 + 0.7 * luck.call(1)
	var fact: Dictionary = _facts.get(house.index, {})
	if fact.is_empty():
		if house.style in [1, 2]:
			house.flags = (1 if luck.call(2) < 0.12 else (2 if luck.call(2) < 0.25 else 0)) + (4 if luck.call(3) < 0.4 else 0) + (8 if luck.call(4) < 0.27 else 0)
			if luck.call(5) < 0.6:
				house.frame = house.tint.lerp(Color("f4efe4"), 0.72)
			if house.style == 1 and luck.call(6) < 0.2:
				house.shutter = int(luck.call(7) * 3.0)
		house.base = house.tint
		return
	house.tint = Color(fact.get("farbe", house.tint.to_html(false)))
	if fact.has("dach"):
		house.tile = Color(fact.dach)
		for place: int in covers:
			if covers[place] > covers.get(house.main_cover, 0.0):
				house.main_cover = place
	if not fact.has("umriss") or house.style in [1, 2, 3]:  # Schuppen und Kirchen in einer Siedlung bleiben, was sie sind
		house.style = int(fact.get("stil", house.style))
	house.base = Color(fact.get("eg", house.tint.to_html(false)))
	if fact.has("rahmen"):
		house.frame = Color(fact.rahmen)
	if fact.has("laeden"):
		var best := INF
		for i in SHUTTERS.size():
			var a := Color(SHUTTERS[i])
			var b := Color(fact.laeden)
			var off := Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()
			if off < best:
				best = off
				house.shutter = i
	house.floors = int(fact.get("geschosse", house.floors))
	if house.floors > 7:  # mehr passt nicht in CUSTOM1. Dann entscheidet die Traufhöhe, hier wie im Shader
		house.floors = 0
	house.dormers = int(fact.get("gauben", -1))
	house.glass = clampi(roundi(fact.get("fenster", 1.0) * 8.0), 1, 15)
	house.ribs = fact.get("lisenen_ab", INF)
	house.bays = int(fact.get("erker", 0))
	house.crest = fact.get("giebelform", "")
	for pair in [["quader", 1], ["verdachung", 4], ["dunkle_fenster", 8], ["tor", 16], ["bogen", 32], ["rundbogenfenster", 64]]:
		if fact.get(pair[0], false):
			house.flags += pair[1]

## Schauseite bekannter Häuser und Abstand der Fenster aus der gezählten Achsenzahl. Welche Wand auf dem Foto war, steht
## nicht dabei: Es muss eine Straßenseite sein, auf der die Fenster einen vernünftigen Abstand bekommen, möglichst mit
## passendem Giebel. Bei großen Bauten gibt "blick" die Richtung vor.
func _choose_main(house: House, fronts: Array[Front]) -> void:
	var fact: Dictionary = _facts.get(house.index, {})
	if fact.is_empty():
		return
	var axes := int(fact.get("achsen", 0))
	var look := Vector2(fact.blick[0], -fact.blick[1]) if fact.has("blick") else Vector2.ZERO
	var best := 0.0
	for front in fronts:
		var length := front.to - front.from
		var step := length / axes if axes > 0 else house.spacing
		var out := Vector2(front.normal.x, front.normal.z)
		if step < 1.7 or step > 4.6 or length < 4.0 or front.eaves - house.ground < 4.0 or look != Vector2.ZERO and out.dot(look) < 0.9:
			continue
		var at := front.along * (front.from + front.to) / 2.0 + front.normal * front.plane
		var score := length * (3.0 if _at_street(Vector2(at.x, at.z), out, house.index) else 1.0) * (2.0 if front.gable == fact.get("giebel", false) else 1.0)
		if score > best:
			best = score
			house.main = front
			house.spacing = step

## Wandstücke derselben Ebene zu Fassaden zusammenfassen
func _fronts(house: House) -> Array[Front]:
	var base := Vector3(house.centre.x, 0, house.centre.y)  # nah am Haus rechnen, sonst schadet jede Winkelabweichung
	var pieces := []
	for w in house.walls:
		var n := _normal_raw(w[0]).normalized()
		if absf(n.y) > 0.5:
			continue
		n = Vector3(n.x, 0, n.z).normalized()
		var span := _span(w[0], base, Vector3.UP.cross(n))
		pieces.append([span.x, n, w[0], w[1]])
	pieces.sort_custom(func(a, b): return a[0] < b[0])
	var fronts: Array[Front] = []
	for piece in pieces:
		var ring: PackedVector3Array = piece[2]
		var front: Front
		for f in fronts:
			if f.normal.dot(piece[1]) > 0.9998 and absf((ring[0] - base).dot(f.normal) - f.plane) < 0.05 and _span(ring, base, f.along).x < f.to + 0.3:
				front = f
				break
		if front == null:
			front = Front.new()
			front.normal = piece[1]
			front.along = Vector3.UP.cross(front.normal)
			front.plane = (ring[0] - base).dot(front.normal)
			fronts.append(front)
		var span := _span(ring, base, front.along)
		front.from = minf(front.from, span.x)
		front.to = maxf(front.to, span.y)
		var top := -INF
		for p in ring:
			top = maxf(top, p.y)
		var hits := 0
		for t in [0.2, 0.5, 0.8]:
			var p := base + front.along * lerpf(span.x, span.y, t) + front.normal * (front.plane + 0.7)
			hits += int(_covered(Vector2(p.x, p.z), house.index, maxf(4.5, (top - house.ground) * 0.6)))
		front.parts.append([ring, piece[3], hits >= 2])
	for front in fronts:
		var widest := 0.0
		for part in front.parts:
			var edge := _top_edge(part[0], base, front.along)
			var width := (edge[4] - edge[0]) * (0.01 if part[2] else 1.0)
			if width > widest:
				widest = width
				front.eaves = minf(edge[1], edge[5])
				front.gable = edge[3] > front.eaves + 1.5
		front.from += base.dot(front.along)
		front.to += base.dot(front.along)
		front.plane += base.dot(front.normal)
	return fronts

static func _span(ring: PackedVector3Array, base: Vector3, along: Vector3) -> Vector2:
	var out := Vector2(INF, -INF)
	for p in ring:
		var u := (p - base).dot(along)
		out = Vector2(minf(out.x, u), maxf(out.y, u))
	return out

## Oberkante eines Wandstücks als [links, Höhe, First, Höhe, rechts, Höhe]
static func _top_edge(ring: PackedVector3Array, base: Vector3, along: Vector3) -> PackedFloat32Array:
	var span := _span(ring, base, along)
	var left := -INF
	var right := -INF
	var top := -INF
	for p in ring:
		var u := (p - base).dot(along)
		if u < span.x + 0.05: left = maxf(left, p.y)
		if u > span.y - 0.05: right = maxf(right, p.y)
		top = maxf(top, p.y)
	var peak := 0.0
	var n := 0
	for p in ring:
		if p.y > top - 0.05:
			peak += (p - base).dot(along)
			n += 1
	peak /= n
	# Zwischen zwei Giebeln liegt die Mitte tiefer, dann lieber keine Fenster oberhalb der Traufe
	var there := -INF
	for i in ring.size():
		var a := (ring[i] - base).dot(along)
		var b := (ring[(i + 1) % ring.size()] - base).dot(along)
		if minf(a, b) <= peak + 0.01 and maxf(a, b) >= peak - 0.01:
			there = maxf(there, lerpf(ring[i].y, ring[(i + 1) % ring.size()].y, clampf((peak - a) / (b - a), 0.0, 1.0) if absf(b - a) > 0.001 else 0.0))
	if there < top - 0.3:
		top = minf(left, right)
	return PackedFloat32Array([span.x, left, peak, top, span.y, right])

func _facade(house: House, front: Front) -> void:
	var length := front.to - front.from
	var at := front.along * (front.from + front.to) / 2.0 + front.normal * front.plane
	# Das Erdgeschoss beginnt am oberen Ende der Straße vor dem Haus, darunter zeigt sich am Hang der Sockel
	var low := INF
	var high := -INF
	for t in [0.08, 0.3, 0.5, 0.7, 0.92]:
		var p := front.along * lerpf(front.from, front.to, t) + front.normal * (front.plane + 0.8)
		var h := Terrain.height(p.x, p.z)
		low = minf(low, h)
		high = maxf(high, h)
	var foot := maxf(minf(high, low + 1.8), house.foot)
	var tall := front.eaves - foot
	var style := house.style
	if length < 1.6 or tall < 2.9:
		style = 0
	elif style in [2, 4] and (length < 3.4 or tall < 4.4 or not _at_street(Vector2(at.x, at.z), Vector2(front.normal.x, front.normal.z), house.index)):
		style = 1
	var axes := clampi(roundi(length / house.spacing), 1, 63) if length > 1.9 else 0
	var tool := _tool(house.centre, "Fassade")
	tool.set_custom(3, house.frame)
	var uv := func(p: Vector3) -> Vector2: return Vector2(p.dot(front.along) - front.from, p.y - foot)
	for part in front.parts:
		var edge := _top_edge(part[0], Vector3.ZERO, front.along)
		var tint := house.tint
		tint.a = ((0 if part[2] else style) * 16 + house.glass) / 255.0
		tool.set_custom(2, Color(house.base, (house.flags + (128 if edge[3] - foot > house.ribs else 0)) / 255.0))
		tool.set_custom(0, Color(edge[0] - front.from, edge[1] - foot, edge[2] - front.from, edge[3] - foot))
		tool.set_custom(1, Color(maxf(edge[4] - front.from, 0.01), edge[5] - foot, house.dice % 997 / 997.0, axes + 64 * house.floors + 512 * (house.shutter + 1)))
		tool.set_uv2(Vector2(length, tall))
		var tris := _faces(part[0], part[1], func(p: Vector3): return Vector2(p.dot(front.along), p.y))
		for side in [[edge[0], -0.01], [edge[4], 0.01]]:  # 1 cm in die Nachbarfassade ragen lassen, sonst blitzt es an der Naht durch
			var beside: Vector3 = front.along * (side[0] + side[1] * 15.0) + front.normal * (at.dot(front.normal) - 0.15)
			if _covered(Vector2(beside.x, beside.z), house.index):
				for i in tris.size():
					if absf(tris[i].dot(front.along) - side[0]) < 0.005:
						tris[i] += front.along * side[1]
		_add(tool, tris, front.normal, tint, uv)
		if front == house.main and style != 0 and not part[2] and edge[4] - edge[0] > length * 0.6:
			if house.crest != "" and front.gable:
				_crest(house, front, edge, uv)
			if house.bays > 0:
				_bays(house, front, edge, foot, tall, style, axes, uv)

## Höhe des Erdgeschosses, Zahl und Höhe der Obergeschosse. Muss mit fassade.gdshader übereinstimmen.
static func _storeys(house: House, tall: float, style: int) -> Vector3:
	var shop := style in [2, 4]
	var large := house.flags & 64 != 0 or house.glass > 8
	var first := 4.3 if shop else 3.5
	var count := floorf((tall - first - 0.35) / 3.25 + 0.42)
	var each := (tall - 0.35) / (house.floors + (0.30 if shop else 0.10))
	if house.floors > 1 and each > 2.4 and each < (8.5 if large else 5.0):
		count = house.floors - 1.0
		first = clampf(each * 1.3, 4.05, 5.2) if shop else clampf(each * 1.1, 2.9, 7.0 if large else 4.6)
	elif large and tall > 9.0:
		count = floorf(tall / 6.2 - 0.6)
		first = (tall - 0.35) / (count + 1.0)
	return Vector3(first, count, (tall - first - 0.35) / maxf(count, 1.0))

## Erker: ein Kasten vor den Obergeschossen. Vorne liegt dieselbe Fassade, dadurch sitzen die Fenster an der richtigen Stelle.
## Wo sie sitzen, ist nicht bekannt: einer kommt in die Mitte, zwei kommen symmetrisch nach außen.
func _bays(house: House, front: Front, edge: PackedFloat32Array, foot: float, tall: float, style: int, axes: int, uv: Callable) -> void:
	const DEEP := 0.62
	var pitch := (front.to - front.from) / axes
	var storeys := _storeys(house, tall, style)
	if storeys.y < 1.0 or axes < 2:
		return
	var spots := []  # [erste Achse, Zahl der Achsen]
	if house.bays > 1 and axes > 3:
		var side := maxi(0, roundi(axes * 0.22) - 1) if axes < 7 else 1
		spots = [[side, 1], [axes - 1 - side, 1]]
	else:
		var wide := 1 if axes < 5 else (2 if axes % 2 == 0 else (1 if pitch > 2.6 else 3))
		spots = [[(axes - wide + 1) / 2, wide]]
	var from := foot + storeys.x + 0.04
	var to := foot + storeys.x + storeys.z * storeys.y - 0.1
	if storeys.y > 2.5 and not front.gable:
		to -= storeys.z  # das oberste Geschoss bleibt frei
	var wall := front.normal * front.plane
	var out := front.normal * DEEP
	for spot in spots:
		var gap := minf(0.28, pitch * 0.11)
		var a: float = front.from + spot[0] * pitch + gap
		var b: float = front.from + (spot[0] + spot[1]) * pitch - gap
		if minf(_edge_height(edge, a), _edge_height(edge, b)) < to + 0.5:
			continue
		var at := func(u: float, y: float, deep: float) -> Vector3: return front.along * u + wall + front.normal * deep + Vector3.UP * y
		var tint := house.tint
		tint.a = (style * 16 + house.glass) / 255.0
		_add(_tool(house.centre, "Fassade"), PackedVector3Array([at.call(a, from, DEEP), at.call(b, from, DEEP), at.call(b, to, DEEP), at.call(a, from, DEEP), at.call(b, to, DEEP), at.call(a, to, DEEP)]), front.normal, tint, uv)
		tint.a = 8 / 255.0
		for side in [[a, -1.0], [b, 1.0]]:
			var u: float = side[0]
			_add(_tool(house.centre, "Fassade"), PackedVector3Array([at.call(u, from, 0.0), at.call(u, from, DEEP), at.call(u, to, DEEP), at.call(u, from, 0.0), at.call(u, to, DEEP), at.call(u, to, 0.0)]), front.along * side[1], tint, uv)
			_quad("Stein", house, [at.call(u, from, 0.0), at.call(u, from, DEEP), at.call(u, from - 0.5, 0.0)], front.along * side[1], TRIM)
			_quad("Dach", house, [at.call(u, to + 0.16, -0.02), at.call(u, to + 0.16, DEEP + 0.08), at.call(u, to + 0.55, -0.02)], front.along * side[1], Color("8b9a96"))
		_quad("Stein", house, [at.call(a, from, DEEP), at.call(b, from, DEEP), at.call(b, from - 0.5, 0.0), at.call(a, from - 0.5, 0.0)], (front.normal * 0.5 + Vector3.DOWN * DEEP).normalized(), TRIM)
		_box(house, at.call((a + b) / 2.0, to, DEEP / 2.0), front.along * ((b - a) / 2.0 + 0.08), out / 2.0 + front.normal * 0.08, 0.16, TRIM)
		_quad("Dach", house, [at.call(a - 0.08, to + 0.16, DEEP + 0.08), at.call(b + 0.08, to + 0.16, DEEP + 0.08), at.call(b, to + 0.55, -0.02), at.call(a, to + 0.55, -0.02)], (front.normal * 0.4 + Vector3.UP * 0.7).normalized(), Color("8b9a96"))

## Höhe der Wandoberkante an der Stelle u
static func _edge_height(edge: PackedFloat32Array, u: float) -> float:
	if u < edge[2]:
		return remap(clampf(u, edge[0], edge[2]), edge[0], edge[2], edge[1], edge[3]) if edge[2] - edge[0] > 0.01 else edge[3]
	return remap(clampf(u, edge[2], edge[4]), edge[2], edge[4], edge[3], edge[5]) if edge[4] - edge[2] > 0.01 else edge[3]

## Giebelaufsatz: eine Mauer, die in Stufen oder Schwüngen über die Dachkante ragt
func _crest(house: House, front: Front, edge: PackedFloat32Array, uv: Callable) -> void:
	const THICK := 0.34
	var line := PackedVector2Array()  # Oberkante von links nach rechts
	for side in 2:
		var u0: float = edge[0] if side == 0 else edge[4]
		var low: float = edge[1] if side == 0 else edge[5]
		var rise := edge[3] - low
		if rise < 1.5 or absf(edge[2] - u0) < 1.0:
			return
		var half := PackedVector2Array()
		if house.crest == "treppe":
			var steps := clampi(roundi(rise / 1.05), 3, 9)
			for k in steps:
				var y := low + rise * (k + 1) / steps + 0.3
				half.append_array([Vector2(lerpf(u0, edge[2], float(k) / steps), y), Vector2(lerpf(u0, edge[2], float(k + 1) / steps), y)])
		else:
			for k in 17:
				var t := k / 16.0
				half.append(Vector2(lerpf(u0, edge[2], t), low + rise * t + 0.28 + 0.62 * absf(sin(t * TAU)) + 0.5 * exp(-pow((1.0 - t) * absf(edge[2] - u0) / 0.7, 2.0))))
		if side == 1:
			half.reverse()
		line.append_array(half)
	var at := func(p: Vector2, deep: float) -> Vector3: return front.along * p.x + front.normal * (front.plane + deep) + Vector3.UP * p.y
	var tint := house.tint
	tint.a = 8 / 255.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		if b.x - a.x > 0.001:
			var low_a := Vector2(a.x, _edge_height(edge, a.x) - 0.2)
			var low_b := Vector2(b.x, _edge_height(edge, b.x) - 0.2)
			for deep: float in [0.05, 0.05 - THICK]:
				_add(_tool(house.centre, "Fassade"), PackedVector3Array([at.call(low_a, deep), at.call(low_b, deep), at.call(b, deep), at.call(low_a, deep), at.call(b, deep), at.call(a, deep)]), front.normal * signf(deep), tint, uv)
		var up := (front.along * (a.y - b.y) + Vector3.UP * (b.x - a.x)).normalized()
		_quad("Stein", house, [at.call(a, 0.05), at.call(b, 0.05), at.call(b, 0.05 - THICK), at.call(a, 0.05 - THICK)], up, TRIM)
	for end in [[line[0], edge[1], -1.0], [line[-1], edge[5], 1.0]]:
		var foot := Vector2(end[0].x, end[1] - 0.2)
		_quad("Stein", house, [at.call(foot, 0.05), at.call(end[0], 0.05), at.call(end[0], 0.05 - THICK), at.call(foot, 0.05 - THICK)], front.along * end[2], TRIM)

## Farbe einer Dachfläche: gemessen im Luftbild, sonst nach der Neigung geschätzt. Das Foto bestimmt nur die Hauptdachfläche,
## Anbauten mit anderer Deckung behalten ihre Farbe.
func _cover(house: House, face: int, up: float) -> Color:
	var place := house.cover(face)
	if place < 0:
		return _coded(GRAVEL if up > 0.985 else (METAL if up > 0.945 else house.tile), 0)
	return Color(house.tile, _tile(place).a) if place == house.main_cover else _tile(place)

func _tile(place: int) -> Color:
	return _coded(Color(_palette[place][1]), COVERS[_palette[place][0]])

## Die Deckung steckt in Alpha, siehe dach.gdshader. Das Viertel verhindert, dass beim Abrunden auf ganze Stufen die nächste herauskommt.
static func _coded(color: Color, cover: int) -> Color:
	return Color(color, (255.25 - cover) / 255.0)

## Dachfläche ins Netz setzen. Geneigte gibt sie zurück, dort kommen Traufe, Gauben und Kamine dazu.
func _roof(house: House, roof: Array) -> Slope:
	var ring: PackedVector3Array = roof[0]
	var n := _normal_raw(ring).normalized()
	n *= signf(n.y)
	if n.y < 0.02:
		return null
	var color := _cover(house, roof[2], n.y)
	_add(_tool(house.centre, "Dach"), _faces(ring, roof[1], func(p: Vector3): return Vector2(p.x, p.z)), n, color, func(_p: Vector3): return Vector2.ZERO)
	if n.y > 0.985:
		return null
	var slope := Slope.new()
	slope.face = roof[2]
	slope.normal = n
	slope.out = Vector3(n.x, 0, n.z).normalized()
	slope.along = Vector3.UP.cross(slope.out)
	slope.rise = sqrt(1.0 - n.y * n.y) / n.y
	slope.color = color
	slope.outline = _flat(ring)
	slope.holes = roof[1].map(_flat)
	slope.corner = ring[0]
	for p in ring:
		slope.height = maxf(slope.height, p.y)
		if p.y < slope.corner.y:
			slope.corner = p
	slope.height -= slope.corner.y
	slope.corner += slope.along * _span(ring, slope.corner, slope.along).x
	# Amtliche Umrisse haben oft Zwischenpunkte auf der Traufe, darum gerade Stücke erst zusammenfassen
	var edges := slope.eaves
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		if maxf(a.y, b.y) > slope.corner.y + 0.1 or a.distance_to(b) < 0.01 or absf((b - a).normalized().dot(slope.out)) > 0.2:
			continue
		if not edges.is_empty() and edges[-1][1].is_equal_approx(a) and edges[-1][0].direction_to(a).dot(a.direction_to(b)) > 0.999:
			edges[-1] = PackedVector3Array([edges[-1][0], b])
		else:
			edges.append(PackedVector3Array([a, b]))
	if edges.size() > 1 and edges[-1][1].is_equal_approx(edges[0][0]) and edges[-1][0].direction_to(edges[-1][1]).dot(edges[0][0].direction_to(edges[0][1])) > 0.999:
		edges[0] = PackedVector3Array([edges[-1][0], edges[0][1]])
		edges.pop_back()
	return slope

## Dachüberstand mit Rinne an der Traufe
func _eaves(house: House, slope: Slope) -> void:
	var over := slope.out * 0.36 + Vector3.DOWN * 0.36 * slope.rise
	var drop := Vector3.DOWN * 0.16
	var color := Color(slope.color, slope.color.a - 16 / 255.0)  # am Überstand erkennt der Selbsttest, wo die Fläche aufhört
	for edge in slope.eaves:
		var a := edge[0]
		var b := edge[1]
		if a.distance_to(b) < 1.2:
			continue
		_quad("Dach", house, [a, b, b + over, a + over], slope.normal, color)
		_quad("Stein", house, [a + over, b + over, b + over + drop, a + over + drop], slope.out, Color("9b9a95"))
		_quad("Stein", house, [a + over + drop, b + over + drop, b + drop, a + drop], Vector3.DOWN, TRIM)

## Gauben: auf der Schauseite so viele wie auf dem Foto, sonst die im Luftbild gefundenen. Der Zufall entscheidet nur, wo das Haus
## nicht vermessen oder die Dachfläche dafür zu schmal ist.
func _dormers(house: House, slopes: Array[Slope]) -> void:
	var found: Array = house.data.get("g", [])
	var narrow: Array = house.data.get("n", [])
	var sides := []  # Flächen, die in dieselbe Richtung fallen
	for slope in slopes:
		var same := sides.filter(func(side): return side[0].out.dot(slope.out) > 0.9)
		if same.is_empty():
			sides.append([slope])
		else:
			same[0].append(slope)
	var hit := []
	for side: Array in sides:
		var here := []  # [Dachfläche, Gaube]
		for slope: Slope in side:
			for g: Array in found:
				if int(g[0]) == slope.face:
					here.append([slope, g])
		if house.dormers >= 0 and (house.main == null or house.main.gable or side[0].out.dot(house.main.normal) > 0.7):
			if not house.data.is_empty() and side.any(func(slope): return slope.rise > 0.3 and slope.height > 2.0 and float(slope.face) not in narrow):
				if hit.is_empty() or absi(here.size() - house.dormers) < absi(hit[1] - hit[0]):
					hit = [house.dormers, here.size()]
			if here.size() != house.dormers:
				_spread(house, side, here)
				continue
		for pair in here:
			var g: Array = pair[1]
			_dormer(house, pair[0], g[1], g[2], g[3], g[4], int(g[5]) == 1, _tile(int(g[6])) if g.size() > 6 else pair[0].color)
		if house.dormers < 0 and house.style in [1, 2, 4, 6] and house.dice % 100 < 62:
			for slope: Slope in side:
				if house.data.is_empty() or float(slope.face) in narrow:
					for i in slope.eaves.size():
						if _roomy(slope, i):
							var length := slope.eaves[i][0].distance_to(slope.eaves[i][1])
							_row(house, slope, i, int((length - 1.4) / 3.7), 3.7, [], true)
	_hits.append_array(PackedInt32Array(hit))

## Reicht die Traufe für eine Reihe Gauben, von denen nur die Zahl bekannt ist?
static func _roomy(slope: Slope, edge: int) -> bool:
	return slope.eaves[edge][0].distance_to(slope.eaves[edge][1]) > 5.0 and slope.height > 3.2 and slope.rise > 0.62 and slope.rise < 2.6

## Die Zahl vom Foto gleichmäßig auf die Traufen einer Dachseite verteilen, in der Größe der gemessenen
func _spread(house: House, side: Array, measured: Array) -> void:
	var edges := []  # [Dachfläche, Nummer der Traufe, Länge]
	for slope: Slope in side:
		for i in slope.eaves.size():
			if _roomy(slope, i):
				edges.append([slope, i, slope.eaves[i][0].distance_to(slope.eaves[i][1])])
	edges.sort_custom(func(a, b): return a[2] > b[2])
	var length: float = edges.reduce(func(sum, edge): return sum + edge[2], 0.0)
	var rest := house.dormers
	measured.sort_custom(func(a, b): return a[1][3] < b[1][3])
	for edge in edges:
		var count := mini(ceili(rest * edge[2] / length - 0.5), int((edge[2] - 0.4) / 2.2))
		if count > 0:
			_row(house, edge[0], edge[1], count, edge[2] / count, measured[measured.size() / 2][1] if not measured.is_empty() else [], false)
		rest -= count
		length -= edge[2]

## Eine Reihe Gauben auf der Mitte einer Traufe. like = gemessene Gaube, deren Größe sie bekommen
func _row(house: House, slope: Slope, edge: int, count: int, step: float, like: Array, gaps: bool) -> void:
	var middle := ((slope.eaves[edge][0] + slope.eaves[edge][1]) / 2.0 - slope.corner).dot(slope.along)
	var size: Array = like.slice(2, 5) if not like.is_empty() else [0.75, 1.9, 1.9 / slope.rise + 0.25]
	for k in count:
		if gaps and (house.dice / 3 + k * 7 + edge) % 4 == 0:
			continue
		var u := middle + (k - (count - 1) / 2.0) * step
		var width := minf(size[1], step - 0.3)
		if slope.holds(u, size[0], width, size[2]):
			_dormer(house, slope, u, size[0], width, size[2], not like.is_empty() and int(like[5]) == 1, slope.color)

## Eine Gaube auf dem Rechteck ab (u, v) der Dachfläche, mit Giebel oder mit Schleppdach. Sie bleibt über dem Rechteck und unter dessen
## oberem Rand. Liegt es auf der Fläche, ragt sie also nirgends über First, Traufe oder Seitenkante.
func _dormer(house: House, slope: Slope, u: float, v: float, width: float, depth: float, gabled: bool, color: Color) -> void:
	const FRONT := 0.2  # Dachüberstand vorn und an den Seiten
	const SIDE := 0.1
	const EDGE := 0.13  # Stärke der Dachkante
	if house.style == 6:  # Fotos der Fuggerei zeigen nur Schleppgauben mit Ziegeln, von oben sind sie kaum zu unterscheiden
		gabled = false
		color = slope.color
	var foot := slope.at(u, v)
	var at := func(x: float, deep: float, height: float) -> Vector3: return foot + slope.along * x - slope.out * deep + Vector3.UP * height
	var half := width / 2.0
	var wall := half - SIDE
	var top := depth * slope.rise  # hier trifft das Dach der Gaube auf das große
	var low := FRONT * slope.rise - 0.1
	color.a -= 8 / 255.0  # daran erkennt der Selbsttest Gauben
	var head: float  # Höhe der Wand vorn
	if gabled:
		var pitch := minf(0.84, (top - 1.0) / half)
		var side_top := top - half * pitch
		head = top - wall * pitch
		_quad("Stein", house, [at.call(-wall, FRONT, low), at.call(wall, FRONT, low), at.call(wall, FRONT, head), at.call(0, FRONT, top), at.call(-wall, FRONT, head)], slope.out, house.tint)
		for side: float in [-1.0, 1.0]:
			var up := (slope.along * side * pitch + Vector3.UP).normalized()
			_quad("Dach", house, [at.call(side * half, 0, side_top), at.call(0, 0, top), at.call(0, depth, top), at.call(side * half, side_top / slope.rise, side_top)], up, color)
			_quad("Stein", house, [at.call(side * half, 0, side_top), at.call(0, 0, top), at.call(0, FRONT, top), at.call(side * half, FRONT, side_top)], -up, TRIM)  # sonst scheint von unten der Himmel durch
			_quad("Stein", house, [at.call(side * half, 0, side_top), at.call(0, 0, top), at.call(0, 0, top - EDGE), at.call(side * half, 0, side_top - EDGE)], slope.out, TRIM)
			_quad("Stein", house, [at.call(side * wall, FRONT, low), at.call(side * wall, FRONT, head), at.call(side * wall, head / slope.rise, head)], slope.along * side, house.tint.darkened(0.12))
	else:
		var front_top := minf(1.3, top - 0.1)  # im Höhenmodell vorn rund 1 m, egal wie steil das Dach ist, und es glättet
		head = lerpf(front_top, top, FRONT / depth)
		_quad("Stein", house, [at.call(-wall, FRONT, low), at.call(wall, FRONT, low), at.call(wall, FRONT, head), at.call(-wall, FRONT, head)], slope.out, house.tint)
		var up := (Vector3.UP * depth + slope.out * (top - front_top)).normalized()
		_quad("Dach", house, [at.call(-half, 0, front_top), at.call(half, 0, front_top), at.call(half, depth, top), at.call(-half, depth, top)], up, color)
		_quad("Stein", house, [at.call(-half, 0, front_top), at.call(half, 0, front_top), at.call(half, FRONT, head), at.call(-half, FRONT, head)], -up, TRIM)
		_quad("Stein", house, [at.call(-half, 0, front_top), at.call(half, 0, front_top), at.call(half, 0, front_top - EDGE), at.call(-half, 0, front_top - EDGE)], slope.out, TRIM)
		for side: float in [-1.0, 1.0]:
			_quad("Stein", house, [at.call(side * wall, FRONT, low), at.call(side * wall, FRONT, head), at.call(side * wall, depth, top)], slope.along * side, house.tint.darkened(0.12))
	# Fensterband: ein heller Rahmen, darin die Scheiben
	var sill := low + 0.3
	var lintel := minf(head - 0.12, sill + 1.35)
	var band := minf(wall - 0.12, half * 0.9)
	if lintel - sill < 0.35:
		return
	_quad("Stein", house, [at.call(-band, FRONT - 0.02, sill), at.call(band, FRONT - 0.02, sill), at.call(band, FRONT - 0.02, lintel), at.call(-band, FRONT - 0.02, lintel)], slope.out, TRIM)
	var panes := maxi(2, roundi(band * 2.0 / 0.62))
	var pane := band * 2.0 / panes
	for i in panes:
		var x := -band + pane * i
		_quad("Stein", house, [at.call(x + 0.06, FRONT - 0.04, sill + 0.08), at.call(x + pane - 0.06, FRONT - 0.04, sill + 0.08), at.call(x + pane - 0.06, FRONT - 0.04, lintel - 0.08), at.call(x + 0.06, FRONT - 0.04, lintel - 0.08)], slope.out, Color("3b4a58"))

## Die gefundenen Kamine. Ist das Haus nicht vermessen, bekommt es einen nahe am First der größten Dachfläche.
func _chimneys(house: House, slopes: Array[Slope]) -> void:
	for k: Array in house.data.get("k", []):
		for slope in slopes:
			if slope.face == int(k[0]):
				_chimney(house, slope, slope.at(k[1], k[2] + k[4] / 2.0), k[3] / 2.0, k[4] / 2.0, k[5])
	if not house.data.is_empty() or house.style not in [1, 2, 4, 6]:
		return
	var best: Slope
	for slope in slopes:
		if slope.normal.y < 0.94 and _area(slope.outline) > (25.0 if best == null else _area(best.outline)):
			best = slope
	if best:
		var span := Vector2(INF, -INF)
		for p in best.outline:
			var u := (Vector3(p.x, 0, p.y) - best.corner).dot(best.along)
			span = Vector2(minf(span.x, u), maxf(span.y, u))
		var middle := (span.x + span.y) / 2.0
		var up := best.height / best.rise * 0.8
		if best.holds(middle, up - 0.4, 1.2, 0.8):
			_chimney(house, best, best.at(middle, up), 0.42, 0.3, 1.8)

func _chimney(house: House, slope: Slope, at: Vector3, half: float, deep: float, height: float) -> void:
	var sunk := deep * slope.rise + 0.2  # so tief steckt er im Dach, damit unten kein Spalt bleibt
	_box(house, at + Vector3.DOWN * sunk, slope.along * half, slope.out * deep, height + sunk, Color("8f5b49"))
	_box(house, at + Vector3.UP * height, slope.along * (half + 0.07), slope.out * (deep + 0.07), 0.14, Color("8d8a86"))

## Überdachung: nur Dach und Stützen, damit man darunter durchgehen kann
func _canopy(house: House) -> void:
	const SPAN := 5.0  # Abstand der Stützen
	var thick := 0.18 if house.top - house.ground < 6.0 else 0.4
	var plans := house.roofs.map(func(r): return _flat(r[0]))
	for r in house.roofs:
		var n := _normal_raw(r[0]).normalized()
		n *= signf(n.y)
		var tris := _faces(r[0], r[1], func(p: Vector3): return Vector2(p.x, p.z))
		if n.y < 0.3 or tris.is_empty():
			continue
		_add(_tool(house.centre, "Dach"), tris, n, GRAVEL if house.cover(r[2]) < 0 else _cover(house, r[2], n.y), func(_p: Vector3): return Vector2.ZERO)
		var below := PackedVector3Array()
		for p in tris:
			below.append(p + Vector3.DOWN * thick)
		_add(_tool(house.centre, "Stein"), below, -n, Color("c6c4bc"))
		var ring: PackedVector3Array = r[0]
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var out := n.cross(a - b).normalized() if _normal_raw(ring).y > 0.0 else n.cross(b - a).normalized()
			_quad("Stein", house, [a, b, b + Vector3.DOWN * thick, a + Vector3.DOWN * thick], out, Color("b3b2ab"))
			var count := roundi(a.distance_to(b) / SPAN) if a.distance_to(b) > 1.5 else 0
			for k in maxi(count, int(a.distance_to(b) > 1.5)):
				var post := a.lerp(b, (k + 0.5) / maxi(count, 1))
				var beyond := Vector2(post.x + out.x * 1.6, post.z + out.z * 1.6)
				if _covered(beyond, house.index, 2.0) or plans.any(func(plan): return Geometry2D.is_point_in_polygon(beyond, plan)):
					continue  # hier trägt die Hauswand oder das Dach geht weiter
				post -= out * 0.35
				var ground := Terrain.height(post.x, post.z) - 0.2
				_box(house, Vector3(post.x, ground, post.z), Vector3(0.09, 0, 0), Vector3(0, 0, 0.09), post.y - thick * 0.5 - ground, Color("4b5357"))

# ---------------------------------------------------------------- Netze

func _tool(at: Vector2, id: String) -> SurfaceTool:
	var cell: Dictionary = _cells.get_or_add(Vector2i((at / CELL).floor()), {})
	if not cell.has(id):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		if id == "Fassade":
			tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_HALF)
			tool.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_HALF)
			tool.set_custom_format(2, SurfaceTool.CUSTOM_RGBA8_UNORM)
			tool.set_custom_format(3, SurfaceTool.CUSTOM_RGBA8_UNORM)
		cell[id] = tool
	return cell[id]

static func _normal_raw(p: PackedVector3Array) -> Vector3:
	var n := Vector3.ZERO
	for i in p.size():
		n += (p[i] - p[0]).cross(p[(i + 1) % p.size()] - p[0])
	return n

## Löcher über eine schmale Brücke mit dem Außenring verbinden
static func _bridge(outer: PackedVector2Array, map: PackedInt32Array, holes: Array, start: int) -> Array:
	for hole: PackedVector2Array in holes:
		var best := [0, 0, INF]
		for i in outer.size():
			for k in hole.size():
				var d := outer[i].distance_squared_to(hole[k])
				if d < best[2]: best = [i, k, d]
		var ring := PackedVector2Array()
		var ids := PackedInt32Array()
		for i in outer.size():
			ring.append(outer[i])
			ids.append(map[i])
			if i == best[0]:
				var shift := (hole[best[1]] - outer[i]).orthogonal().normalized() * 0.002
				for k in hole.size() + 1:
					var h: int = (best[1] + k) % hole.size()
					ring.append(hole[h] + (shift if k == hole.size() else Vector2.ZERO))
					ids.append(start + h)
				ring.append(outer[i] + shift)
				ids.append(map[i])
		outer = ring
		map = ids
		start += hole.size()
	return [outer, map]

static func _faces(points: PackedVector3Array, holes: Array, flat: Callable) -> PackedVector3Array:
	var all := points.duplicate()
	var outer := PackedVector2Array()
	var ids := PackedInt32Array()
	for i in points.size():
		outer.append(flat.call(points[i]))
		ids.append(i)
	var inner := []
	for h: PackedVector3Array in holes:
		var ring := PackedVector2Array()
		for p in h:
			ring.append(flat.call(p))
		inner.append(ring)
		all.append_array(h)
	var joined := _bridge(outer, ids, inner, points.size())
	var out := PackedVector3Array()
	for i in Geometry2D.triangulate_polygon(joined[0]):
		out.append(all[joined[1][i]])
	return out if not out.is_empty() else _sliced(points, outer, inner)

## Zweiter Versuch für Umrisse, die sich selbst berühren, und für mehrere Löcher, deren Brücken sich kreuzen:
## den Umriss um zwei Millimeter verkleinern und durch jedes Loch einen geraden Schnitt legen
static func _sliced(points: PackedVector3Array, outer: PackedVector2Array, inner: Array) -> PackedVector3Array:
	const FAR := 10000.0
	var parts := Geometry2D.offset_polygon(outer, -0.002)
	for hole: PackedVector2Array in inner:
		var box := Rect2(hole[0], Vector2.ZERO)
		for p in hole:
			box = box.expand(p)
		var x := box.get_center().x
		var next: Array[PackedVector2Array] = []
		for part in parts:
			for edge: float in [x - FAR, x]:
				var half := PackedVector2Array([Vector2(edge, -FAR), Vector2(edge + FAR, -FAR), Vector2(edge + FAR, FAR), Vector2(edge, FAR)])
				for piece in Geometry2D.intersect_polygons(part, half):
					for rest in Geometry2D.clip_polygons(piece, hole):
						if not Geometry2D.is_polygon_clockwise(rest):
							next.append(rest)
		parts = next
	# Die Schnitte erzeugen neue Ecken, ihre Lage im Raum folgt aus drei Ecken, die weit auseinander liegen
	var best := [1, 2, 0.0]
	for i in range(1, outer.size()):
		for k in range(i + 1, outer.size()):
			var spread := (outer[i] - outer[0]).cross(outer[k] - outer[0])
			if absf(spread) > absf(best[2]):
				best = [i, k, spread]
	var u := outer[best[0]] - outer[0]
	var v := outer[best[1]] - outer[0]
	var out := PackedVector3Array()
	if absf(best[2]) < 0.01:
		return out
	for part in parts:
		for i in Geometry2D.triangulate_polygon(part):
			var p := part[i] - outer[0]
			out.append(points[0] + (points[best[0]] - points[0]) * (p.cross(v) / best[2]) + (points[best[1]] - points[0]) * (u.cross(p) / best[2]))
	return out

static func _add(tool: SurfaceTool, tris: PackedVector3Array, n: Vector3, color: Color, uv := Callable()) -> void:
	tool.set_color(color)
	tool.set_normal(n)
	for i in range(0, tris.size(), 3):
		var t := [tris[i], tris[i + 1], tris[i + 2]]
		if (t[1] - t[0]).cross(t[2] - t[0]).dot(n) > 0.0:  # Godot: Vorderseite im Uhrzeigersinn
			t = [t[0], t[2], t[1]]
		for p: Vector3 in t:
			if uv.is_valid():
				tool.set_uv(uv.call(p))
			tool.add_vertex(p)

## Ebenes Vieleck mit wenigen, der Reihe nach angegebenen Ecken
func _quad(id: String, house: House, corners: Array, n: Vector3, color: Color) -> void:
	var tris := PackedVector3Array()
	for i in range(1, corners.size() - 1):
		tris.append_array([corners[0], corners[i], corners[i + 1]])
	_add(_tool(house.centre, id), tris, n, color, (func(_p: Vector3): return Vector2.ZERO) if id == "Dach" else Callable())

func _box(house: House, foot: Vector3, side: Vector3, depth: Vector3, height: float, color: Color) -> void:
	var up := Vector3.UP * height
	for pair in [[side, depth], [-side, depth], [depth, side], [-depth, side]]:
		var a: Vector3 = foot + pair[0] - pair[1]
		var b: Vector3 = foot + pair[0] + pair[1]
		_quad("Stein", house, [a, b, b + up, a + up], pair[0].normalized(), color)
	_quad("Stein", house, [foot + side + depth + up, foot - side + depth + up, foot - side - depth + up, foot + side - depth + up], Vector3.UP, color)
