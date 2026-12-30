class_name Figure
extends Node3D
## Sichtbare Figur. werkzeuge/figuren.py baut in assets/figur je Mensch eine .glb mit mehreren Köpfen, Oberteilen und
## Hosen am selben Skelett, setup() behält davon je eins. Was es gibt und zusammenpasst, steht in leute.json. Alle bewegen
## sich mit denselben Animationen aus figur.glb.

const MOVES := preload("res://assets/figur/figur.glb")
const PEOPLE := "res://assets/figur/leute.json"
## Farben je Kleidungsstück, der Name ist der Anfang des Teils in leute.json
const TOPS := {
	shirt = ["e4e2dc", "2b2d33", "6e7378", "3a4a5e", "713633", "5d6756", "8fa3b0", "c2b59b", "8f6a4a", "44605c"],
	hemd = ["e9e8e4", "c3cfdb", "93a9bf", "d4c3bc", "5f7288", "a3ab98", "ccc3ad"],
	strick = ["b5a68c", "6f3a36", "5a6b60", "3b4557", "cfc8bb", "67606b", "8a6a4c"],
	jacke = ["3f4f66", "55543f", "6d5742", "2e3238", "613532", "49584f"],
	pulli = ["4a505a", "83878c", "3c5f58", "8c6a44", "4f4659", "2b2e36", "a3987f"],
	sakko = ["2a3142", "323236", "4d463f", "5e636b", "41352e"],
	kleid = ["7a3c37", "3d5470", "a8895a", "5c7061", "6d4f66", "c4b8a3", "2b3342"]}
const PANTS := {
	jeans = ["41557a", "2f3b52", "71869f", "303136", "8796a8"],
	kurz = ["a3957e", "5b6249", "46556b", "72767c"],
	wollhose = ["5f5243", "4a5245", "36373b", "7d705b", "a3967f", "2c313d"],
	rock = ["67303a", "2c3646", "8c7152", "4a5f56", "b5a891", "36373b", "654760"]}
const SHOES := {
	turnschuh = ["dcdad4", "35363b", "aaa59a", "51637a", "7d3a34"], halbschuh = ["241c19", "3f2c22", "6a4a32"],
	stiefelette = ["4d3727", "26211f", "735538"], ballerina = ["26211f", "6d3531", "9c8268"]}
## Welche Tabelle für welches Teil gilt, wenn es nicht so heißt wie sie
const SAME := {tshirt = "shirt", polo = "shirt", damenshirt = "shirt", steckshirt = "shirt", bluse = "hemd", blazer = "sakko", anzughose = "sakko",
	pluderhose = "wollhose", langrock = "rock", stufenrock = "rock", boots = "stiefelette"}
const PATTERNS := {shirt = [0, 0, 0, 1, 3, 4], hemd = [0, 0, 1, 2], strick = [0, 0, 1], kleid = [0, 5, 5], polo = [0, 0, 3]}  # 0 einfarbig, 1 Streifen, 2 Karo, 3 Brustring, 4 Aufdruck, 5 Punkte
const PACE := {Walk = 1.5, Walk_Formal = 1.5, Jog_Fwd = 4.2, Sprint = 7.4}  # m/s, bei denen die Füße mit Tempo 1 nicht rutschen
const STRIDE := {Walk = 0.93, Walk_Formal = 0.93, Jog_Fwd = 5.8, Sprint = 8.7}  # m/s, für die figur.glb gemacht ist: Gehen läuft schneller ab, beim Rennen werden die Schritte kürzer
const BOUNCE := 0.6  # so viel vom Auf und Ab bleibt bei den kürzeren Schritten
## Die Animationen stammen aus einem Actionspiel: krummer Rücken, Blick am Boden, im Stand gebeugte Knie, die Arme
## breitbeinig abgespreizt. So viel Grad richten sich Lende, Brust und Kopf auf, die vierte Zahl zieht die Beine zur
## Ruhepose (0 bis 1), die fünfte die Arme an den Körper. Am Steuer strecken sich mit der sechsten die Unterschenkel nach
## vorn und mit der achten sinken die Hände aufs Lenkrad, im Stand rückt mit der siebten das Becken zurück über die Füße.
const UPRIGHT := {Idle = [6.0, 12.0, -3.0, 0.8, 10.0, 0.0, 2.7], Idle_Talking = [6.0, 11.0, -2.0, 0.8, 4.0, 0.0, 2.7], Walk = [5.0, 7.0, 2.0, 0.0, 9.0], Walk_Formal = [4.0, 5.0, 3.0, 0.0, 6.0],
	Jog_Fwd = [6.0, 9.0, 3.0, 0.0, 4.0], Sprint = [5.0, 8.0, 5.0, 0.0, 0.0], Jump = [0.0, 0.0, 0.0, 0.0, 0.0], Driving = [3.0, 3.0, -5.0, 0.0, 0.0, 55.0, 0.0, 6.0],
	Sitting_Idle = [0.0, 0.0, 0.0, 0.0, 0.0], Sitting_Enter = [0.0, 0.0, 0.0, 0.0, 0.0], Sitting_Exit = [0.0, 0.0, 0.0, 0.0, 0.0],
	Swim_Fwd = [0.0, 0.0, 0.0, 0.0, 0.0], Swim_Idle = [0.0, 0.0, 0.0, 0.0, 0.0], Push = [0.0, 0.0, 0.0, 0.0, 0.0], Crouch_Idle = [0.0, 0.0, 0.0, 0.0, 0.0]}  # beim Schwimmen liegt der Ursprung auf dem Wasserspiegel
const LEGS := ["thigh", "calf", "foot", "ball"]
const REACH := AABB(Vector3(-1.0, -0.3, -1.0), Vector3(2.0, 2.6, 2.0))  # so weit reicht jede Bewegung. Ohne feste Hülle rechnet Godot sie je Netz und Bild aus allen Knochen aus
const HIPS := 0.917  # Höhe des Beckens in figur.glb, danach richtet sich die Länge der Schritte
const POINT_OUT := 0.35  # so weit zeigt beim Weisen der Arm rechts an der Blickrichtung vorbei, Bogenmaß

var animation := AnimationPlayer.new()
var manual := false  # Bewegung nur auf Zuruf über advance(), spart bei vielen Passanten viel Rechenzeit
var _late := 0.0
var _shadows := true
var _skeleton: Skeleton3D
var _current := ""
var _unbent := {}  # Knochen -> Drehung vor bend(), die Bewegung überschreibt nicht jeden

static var _moves: AnimationLibrary
static var _hands := {}  # Haltung der Finger, für alle gleich und unbewegt
static var _people := {}
static var _bodies := {}  # einmal geladene Szenen, sonst läse jede Figur ihre Datei neu

## look: body = Name aus leute.json (sonst die Spielfigur), parts = Namen der Teile (sonst je das erste), Farben skin, hair,
## eyes, lips, top, accent, pants, shoes, hat, tie, dazu pattern (Nummer des Musters), makeup und beard (0 bis 1)
func setup(look: Dictionary) -> void:
	if _moves == null:
		var source: Node = MOVES.instantiate()
		_moves = (source.get_node("AnimationPlayer") as AnimationPlayer).get_animation_library("")
		_straighten(_moves, source.get_node("Armature/Skeleton3D"))
		_add_pointing(_moves, source.get_node("Armature/Skeleton3D"))
		source.free()
	var who: String = look.get("body", "spieler")
	if not _bodies.has(who):
		_bodies[who] = load("res://assets/figur/%s.glb" % who)
	var body: Node3D = _bodies[who].instantiate()
	var armature: Node3D = body.get_node("Armature")
	body.remove_child(armature)
	body.free()
	armature.owner = null
	armature.rotation.y = PI  # Modell blickt nach +Z, Godot rechnet mit -Z
	add_child(armature)
	_skeleton = armature.get_node("Skeleton3D")
	for bone: int in _hands:
		_skeleton.set_bone_pose_rotation(bone, _hands[bone])
	_skeleton.motion_scale = _skeleton.get_bone_global_rest(_skeleton.find_bone("pelvis")).origin.y / HIPS
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/figur.gdshader")
	var hairy := ShaderMaterial.new()
	hairy.shader = preload("res://shaders/figur_kopf.gdshader")
	var skin := Color(look.skin)
	var colors := {haut = skin, haar = Color(look.hair), auge = Color(look.get("eyes", "4d5f66")), lippen = Color(look.get("lips", "c4705f")), oberteil = Color(look.top),
		akzent = Color(look.get("accent", "f2ede0")), hose = Color(look.pants), schuhe = Color(look.get("shoes", "efefeb")), hut = Color(look.get("hat", "3d4a63")),
		krawatte = Color(look.get("tie", "7a2230")), strumpf = Color(look.get("tights", skin)), jahre = float(people().get(who, {}).get("jahre", 28)),
		schminke = look.get("makeup", 0.0), bart = look.get("beard", 0.0), muster = look.get("pattern", 0)}
	for id: String in colors:
		mat.set_shader_parameter(id, colors[id])
		hairy.set_shader_parameter(id, colors[id])
	var kinds := {}
	for mesh: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		var id := String(mesh.name)
		var kind := id.get_slice("_", 0)
		if (id in look.parts) if look.has("parts") else not kinds.has(kind):
			kinds[kind] = true
			mesh.material_override = hairy if kind == "kopf" else mat
			mesh.custom_aabb = REACH
		else:
			mesh.free()
	add_child(animation)
	animation.add_animation_library("", _moves)
	play("Idle")

## Inhalt von leute.json: Name -> Größe, Alter, Haut- und Haarfarben und zu jedem Oberteil die passenden Hosen und Köpfe
static func people() -> Dictionary:
	if _people.is_empty():
		_people = JSON.parse_string(FileAccess.get_file_as_string(PEOPLE))
	return _people

## Unbewegtes Abbild mitten in einer Bewegung, alles in einem Netz: für die Leute hinter den Scheiben von Autos und Bahnen
static func still(host: Node, look: Dictionary, anim: String, at := 0.0) -> ArrayMesh:
	if DisplayServer.get_name() == "headless":
		return ArrayMesh.new()  # ohne Grafik lässt sich nichts backen
	var figure := Figure.new()
	host.add_child(figure)
	figure.setup(look)
	figure.play(anim, 1.0, 0.0)
	figure.animation.seek(at, true)
	figure._skeleton.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)  # sonst bäckt er die Ruhepose
	var out := ImporterMesh.new()
	for part: MeshInstance3D in figure._skeleton.find_children("*", "MeshInstance3D", true, false):
		var pose := part.bake_mesh_from_current_skeleton_pose()
		var tool := SurfaceTool.new()
		tool.append_from(pose, 0, figure.global_transform.affine_inverse() * part.global_transform)
		var mesh := tool.commit()
		var custom := mesh.surface_get_format(0) & (0xfff << Mesh.ARRAY_FORMAT_CUSTOM_BASE)
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(0), [], {}, part.material_override, "", custom)
	figure.free()
	out.generate_lods(60.0, 25.0, [])  # von weitem genügen weniger Dreiecke
	return out.get_mesh()

## Alle Figuren teilen sich dieselben Animationen, darum genügt es, sie einmal zu ändern. Unbenutzte fallen weg und die
## Finger halten still, zusammen spart das über die Hälfte der Rechenzeit.
static func _straighten(library: AnimationLibrary, skeleton: Skeleton3D) -> void:
	for id in library.get_animation_list():
		if not UPRIGHT.has(id):
			library.remove_animation(id)
			continue
		var clip := library.get_animation(id)
		if id == "Sitting_Enter" or id == "Sitting_Exit":
			clip.loop_mode = Animation.LOOP_NONE  # sonst stünde er im letzten Takt wieder auf
		var fix: Array = UPRIGHT[id]
		if PACE.get(id, 0.0) > 2.0:
			_shorten(clip, skeleton, PACE[id] / STRIDE[id])
		var back := {spine_02 = -fix[0], spine_03 = -fix[1], Head = -fix[2], upperarm_l = fix[0] + fix[1], upperarm_r = fix[0] + fix[1]}  # die Arme bleiben, wo sie waren
		if fix.size() > 5:
			back.merge({calf_l = -fix[5], calf_r = -fix[5]})
		if fix.size() > 6:
			back.merge({thigh_l = -fix[6], thigh_r = -fix[6], foot_l = fix[6], foot_r = fix[6]})
		if fix.size() > 7:
			back.upperarm_l += fix[7]
			back.upperarm_r += fix[7]
		for i in range(clip.get_track_count() - 1, -1, -1):
			var bone := String(clip.track_get_path(i).get_concatenated_subnames())
			var id_bone := skeleton.find_bone(bone)
			var rest := skeleton.get_bone_rest(id_bone)
			if ["thumb", "index", "middle", "ring", "pinky"].any(func(f): return bone.begins_with(f)):
				if id == "Idle":
					_hands[id_bone] = rest.basis.get_rotation_quaternion().slerp(clip.track_get_key_value(i, 0), 0.5)  # halb offen statt Faust
				clip.remove_track(i)
				continue
			if fix[3] > 0.0 and (bone == "pelvis" or bone.get_slice("_", 0) in LEGS):
				for k in clip.track_get_key_count(i):
					var key: Variant = clip.track_get_key_value(i, k)
					clip.track_set_key_value(i, k, key.lerp(rest.origin, fix[3]) if key is Vector3 else key.slerp(rest.basis.get_rotation_quaternion(), fix[3]))
			if fix.size() > 6 and clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
				var root := skeleton.get_bone_global_rest(skeleton.get_bone_parent(id_bone)).basis.inverse()
				for k in clip.track_get_key_count(i):
					clip.track_set_key_value(i, k, clip.track_get_key_value(i, k) + root * Vector3(0, 0, -HIPS * sin(deg_to_rad(fix[6]))))
			elif back.has(bone):
				var parent := skeleton.get_bone_global_rest(skeleton.get_bone_parent(id_bone)).basis.orthonormalized().inverse()
				var turn := Quaternion(parent * Vector3.RIGHT, deg_to_rad(back[bone]))
				if bone.begins_with("upperarm"):
					turn = Quaternion(parent * Vector3.BACK, deg_to_rad(fix[4] if bone.ends_with("_r") else -fix[4])) * turn
				for k in clip.track_get_key_count(i):
					clip.track_set_key_value(i, k, turn * clip.track_get_key_value(i, k))

## Zum Zeigen hat figur.glb nichts Passendes, bei „Interact“ bleibt die Hand an der Hüfte. „Point“ ist darum die Haltung im
## Stehen mit dem rechten Arm gestreckt nach vorn und etwas nach oben.
static func _add_pointing(library: AnimationLibrary, skeleton: Skeleton3D) -> void:
	var clip: Animation = library.get_animation("Idle").duplicate()
	var track := {}  # Knochen -> seine Drehspur
	for i in clip.get_track_count():
		if clip.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			track[String(clip.track_get_path(i).get_concatenated_subnames())] = i
	var local := func(bone: int) -> Basis:  # Lage zum Elternknochen zu Beginn der Bewegung
		var id := skeleton.get_bone_name(bone)
		return Basis(clip.track_get_key_value(track[id], 0) as Quaternion) if id in track else skeleton.get_bone_rest(bone).basis.orthonormalized()
	var parent := Basis()  # Lage des Elternknochens im Skelett
	var up := skeleton.find_bone("clavicle_r")
	while up >= 0:
		parent = local.call(up) * parent
		up = skeleton.get_bone_parent(up)
	var aim := Vector3(-sin(POINT_OUT), 0.25, cos(POINT_OUT)).normalized()  # das Modell blickt nach +Z, rechts ist -X
	var arm := ["upperarm_r", "lowerarm_r", "hand_r", "middle_01_r"]
	for i in 3:
		var bone := skeleton.find_bone(arm[i])
		var now: Basis = parent * local.call(bone)
		var along := skeleton.get_bone_rest(skeleton.find_bone(arm[i + 1])).origin.normalized()
		var turned := Basis(Quaternion((now * along).normalized(), aim)) * now
		for k in clip.track_get_key_count(track[arm[i]]):
			clip.track_set_key_value(track[arm[i]], k, (parent.inverse() * turned).get_rotation_quaternion())
		parent = turned
	library.add_animation("Point", clip)

## Schritte beim Rennen verkürzen: Die Ballen laufen dieselbe Bahn, nur um reach gestaucht, Hüfte, Knie und Knöchel
## werden danach neu berechnet. Langsamer abzuspielen sähe aus wie Zeitlupe.
static func _shorten(clip: Animation, skeleton: Skeleton3D, reach: float) -> void:
	var track := {}
	for i in clip.get_track_count():
		if clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
			track.hips = i
		else:
			track[String(clip.track_get_path(i).get_concatenated_subnames())] = i
	var rest := func(bone: String) -> Transform3D: return skeleton.get_bone_rest(skeleton.find_bone(bone))
	var turn := func(bone: String, t: float) -> Basis: return Basis(clip.rotation_track_interpolate(track[bone], t))
	var base: Transform3D = rest.call("root")
	var steps := ceili(clip.length * 30.0)
	var middle := Vector3.ZERO
	for k in steps:
		middle += base * clip.position_track_interpolate(track.hips, clip.length * k / steps) / steps
	var soles := {}  # Stelle unter dem Ballen, von seinem Knochen aus
	for side: String in ["_l", "_r"]:
		var at := skeleton.get_bone_global_rest(skeleton.find_bone("ball" + side))
		soles[side] = at.affine_inverse() * Transform3D(Basis(), at.origin * Vector3(1, 0, 1))
	var keys := {}
	for k in steps + 1:
		var t := clip.length * k / steps
		var old := base * Transform3D(turn.call("pelvis", t), clip.position_track_interpolate(track.hips, t))
		var hips := old
		hips.origin.y = lerpf(middle.y, old.origin.y, BOUNCE)
		for side: String in ["_l", "_r"]:
			var thigh := old * Transform3D(turn.call("thigh" + side, t), rest.call("thigh" + side).origin)
			var calf := thigh * Transform3D(turn.call("calf" + side, t), rest.call("calf" + side).origin)
			var foot := calf * Transform3D(turn.call("foot" + side, t), rest.call("foot" + side).origin)
			var ball: Vector3 = foot * rest.call("ball" + side).origin
			var hip: Vector3 = thigh.origin + hips.origin - old.origin
			var ankle := foot.origin + Vector3(0, 0, (ball.z - middle.z) * (reach - 1.0))
			var toes: Transform3D = foot * Transform3D(turn.call("ball" + side, t), rest.call("ball" + side).origin) * soles[side]
			ankle.y -= minf(0.0, minf(toes.origin.y, (toes * Vector3(0, 0, 0.06)).y))  # nicht in den Boden treten
			var upper := calf.origin.distance_to(thigh.origin)
			var lower := foot.origin.distance_to(calf.origin)
			var line := ankle - hip
			var far := minf(line.length(), (upper + lower) * 0.999)
			line = line.normalized()
			var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
			var bend := calf.origin - thigh.origin
			var knee := hip + line * along + (bend - line * bend.dot(line)).normalized() * sqrt(maxf(upper * upper - along * along, 0.0))
			var thigh_now := Basis(Quaternion(bend.normalized(), (knee - hip).normalized())) * thigh.basis
			var calf_now := Basis(Quaternion((foot.origin - calf.origin).normalized(), (hip + line * far - knee).normalized())) * calf.basis
			for part: Array in [["thigh", hips.basis, thigh_now], ["calf", thigh_now, calf_now], ["foot", calf_now, foot.basis]]:
				keys.get_or_add(part[0] + side, []).append([t, (part[1].inverse() * part[2]).get_rotation_quaternion()])
		keys.get_or_add("hips", []).append([t, base.affine_inverse() * hips.origin])
	for id: String in keys:
		for k in range(clip.track_get_key_count(track[id]) - 1, -1, -1):
			clip.track_remove_key(track[id], k)
		for key: Array in keys[id]:
			clip.track_insert_key(track[id], key[0], key[1])

## Bewegung weiterrechnen, aber nur jedes soundsovielte Bild
func advance(delta: float, now: bool) -> void:
	if not manual:
		manual = true
		animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_late += delta
	if now:
		for bone: int in _unbent:
			_skeleton.set_bone_pose_rotation(bone, _unbent[bone])
		_unbent.clear()
		animation.advance(_late)
		_skeleton.advance(_late)
		_late = 0.0

## Körpergröße im Verhältnis zum Skelett aus figur.glb: Mit diesem Tempo dauert eine Bewegung so lange wie aufgenommen
func build() -> float:
	return _skeleton.motion_scale

## Nach advance(), wirkt bis zum nächsten: den Oberkörper vorbeugen und die Knie heben, Arme und Unterschenkel behalten
## dabei ihre Richtung (Bogenmaß). So passt man beim Einsteigen ins Auto durch die Tür, und die Hände bleiben oben.
func bend(lean: float, knees: float) -> void:
	for part: Array in [["spine_01", lean / 3.0], ["spine_02", lean / 3.0], ["spine_03", lean / 3.0], ["upperarm_l", -lean], ["upperarm_r", -lean],
			["thigh_l", -knees], ["thigh_r", -knees], ["calf_l", knees], ["calf_r", knees]]:
		var bone := _skeleton.find_bone(part[0])
		_unbent[bone] = _skeleton.get_bone_pose_rotation(bone)
		var parent := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
		_skeleton.set_bone_pose_rotation(bone, Quaternion(parent.inverse() * Vector3.RIGHT, part[1]) * _unbent[bone])

## In der Ferne sieht man den Schatten kaum, er kostet aber so viel wie die Figur selbst
func cast_shadows(on: bool) -> void:
	if on != _shadows:
		_shadows = on
		for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Ein zufälliger Mensch in zufälliger Kleidung, deren Farben zum Stück passen
static func random_look(rng: RandomNumberGenerator) -> Dictionary:
	var pick := func(a: Array): return a[rng.randi() % a.size()]
	var color := func(table: Dictionary, part: String) -> String:
		var id := part.get_slice("_", 0)
		return pick.call(table[SAME.get(id, id)])
	var names := people().keys()
	names.erase("spieler")
	var body: String = pick.call(names)
	var who: Dictionary = people()[body]
	var top: String = pick.call(who.oben.keys())
	var bottom: String = pick.call(who.oben[top].unten)
	var head: String = pick.call(who.oben[top].koepfe)
	var look := {body = body, parts = ["kopf_" + head, "oben_" + top, "unten_" + bottom], skin = pick.call(who.haut), hair = pick.call(who.haar), top = color.call(TOPS, top),
		shoes = color.call(SHOES, bottom.get_slice("_", 1)), accent = pick.call(["f4f1e8", "dfe6ee", "e9dcc4", "39404e"]), hat = pick.call(["37404f", "6f3a36", "49523f", "2b2e36", "93805f"]),
		tie = pick.call(["7a2230", "2f4468", "3f5a45", "6a5a3a"])}
	look.pants = look.top if bottom.begins_with("beine") or bottom.begins_with("anzughose") and top == "sakko" else color.call(PANTS, "wollhose" if bottom.begins_with("anzughose") else bottom)
	look.pattern = pick.call(PATTERNS.get(top, PATTERNS.get(SAME.get(top, top), [0])))
	look.eyes = pick.call(["4d5f66", "566b7d", "62684c", "5a4030"]) if Color(look.hair).v > 0.3 and Color(look.skin).v > 0.79 else pick.call(["4a3226", "3a2820"])
	look.lips = Color(look.skin).lerp(Color("a04040") if Color(look.skin).v > 0.7 else Color("7a3c36"), 0.45 if who.mann else rng.randf_range(0.4, 0.75)).to_html(false)
	look.makeup = 0.0 if who.mann else rng.randf_range(0.0, 0.6)
	look.beard = pick.call([0.0, 0.0, 0.35, 0.5]) if who.mann and "bart" not in head else 0.0
	return look

## So viele Meter trägt ein Schritt, ohne dass die Füße rutschen. Jede dieser Animationen enthält zwei.
func step(anim: String) -> float:
	return (STRIDE if anim.begins_with("Walk") else PACE)[anim] * _moves.get_animation(anim).length / 2.0 * _skeleton.motion_scale * scale.x

## speed 1 heißt bei Schritten das Tempo aus PACE, sonst so schnell wie aufgenommen
func play(anim: String, speed := 1.0, blend := 0.18) -> void:
	if anim.begins_with("Walk"):
		speed *= PACE[anim] / STRIDE[anim]
	animation.speed_scale = speed / _skeleton.motion_scale  # kurze Beine machen mehr Schritte
	if anim != _current:
		_current = anim
		animation.play(anim, blend)
