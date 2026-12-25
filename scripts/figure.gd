class_name Figure
extends Node3D
## Sichtbare Figur: Koerper mit Animationen, gemalter Kleidung und wechselbarer Frisur.
## Das Skelett ist mit den kostenlosen "Universal Base Characters" von Quaternius kompatibel.

const BODY := preload("res://assets/figur/figur.glb")
const HAIR := preload("res://assets/figur/frisuren.glb")
const SKIN := ["f0c5a4", "e3ab84", "c98d63", "9a6646", "6f4530", "f5d3ba"]
const HAIR_COLORS := ["2b211d", "4a2f20", "7a4a2a", "c98f45", "5b2f22", "9c9a97", "1c1a1c"]
const TOPS := ["c4312b", "3f8f7a", "3d4a63", "e0a338", "6a7f4e", "8a4f7d", "d9d4c7", "2f6fa3", "b5633a"]
const PANTS := ["34496f", "3a3a3f", "6b5a45", "4f5d4a", "23283a", "8a8f98"]
const STYLES := ["kurz", "tolle", "lang", "dutt", "zopf", "cap", "muetze"]
const PACE := {Walk = 0.98, Walk_Formal = 0.98, Jog_Fwd = 5.9}  # m/s, bei denen die Füße nicht rutschen
## Die Animationen stammen aus einem Actionspiel: krummer Rücken, Blick am Boden, im Stand gebeugte Knie. So viel Grad
## richten sich Lende, Brust und Kopf auf, die Zahl dahinter zieht die Beine zur Ruhepose (0 bis 1). Am Steuer strecken sich
## die Unterschenkel zusätzlich nach vorn.
const UPRIGHT := {Idle = [5.0, 7.0, 1.0, 0.65], Idle_Talking = [5.0, 7.0, 1.0, 0.65], Walk = [5.0, 7.0, 2.0, 0.0], Walk_Formal = [4.0, 5.0, 3.0, 0.0],
	Jog_Fwd = [6.0, 9.0, 3.0, 0.0], Sprint = [5.0, 8.0, 5.0, 0.0], Jump = [0.0, 0.0, 0.0, 0.0], Driving = [0.0, 0.0, 0.0, 0.0, 55.0]}
const LEGS := ["thigh", "calf", "foot", "ball"]
const HEAD := 1.22  # Comic-Proportionen: etwas größerer Kopf

var animation: AnimationPlayer
var manual := false  # Bewegung nur auf Zuruf über advance(), spart bei vielen Passanten viel Rechenzeit
var _late := 0.0
var _shadows := true
var _skeleton: Skeleton3D
var _current := ""

static var _hands := {}  # Haltung der Finger, für alle gleich und unbewegt

## look: Dictionary mit skin, hair, top, accent, pants, shoes, cut (0 Hoodie, 1 T-Shirt, 2 Jacke), style
func setup(look: Dictionary) -> void:
	var body: Node3D = BODY.instantiate()
	body.rotation.y = PI  # Modell blickt nach +Z, Godot rechnet mit -Z
	add_child(body)
	var skeleton: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	_skeleton = skeleton
	animation = body.find_children("*", "AnimationPlayer", true, false)[0]
	if _hands.is_empty():
		_straighten(animation.get_animation_library(""), skeleton)
	for bone: int in _hands:
		skeleton.set_bone_pose_rotation(bone, _hands[bone])
	skeleton.set_bone_pose_scale(skeleton.find_bone("Head"), Vector3.ONE * HEAD)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/figur.gdshader")
	mat.set_shader_parameter("haut", Color(look.skin))
	mat.set_shader_parameter("haar", Color(look.hair))
	mat.set_shader_parameter("oberteil", Color(look.top))
	mat.set_shader_parameter("akzent", Color(look.get("accent", "f2ede0")))
	mat.set_shader_parameter("hose", Color(look.pants))
	mat.set_shader_parameter("schuhe", Color(look.get("shoes", "efefeb")))
	mat.set_shader_parameter("schnitt", look.cut)
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = mat
		mesh.extra_cull_margin = 1.0
	var parts := HAIR.instantiate()
	var is_hat: bool = look.style in ["cap", "muetze"]
	_attach(skeleton, "Head", parts.get_node(look.style), Color(look.get("hat", look.top)) if is_hat else Color(look.hair))
	if look.cut == 0:
		_attach(skeleton, "spine_03", parts.get_node("kapuze"), Color(look.top).darkened(0.12))
	parts.queue_free()
	play("Idle")

## Alle Figuren teilen sich dieselben Animationen, darum genügt es, sie einmal zu ändern. Unbenutzte fallen weg und die
## Finger halten still, zusammen spart das über die Hälfte der Rechenzeit.
static func _straighten(library: AnimationLibrary, skeleton: Skeleton3D) -> void:
	for id in library.get_animation_list():
		if not UPRIGHT.has(id):
			library.remove_animation(id)
			continue
		var clip := library.get_animation(id)
		var fix: Array = UPRIGHT[id]
		var back := {spine_02 = -fix[0], spine_03 = -fix[1], Head = -fix[2], upperarm_l = fix[0] + fix[1], upperarm_r = fix[0] + fix[1]}  # die Arme bleiben, wo sie waren
		if fix.size() > 4:
			back.merge({calf_l = -fix[4], calf_r = -fix[4]})
		for i in range(clip.get_track_count() - 1, -1, -1):
			var bone := String(clip.track_get_path(i).get_concatenated_subnames())
			var id_bone := skeleton.find_bone(bone)
			var rest := skeleton.get_bone_rest(id_bone)
			if ["thumb", "index", "middle", "ring", "pinky"].any(func(f): return bone.begins_with(f)):
				if id == "Idle":
					_hands[id_bone] = rest.basis.get_rotation_quaternion().slerp(clip.track_get_key_value(i, 0), 0.5)  # halb offen statt Faust
				clip.remove_track(i)
			elif back.has(bone):
				var side := skeleton.get_bone_global_rest(skeleton.get_bone_parent(id_bone)).basis.inverse() * Vector3.RIGHT
				var turn := Quaternion(side.normalized(), deg_to_rad(back[bone]))
				for k in clip.track_get_key_count(i):
					clip.track_set_key_value(i, k, turn * clip.track_get_key_value(i, k))
			elif fix[3] > 0.0 and (bone == "pelvis" or bone.get_slice("_", 0) in LEGS):
				for k in clip.track_get_key_count(i):
					var key: Variant = clip.track_get_key_value(i, k)
					clip.track_set_key_value(i, k, key.lerp(rest.origin, fix[3]) if key is Vector3 else key.slerp(rest.basis.get_rotation_quaternion(), fix[3]))

## Bewegung weiterrechnen, aber nur jedes soundsovielte Bild
func advance(delta: float, now: bool) -> void:
	if not manual:
		manual = true
		animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_late += delta
	if now:
		animation.advance(_late)
		_skeleton.advance(_late)
		_late = 0.0

## In der Ferne sieht man den Schatten kaum, er kostet aber so viel wie die Figur selbst
func cast_shadows(on: bool) -> void:
	if on != _shadows:
		_shadows = on
		for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func random_look(rng: RandomNumberGenerator) -> Dictionary:
	var pick := func(a: Array): return a[rng.randi() % a.size()]
	return {skin = pick.call(SKIN), hair = pick.call(HAIR_COLORS), top = pick.call(TOPS), pants = pick.call(PANTS),
		accent = pick.call(["f2ede0", "e8c15a", "2b2f38"]), shoes = pick.call(["efefeb", "3a3432", "7a5a3e"]),
		hat = pick.call(TOPS), cut = rng.randi() % 3, style = pick.call(STYLES)}

func play(anim: String, speed := 1.0, blend := 0.18) -> void:
	animation.speed_scale = speed
	if anim != _current:
		_current = anim
		animation.play(anim, blend)

func _attach(skeleton: Skeleton3D, bone: String, source: MeshInstance3D, color: Color) -> void:
	var holder := BoneAttachment3D.new()
	skeleton.add_child(holder)
	holder.bone_name = bone
	var part: MeshInstance3D = source.duplicate()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/stein.gdshader")
	mat.set_shader_parameter("lack", color)
	part.material_override = mat
	holder.add_child(part)
	part.transform = skeleton.get_bone_global_rest(skeleton.find_bone(bone)).affine_inverse()
