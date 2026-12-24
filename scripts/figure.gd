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

var animation: AnimationPlayer
var manual := false  # Bewegung nur auf Zuruf über advance(), spart bei vielen Passanten viel Rechenzeit
var _late := 0.0
var _skeleton: Skeleton3D
var _current := ""

## look: Dictionary mit skin, hair, top, accent, pants, shoes, cut (0 Hoodie, 1 T-Shirt, 2 Jacke), style
func setup(look: Dictionary) -> void:
	var body: Node3D = BODY.instantiate()
	body.rotation.y = PI  # Modell blickt nach +Z, Godot rechnet mit -Z
	add_child(body)
	var skeleton: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	_skeleton = skeleton
	animation = body.find_children("*", "AnimationPlayer", true, false)[0]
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
	var head := HeadScale.new()
	skeleton.add_child(head)
	play("Idle")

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

## Comic-Proportionen: etwas groesserer Kopf, unabhaengig von der Animation.
class HeadScale extends SkeletonModifier3D:
	func _process_modification() -> void:
		var s := get_skeleton()
		s.set_bone_pose_scale(s.find_bone("Head"), Vector3.ONE * 1.22)
