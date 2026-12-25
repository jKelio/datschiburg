class_name SignalLamps
extends MultiMeshInstance3D
## Die Lichter an den Ampelmasten, alle zusammen in einem Netz. signals.gd stellt sie nach jedem Wechsel neu.

const HEADS := {  # Mitte des obersten Glases jedes Gehäuses in moebel.py: nach rechts, nach oben
	Ampelmast = [Vector2(0.0, 3.10)], Fussgaengerampel = [Vector2(0.0, 2.70)],
	Ampelausleger = [Vector2(0.0, 3.10), Vector2(3.6, 5.98)], Ampelausleger_lang = [Vector2(0.0, 3.10), Vector2(3.6, 5.98), Vector2(7.0, 5.98)],
}
const FRONT := 0.235   # so weit liegen die Gläser vor der Mitte des Masts
const CAR := 0.15      # Radius der Gläser für Autos
const WALK := 0.11     # und für Fußgänger
const GAP := 0.03      # Abstand der Gläser untereinander
const COLORS := [Color("ff2817"), Color("ffae14"), Color("16e878")]  # Rot, Gelb, Grün

var _of := {}  # Anlage -> [[Nummer im Netz, Gruppe, welches Licht], ...]

func setup() -> void:
	var places: Array[Transform3D] = []
	var colors: Array[Color] = []
	for plant in Signals.plants:
		_of[plant] = []
		for g in plant.groups:
			var radius := WALK if g.is_walk() else CAR
			var kinds := [0, 2] if g.is_walk() else [0, 1, 2]
			for mast: Array in g.masts:
				var foot := Transform3D(Basis(Vector3.UP, deg_to_rad(mast[3])), Terrain.on(mast[1], -mast[2]))
				for head: Vector2 in HEADS[mast[0]]:
					for i in kinds.size():
						_of[plant].append([places.size(), g, kinds[i]])
						places.append(foot * Transform3D(Basis(Vector3.UP, PI), Vector3(head.x, head.y - i * (2.0 * radius + GAP), -FRONT)))
						colors.append(COLORS[kinds[i]])
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.mesh.size = Vector2(2.0, 2.0)
	multimesh.instance_count = places.size()
	for i in places.size():
		multimesh.set_instance_transform(i, places[i])
		multimesh.set_instance_color(i, colors[i])
	var area := City.AREA
	custom_aabb = AABB(Vector3(area.position.x, -60.0, area.position.y), Vector3(area.size.x, 160.0, area.size.y))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = ShaderMaterial.new()
	material_override.shader = preload("res://shaders/ampel.gdshader")
	material_override.render_priority = 101  # nach den Tuschelinien

## Die Lichter einer Anlage so stellen, wie ihre Gruppen gerade geschaltet sind
func show_plant(plant: Signals.Plant) -> void:
	for lamp: Array in _of[plant]:
		var g: Signals.Group = lamp[1]
		var kind := 0.0 if not g.is_walk() else (1.0 if lamp[2] == 0 else 2.0)
		multimesh.set_instance_custom_data(lamp[0], Color(kind, float(is_lit(g, lamp[2])), WALK if g.is_walk() else CAR))

## Leuchtet dieses Licht (0 Rot, 1 Gelb, 2 Grün)?
static func is_lit(g: Signals.Group, light: int) -> bool:
	match light:
		0:
			return g.state == Signals.RED or g.state == Signals.READY
		1:
			return g.state == Signals.READY or g.state == Signals.AMBER
	return g.state == Signals.GREEN
