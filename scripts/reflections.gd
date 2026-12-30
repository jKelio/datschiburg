class_name Reflections
extends Node
## Spiegelungen mit Raytracing: In Fenstern, Lack und Wasser steht die ganze Stadt, auch was gerade nicht im Bild ist.
##
## setup() sammelt beim Start alle Netze der Stadt ein, strahlen_packen.glsl legt sie auf der Grafikkarte zurecht. In jedem Bild schickt
## strahlen.glsl für die spiegelnden Bildpunkte Strahlen hindurch, bevor Godot die Oberflächen zeichnet. Deren Shader holen sich das
## Ergebnis mit spiegelbild() aus spiegel.gdshaderinc.
## Das können nur Grafikkarten mit Strahlabfragen. Auf allen anderen bleiben die Spiegelungen von Godot, die nur zeigen, was im Bild ist.

## Shader der Oberfläche -> Nummer in strahlen.glsl. Was hier fehlt, spiegelt sich nicht: Gras, Drähte, Schilder, Markierungen.
const KINDS := {stein = 0, fassade = 1, dach = 2, moebel = 3, laub = 4, rinde = 5, fahrzeug = 6, zug = 7, gleis = 8, wasser = 9, boden = 10, scheibe = 11}  # 12 sind Menschen, siehe strahlen_figur.glsl
const RAYS := 2           # Strahlen je Bildpunkt
const REACH := 130.0      # so weit weg spiegeln sich Autos und Bahnen
const MOST := 600         # so viele bewegte Teile höchstens
const STACK := 900000     # so viele Ecken gehen auf einmal zur Grafikkarte
const CROWD := 25         # so viele Menschen spiegeln sich höchstens, die nächsten zuerst
const BODY := 9000        # so viele Dreiecke darf einer haben
const BONES := 25         # Knochen ohne die Finger
const SIGHT := 45.0       # so weit weg darf er sein
const MESH := 4           # Maschenweite des Bodens in Metern, an Kanälen und Böschungen 1
const BENT := 0.25        # so krumm darf er in einer großen Masche sein, in Metern über fünf Stellen zusammen
const CELL := 16.0        # Feld für die Lampen, höchstens LAMPS in jedem
const LAMPS := 16
const SKY := Vector2i(256, 128)
const BITS := RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT | RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT | RenderingDevice.BUFFER_CREATION_AS_STORAGE_BIT

## Ein Netz, das öfter vorkommt oder sich bewegt
class Shape:
	var blas: RID
	var first := 0   # erster Satz seiner festen Flächen
	var solid := 0   # Zahl ihrer Dreiecke
	var leaves := 0  # dasselbe für das Laub, durch das Strahlen fallen können
	var leafy := 0

## Ein Platz für einen Menschen, sein Netz wird immer wieder neu gebaut
class Double extends Shape:
	var figure: Variant = null           # Figure
	var skeleton: RID
	var corner := 0                      # Beginn in _limbs
	var rank := 0                        # der wievielte von der Kamera aus
	var parts: Array[PackedInt32Array] = []  # [Beginn des Netzes, Zahl seiner Ecken, erste Nummer, Dreiecke, davor schon belegte Dreiecke]
	var looks: Array[PackedByteArray] = []   # Farben und Muster dazu
	var bones := 0                       # wo seine Knochen in diesem Bild liegen
	var dressed := false

class Effect extends CompositorEffect:
	var host: Reflections
	func _init() -> void:
		effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_OPAQUE
		access_resolved_depth = true
		needs_normal_roughness = true
	func _render_callback(_type: int, data: RenderData) -> void:
		if is_instance_valid(host):
			host._draw(data)

var rd: RenderingDevice
var active := false       # die Grafikkarte kann es
var shown := false        # und es ist eingeschaltet
var rays := RAYS
var check := 0            # 1 = Prüfbild: die ganze Stadt mit Strahlen gezeichnet, 2 = Abweichung davon messen
var counts := {}          # Zahlen für den Selbsttest
var _main: Node
var _daylight: Daylight
var _effect := Effect.new()
var _picture := Texture2DRD.new()
var _size := Vector2i.ZERO
var _drawn := false          # steht in _picture schon ein Spiegelbild?
var _wanted := Vector2i.ZERO # so groß zeichnet Godot gerade
var _eye := Vector3.INF
var _jobs: Array[Dictionary] = []
var _triangles := 0
var _extra := 0
var _shapes := {}         # Netz -> Shape
var _many: Array = []     # alles Feste: [Shape, Lagen, von beiden Seiten sichtbar]
var _corners: RID
var _records: RID
var _more: RID
var _things: RID
var _scene: RID
var _sky: RID
var _town: RID            # was fest steht
var _moving: RID
var _fixed := 0           # Zahl der festen Instanzen
var _shader: RID
var _pipeline: RID
var _set: RID
var _smooth: RID
var _lamp_list: RID
var _lamp_grid: RID
var _kept: Array = []     # Bilder, die nur auf der Grafikkarte gebraucht werden
var _own: Array[RID] = [] # alles, was am Ende wieder frei werden muss, in der Reihenfolge des Anlegens
var _parts: Array = []    # bewegte Teile in der Nähe: [Knoten, Shape, Farbe, Lichter]
var _slots: Array[RDAccelerationStructureInstance] = []
var _next := 0.0
var _next_sky := 0.0
var _sky_hour := -1.0
var _settling := 0
var _ambient := PackedFloat32Array()

func _keep(id: RID) -> RID:
	_own.append(id)
	return id

static func possible() -> bool:
	var device := RenderingServer.get_rendering_device()
	return device != null and device.has_feature(RenderingDevice.SUPPORTS_RAY_QUERY)

func setup(main: Node, daylight: Daylight) -> void:
	var wish := ""
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--strahlen="):
			wish = word.trim_prefix("--strahlen=")
	set_process(false)
	if wish == "aus" or not possible():
		return
	check = 1 if wish == "bild" else 2 if wish == "messen" else 0
	if wish.is_valid_int():
		rays = wish.to_int()
	_main = main
	_daylight = daylight
	rd = RenderingServer.get_rendering_device()
	var start := Time.get_ticks_msec()
	_collect()
	var gathered := Time.get_ticks_msec()
	_pack()
	_lights()
	_open()
	_dress()
	counts.ms = Time.get_ticks_msec() - start
	if "--luft" in OS.get_cmdline_user_args():
		print("Strahlen: %d Dreiecke, %d feste Dinge, %d Netze, %d ms, davon Sammeln %d" % [_triangles, _fixed, _shapes.size(), counts.ms, gathered - start])
	_effect.host = self
	if check:
		_effect.effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
		_effect.access_resolved_color = true
	var compositor := Compositor.new()
	compositor.compositor_effects = [_effect]
	daylight.world.compositor = compositor
	RenderingServer.global_shader_parameter_set("spiegelwelt", _picture)
	RenderingServer.frame_pre_draw.connect(_look)
	active = true
	turn(true)
	set_process(true)

## An- und ausschalten. Ohne Strahlen spiegelt Godot, was gerade im Bild ist, mit ihnen sähe man alles doppelt.
func turn(on: bool) -> void:
	shown = on and active
	_drawn = false
	_effect.enabled = shown
	_daylight.env.ssr_enabled = not shown

# ---------------------------------------------------------------------------------------------------- Einsammeln
## Alles, was in der Welt steht, der Reihe nach: feste Netze kommen in eine einzige Struktur, vielfache Netze werden Instanzen.
func _collect() -> void:
	var fixed: Array = []      # [Netz, Fläche, Material, Lage]
	var hedges: Array = []
	var many: Array = []       # [Shape, Lagen]
	var todo: Array[Node] = [_main]
	while todo:
		var node: Node = todo.pop_back()
		if node is Car or node is Tram or node is Train or node is Player or node is Passerby or node is Pigeons or node is Lawn or node is CanvasItem or node is CanvasLayer:
			continue
		todo.append_array(node.get_children())
		if node is MeshInstance3D and node.mesh and node.skin == null and node.visible and not node.name.contains("_fein"):
			for i: int in node.mesh.get_surface_count():
				var material: Material = node.get_active_material(i)
				var id := _name(material)
				if id == "laub":
					hedges.append([node.mesh, i, material, node.global_transform])
				elif id != "boden" and id != "scheibe" and KINDS.has(id):
					fixed.append([node.mesh, i, material, node.global_transform])
		elif node is MultiMeshInstance3D and node.multimesh and node.visibility_range_begin == 0.0:
			var shape := _shape(node.multimesh.mesh, range(node.multimesh.mesh.get_surface_count()).map(func(i: int): return node.material_override if node.material_override else node.multimesh.mesh.surface_get_material(i)))
			if shape:
				var places: Array[Transform3D] = []
				for i: int in node.multimesh.instance_count:
					places.append(node.global_transform * node.multimesh.get_instance_transform(i))
				many.append([shape, places])
	# Was fährt: Karosserien, Räder und Wagen, jedes Netz nur einmal
	for car: Car in _main.cars + Traffic.cars:
		_of_car(car)
	for tram: Tram in _main.trams:
		_of_tram(tram)
	for id: String in Train.WAGONS:
		var wagon := Train.wagon(id)
		_shape_of(wagon)
		wagon.free()

	var town := Shape.new()
	town.first = _triangles
	for part: Array in fixed:
		_add(part[0], part[1], part[2], part[3])
	town.solid = _triangles - town.first
	_shapes["Stadt"] = town
	var ground := Shape.new()
	ground.first = _triangles
	_ground(ground)
	_shapes["Boden"] = ground
	var green := Shape.new()
	green.first = _triangles
	for part: Array in hedges:
		_add(part[0], part[1], part[2], part[3])
	green.solid = _triangles - green.first
	_shapes["Hecken"] = green
	counts.stadt = town.solid
	counts.hecken = green.solid
	counts.boden = ground.solid + ground.leafy
	_many = [[town, [Transform3D()], false], [ground, [Transform3D()], true]]  # der Boden auch von unten, sonst sieht man in die Fugen zwischen den Maschen
	if green.solid:
		_many.append([green, [Transform3D()], true])
	for entry: Array in many:
		_many.append([entry[0], entry[1], entry[0].leafy > 0])

static func _name(material: Material) -> String:
	return material.shader.resource_path.get_file().get_basename() if material is ShaderMaterial and material.shader else ""

func _shape_of(part: MeshInstance3D) -> Shape:
	return _shape(part.mesh, range(part.mesh.get_surface_count()).map(func(i: int): return part.get_active_material(i)))

func _shape(mesh: Mesh, materials: Array) -> Shape:
	if _shapes.has(mesh):
		return _shapes[mesh]
	if _corners.is_valid():
		return null  # was erst nach dem Start dazukommt, spiegelt sich nicht
	var shape := Shape.new()
	for leafy in [false, true]:
		var start := _triangles
		for i in materials.size():
			var id := _name(materials[i])
			if KINDS.has(id) and (id == "laub") == leafy and not (id == "scheibe" and not materials.any(func(m: Material): return _name(m) == "fahrzeug")):
				_add(mesh, i, materials[i], Transform3D())
		if leafy:
			shape.leaves = start
			shape.leafy = _triangles - start
		else:
			shape.first = start
			shape.solid = _triangles - start
	_shapes[mesh] = shape if shape.solid + shape.leafy else null
	return _shapes[mesh]

func _add(mesh: Mesh, surface: int, material: Material, place: Transform3D) -> void:
	var id := _name(material)
	var kind: int = KINDS[id]
	if id == "laub":
		kind |= int(material.get_shader_parameter("schicht")) << 8
	elif id == "rinde":
		kind |= int(material.get_shader_parameter("platane") == true) << 8
	elif id == "fahrzeug":
		kind |= int(mesh.surface_get_material(surface) != null and mesh.surface_get_material(surface).resource_name == "Lack") << 16
	var arrays := mesh.surface_get_arrays(surface)
	if id == "laub" or id == "rinde":
		_coarse(mesh, surface, arrays)
	var size: int = (arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	_jobs.append({arrays = arrays, kind = kind, place = place, first = _triangles, size = size, extra = _extra})
	_triangles += size
	_extra += size * (10 if id == "fassade" else 3 if id == "laub" else 0)

## Im Spiegelbild genügt die Stufe, die sonst ab 40 m gezeichnet wird
func _coarse(mesh: Mesh, surface: int, arrays: Array) -> void:
	var levels: Array = RenderingServer.mesh_get_surface(mesh.get_rid(), surface).get("lods", [])
	if levels.is_empty():
		return
	var bytes: PackedByteArray = levels[0].index_data
	if arrays[Mesh.ARRAY_VERTEX].size() > 65535:
		arrays[Mesh.ARRAY_INDEX] = bytes.to_int32_array()
		return
	var wide := PackedInt32Array()
	wide.resize(bytes.size() / 2)
	for i in wide.size():
		wide[i] = bytes.decode_u16(i * 2)
	arrays[Mesh.ARRAY_INDEX] = wide

## Der Boden in großen Maschen, in kleinen dort, wo er sich krümmt. An den Kanälen spart der Shader ihn aus, dort muss jeder Strahl nachsehen.
func _ground(ground: Shape) -> void:
	var last := (Terrain._width - 1) / MESH
	var rows: Array = []
	rows.resize(last)
	var task := WorkerThreadPool.add_group_task(_row.bind(rows, last), last)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var place := Transform3D(Basis(), Vector3(City.AREA.position.x, 0.0, City.AREA.position.y))
	for kind in 3:  # große Maschen, kleine Maschen, am Wasser
		var cells := PackedInt32Array()
		for row: Array in rows:
			cells.append_array(row[kind])
		if kind == 2:
			ground.leaves = _triangles
			ground.leafy = cells.size() * 2
		_jobs.append({cells = cells, kind = KINDS.boden, place = place, first = _triangles, size = cells.size() * 2, extra = 0, wide = MESH if kind == 0 else 1})
		_triangles += cells.size() * 2
	ground.solid = ground.leaves - ground.first

func _row(z: int, rows: Array, last: int) -> void:
	var out: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	var width := Terrain._width
	var near := Terrain._near
	var map := Quays._map
	var top := z * MESH * width
	var half := MESH / 2
	var side := Quays._side
	var spots := PackedInt32Array()  # Bildpunkte der Uferkarte, je Zeile und Spalte drei: Rand, Mitte, Rand
	for i in last * 2 + 1:
		spots.append(mini(int(i * half * Quays._scale), side - 1))
	for x in last:
		var i := top + x * MESH
		var a := near[i]
		var b := near[i + MESH]
		var c := near[i + MESH * width]
		var d := near[i + MESH * width + MESH]
		var kind := 0
		if absf(near[i + half] * 2.0 - a - b) + absf(near[i + half * width] * 2.0 - a - c) + absf(near[i + half * width + half] * 2.0 - a - d) \
				+ absf(near[i + MESH * width + half] * 2.0 - c - d) + absf(near[i + half * width + MESH] * 2.0 - b - d) > BENT:
			kind = 1
		for k in 9:  # Die Karte kennt nur Stellen bis vier Meter vom Ufer
			if map[spots[z * 2 + k / 3] * side + spots[x * 2 + k % 3]]:
				kind = 2
				break
		if kind == 0:
			out[0].append(x * MESH | z * MESH << 16)
		else:
			for k in MESH * MESH:
				out[kind].append(x * MESH + k % MESH | (z * MESH + k / MESH) << 16)
	rows[z] = out

# ---------------------------------------------------------------------------------------------------- Zur Grafikkarte
class Stack:
	var points := PackedVector3Array()
	var numbers := PackedInt32Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var own: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray(), PackedByteArray(), PackedByteArray()]
	var orders: Array[PackedByteArray] = []
	var sizes := PackedInt32Array()

	func add(job: Dictionary) -> void:
		var arrays: Array = job.arrays
		var first := points.size()
		var more: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var place: Transform3D = job.place
		var b := place.basis
		var o := place.origin
		var lines := PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z]).to_byte_array()
		lines.append_array(PackedInt32Array([first, numbers.size(), job.size, job.first, job.kind, job.extra, int(not arrays[Mesh.ARRAY_INDEX]), 0]).to_byte_array())
		orders.append(lines)
		sizes.append(job.size)
		points.append_array(more)
		if arrays[Mesh.ARRAY_INDEX]:
			numbers.append_array(arrays[Mesh.ARRAY_INDEX])
		if arrays[Mesh.ARRAY_NORMAL]:
			normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		normals.resize(points.size())
		if arrays[Mesh.ARRAY_COLOR]:
			colors.append_array(arrays[Mesh.ARRAY_COLOR])
		else:
			var white := PackedColorArray()
			white.resize(more.size())
			white.fill(Color.WHITE)
			colors.append_array(white)
		if arrays[Mesh.ARRAY_TEX_UV]:
			uv.append_array(arrays[Mesh.ARRAY_TEX_UV])
		uv.resize(points.size())
		if (job.kind & 255) == KINDS.fassade:
			uv2.append_array(arrays[Mesh.ARRAY_TEX_UV2])
			for i in 4:
				own[i].append_array(arrays[Mesh.ARRAY_CUSTOM0 + i])

func _pack() -> void:
	_corners = _keep(rd.vertex_buffer_create(_triangles * 36, PackedByteArray(), BITS))
	_records = _keep(rd.storage_buffer_create((_triangles + CROWD * BODY) * 16))  # dahinter die Menschen
	_more = _keep(rd.storage_buffer_create(maxi(_extra, 4) * 4))
	var shader := rd.shader_create_from_spirv((load("res://shaders/strahlen_packen.glsl") as RDShaderFile).get_spirv())
	var pipeline := rd.compute_pipeline_create(shader)
	for walls: bool in [true, false]:  # nur Fassaden haben Zusatzdaten, darum stehen sie für sich
		var stack := Stack.new()
		for job in _jobs:
			if job.has("cells") or (job.kind & 255 == KINDS.fassade) != walls:
				continue
			stack.add(job)
			if stack.points.size() > STACK:
				_send(stack, shader, pipeline)
				stack = Stack.new()
		if stack.orders:
			_send(stack, shader, pipeline)
	for job in _jobs:
		if job.has("cells") and job.size:
			var stack := Stack.new()
			stack.numbers = job.cells
			var o: Vector3 = job.place.origin
			var lines := PackedFloat32Array([1, 0, 0, o.x, 0, 1, 0, o.y, 0, 0, 1, o.z]).to_byte_array()
			lines.append_array(PackedInt32Array([Terrain._width, 0, job.size, job.first, job.kind, 0, 0, job.wide]).to_byte_array())
			stack.orders.append(lines)
			stack.sizes.append(job.size)
			_send(stack, shader, pipeline, Terrain._near.to_byte_array())
	rd.free_rid(shader)
	_jobs.clear()

func _send(stack: Stack, shader: RID, pipeline: RID, points := PackedByteArray()) -> void:
	var sources: Array[PackedByteArray] = [points if points else stack.points.to_byte_array(), stack.numbers.to_byte_array(), stack.normals.to_byte_array(), stack.colors.to_byte_array(),
		stack.uv.to_byte_array(), stack.uv2.to_byte_array(), stack.own[0], stack.own[1], stack.own[2], stack.own[3]]
	var buffers: Array[RID] = []
	var uniforms: Array[RDUniform] = []
	for i in sources.size():
		if sources[i].is_empty():
			sources[i].resize(16)
		buffers.append(rd.storage_buffer_create(sources[i].size(), sources[i]))
		uniforms.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, i, [buffers[i]]))
	for target: Array in [[10, _corners], [11, _records], [12, _more]]:
		uniforms.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, target[0], [target[1]]))
	var bound := rd.uniform_set_create(uniforms, shader, 0)
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, pipeline)
	rd.compute_list_bind_uniform_set(list, bound, 0)
	for i in stack.orders.size():
		rd.compute_list_set_push_constant(list, stack.orders[i], stack.orders[i].size())
		rd.compute_list_dispatch(list, ceili(stack.sizes[i] / 64.0), 1, 1)
	rd.compute_list_end()
	for id in buffers:
		rd.free_rid(id)

static func _uniform(type: int, binding: int, ids: Array) -> RDUniform:
	var out := RDUniform.new()
	out.uniform_type = type
	out.binding = binding
	for id: RID in ids:
		out.add_id(id)
	return out

func _build(shape: Shape) -> void:
	var parts: Array[RDAccelerationStructureGeometry] = []
	for part: Array in [[shape.first, shape.solid, true], [shape.leaves, shape.leafy, false]]:
		if part[1] == 0 and not parts.is_empty():
			continue
		var geometry := RDAccelerationStructureGeometry.new()
		geometry.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT if part[2] and shape != _shapes["Hecken"] else 0
		geometry.vertex_buffer = _corners
		geometry.vertex_offset = part[0] * 36
		geometry.vertex_stride = 12
		geometry.vertex_count = part[1] * 3
		geometry.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
		parts.append(geometry)
	shape.blas = _keep(rd.blas_create(parts, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT))
	rd.blas_build(shape.blas)

func _slot(shape: Shape, place: Transform3D, number: int, both: bool) -> RDAccelerationStructureInstance:
	var slot := RDAccelerationStructureInstance.new()
	slot.blas = shape.blas
	slot.transform = place
	slot.id = number
	slot.mask = 255
	slot.hit_sbt_range = 1 << 32
	slot.flags = RenderingDevice.ACCELERATION_STRUCTURE_INSTANCE_TRIANGLE_FACING_CULL_DISABLE_BIT if both else 0
	return slot

## Lampen auf Felder verteilt, damit ein Treffer nur die in seiner Nähe fragen muss
func _lights() -> void:
	var list := PackedFloat32Array()
	var side := int(City.AREA.size.x / CELL)
	var cells := {}
	var all: Array = []  # [Stelle, Reichweite, Farbe, Abfall, Richtung, Öffnung]
	for bulb: Lamps.Bulb in _main.lamps.bulbs:
		all.append([bulb.at, bulb.reach, bulb.color.srgb_to_linear() * bulb.energy(), bulb.fall, Vector3.FORWARD, 1.0])
	for flood: SpotLight3D in _main.lamps.floods:
		all.append([flood.global_position, flood.spot_range, flood.light_color.srgb_to_linear() * float(flood.get_meta("staerke")), flood.spot_attenuation, -flood.global_basis.z, cos(deg_to_rad(flood.spot_angle))])
	for i in all.size():
		var at: Vector3 = all[i][0]
		var reach: float = all[i][1]
		var tone: Color = all[i][2]
		var way: Vector3 = all[i][4]
		list.append_array([at.x, at.y, at.z, reach, tone.r, tone.g, tone.b, all[i][3], way.x, way.y, way.z, all[i][5]])
		var here := Vector2(at.x, at.z) - City.AREA.position
		for x in range(maxi(int((here.x - reach) / CELL), 0), mini(int((here.x + reach) / CELL), side - 1) + 1):
			for z in range(maxi(int((here.y - reach) / CELL), 0), mini(int((here.y + reach) / CELL), side - 1) + 1):
				var far := here.distance_to((Vector2(x, z) + Vector2(0.5, 0.5)) * CELL)
				if far < reach + CELL * 0.7:
					cells.get_or_add(z * side + x, []).append(Vector2(far / maxf(tone.g * reach, 0.01), i))
	var grid := PackedInt32Array()
	grid.resize(side * side * LAMPS)
	grid.fill(-1)
	for cell: int in cells:
		var near: Array = cells[cell]
		near.sort()
		for i in mini(near.size(), LAMPS):
			grid[cell * LAMPS + i] = int(near[i].y)
	_lamp_list = _keep(rd.storage_buffer_create(list.size() * 4, list.to_byte_array()))
	_lamp_grid = _keep(rd.storage_buffer_create(grid.size() * 4, grid.to_byte_array()))

func _open() -> void:
	for shape: Variant in _shapes.values():
		if shape:
			_build(shape)
	var slots: Array[RDAccelerationStructureInstance] = []
	var table := PackedInt32Array()
	for entry: Array in _many:
		for place: Transform3D in entry[1]:
			slots.append(_slot(entry[0], place, slots.size(), entry[2]))
			table.append_array([entry[0].first, entry[0].leaves, -1, 0])
	_fixed = slots.size()
	counts.fest = _fixed
	_town = _keep(rd.tlas_create(_fixed, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT))
	rd.tlas_build(_town, slots)
	_moving = _keep(rd.tlas_create(MOST + 1, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_BUILD_BIT))
	var hidden := _slot(_many[-1][0], Transform3D(Basis(), Vector3(0, -9000, 0)), 0, false)
	hidden.mask = 0
	_slots = [hidden]  # leer darf die Struktur nicht sein
	rd.tlas_build(_moving, _slots)
	table.resize(table.size() + (MOST + 1) * 4)
	_things = _keep(rd.storage_buffer_create(table.size() * 4, table.to_byte_array()))
	_many.clear()

	_shader = _keep(rd.shader_create_from_spirv((load("res://shaders/strahlen.glsl") as RDShaderFile).get_spirv()))
	_pipeline = _keep(rd.compute_pipeline_create(_shader))
	_scene = _keep(rd.uniform_buffer_create(256))
	var soft := RDSamplerState.new()
	soft.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	soft.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	soft.mip_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_smooth = _keep(rd.sampler_create(soft))
	var uniforms: Array[RDUniform] = [_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 0, [_town]), _uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 1, [_moving])]
	for buffer: RID in [_records, _more, _things, _lamp_list, _lamp_grid]:
		uniforms.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, uniforms.size(), [buffer]))
	for picture: Array in [[load("res://assets/stadt/boden_sdf.png"), false], [load("res://assets/stadt/boden_belag.png"), false], [Quays.texture(), false], [load("res://assets/material/laub.webp"), true], [load("res://assets/material/laeden.webp"), true]]:
		_kept.append(picture[0])
		uniforms.append(_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, uniforms.size(), [_smooth, RenderingServer.texture_get_rd_texture(picture[0].get_rid(), picture[1])]))
	_set = _keep(rd.uniform_set_create(uniforms, _shader, 0))
	_sky = _keep(rd.texture_create(_format(SKY, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT), RDTextureView.new()))

static func _format(size: Vector2i, kind: int, usage: int) -> RDTextureFormat:
	var out := RDTextureFormat.new()
	out.width = size.x
	out.height = size.y
	out.format = kind
	out.usage_bits = usage
	return out

# ---------------------------------------------------------------------------------------------------- Menschen
const COLORS := ["haut", "haar", "auge", "lippen", "oberteil", "akzent", "hose", "schuhe", "strumpf", "hut", "krawatte"]  # Reihenfolge wie in strahlen_figur.glsl
var _people: Array[Double] = []
var _cloth := {}                      # Netz -> [Beginn, Zahl der Ecken, erste Nummer, Dreiecke]
var _limbs: RID
var _bones: RID
var _bend: RID
var _bend_set: RID
var _used := PackedInt32Array()       # Knochen des Netzes, die es ohne Finger braucht
var _poses := PackedVector3Array()
var _work: Array[Double] = []         # wer in diesem Bild neu verformt wird

## Alle Köpfe, Oberteile und Hosen einmal zur Grafikkarte, dazu Platz für CROWD Menschen
func _dress() -> void:
	var raw := PackedByteArray()
	var numbers := PackedByteArray()
	var names := PackedInt32Array()
	for who: String in Figure.people():
		if not Figure._bodies.has(who):
			Figure._bodies[who] = load("res://assets/figur/%s.glb" % who)
		var body: Node = Figure._bodies[who].instantiate()
		for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			var data := RenderingServer.mesh_get_surface(part.mesh.get_rid(), 0)
			var order: PackedByteArray = data.index_data
			for level: Dictionary in data.lods:  # Haare fallen in groben Stufen auseinander, Stoff nicht
				if level.index_data.size() / 6 >= (3000 if part.name.begins_with("kopf") else 1000):
					order = level.index_data
			_cloth[part.mesh] = PackedInt32Array([raw.size() / 4, data.vertex_count, numbers.size() / 2, order.size() / 6])
			raw.append_array(data.vertex_data)
			raw.append_array(data.attribute_data)
			raw.append_array(data.skin_data)
			numbers.append_array(order)
			if names.is_empty():  # in allen Dateien dieselbe Reihenfolge
				var place := {}
				for i in part.skin.get_bind_count():
					var id := String(part.skin.get_bind_name(i))
					var finger := ["thumb", "index", "middle", "ring", "pinky"].any(func(f: String): return id.begins_with(f))
					if not finger:
						place[id] = _used.size()
						_used.append(i)
				for i in part.skin.get_bind_count():
					var id := String(part.skin.get_bind_name(i))
					names.append(place[id] if place.has(id) else place["hand_" + id.right(1)])
		body.free()
	numbers.resize(ceili(numbers.size() / 4.0) * 4)
	_limbs = _keep(rd.vertex_buffer_create(CROWD * BODY * 36, PackedByteArray(), BITS))
	_bones = _keep(rd.storage_buffer_create(CROWD * BONES * 48))
	var shader := _keep(rd.shader_create_from_spirv((load("res://shaders/strahlen_figur.glsl") as RDShaderFile).get_spirv()))
	_bend = _keep(rd.compute_pipeline_create(shader))
	var skin: Texture = load("res://assets/figur/farbe.webp")
	_kept.append(skin)
	var uniforms: Array[RDUniform] = []
	for buffer: RID in [_keep(rd.storage_buffer_create(raw.size(), raw)), _keep(rd.storage_buffer_create(numbers.size(), numbers)), _bones, _keep(rd.storage_buffer_create(names.size() * 4, names.to_byte_array())), _limbs, _records]:
		uniforms.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, uniforms.size(), [buffer]))
	uniforms.append(_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 6, [_smooth, RenderingServer.texture_get_rd_texture(skin.get_rid(), true)]))
	_bend_set = _keep(rd.uniform_set_create(uniforms, shader, 0))
	for i in CROWD:
		var place := Double.new()
		place.first = _triangles + i * BODY
		place.corner = i * BODY * 9
		var geometry := RDAccelerationStructureGeometry.new()
		geometry.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
		geometry.vertex_buffer = _limbs
		geometry.vertex_offset = i * BODY * 36
		geometry.vertex_stride = 12
		geometry.vertex_count = BODY * 3
		geometry.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
		place.blas = _keep(rd.blas_create([geometry], RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_BUILD_BIT))
		_people.append(place)

## Wer sich gerade spiegeln darf: die Spielfigur und die Nächsten, die sich auch bewegen
func _call_people(eye: Vector3) -> void:
	var near: Array = []
	if _main.player.figure.is_visible_in_tree():
		near.append([-1.0, _main.player.figure])
	for who: Passerby in Crowd.people:
		if who.is_seen() and who.figure.visible:
			var gap := who.global_position.distance_squared_to(eye)
			if gap < SIGHT * SIGHT:
				near.append([gap, who.figure])
	near.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
	var rank := {}
	for i in mini(near.size(), CROWD):
		rank[near[i][1]] = i
	var free: Array[Double] = []
	for place in _people:
		if is_instance_valid(place.figure) and rank.has(place.figure):
			place.rank = rank[place.figure]
			rank.erase(place.figure)
		else:
			place.figure = null
			free.append(place)
	for figure: Figure in rank:
		_fit(free.pop_back(), figure, rank[figure])

func _fit(place: Double, figure: Figure, rank: int) -> void:
	place.figure = figure
	place.rank = rank
	place.dressed = false
	place.parts.clear()
	place.looks.clear()
	var used := 0
	for part: MeshInstance3D in figure._skeleton.find_children("*", "MeshInstance3D", true, false):
		if not _cloth.has(part.mesh):
			continue  # was jemand in der Hand trägt
		var cloth: PackedInt32Array = _cloth[part.mesh].duplicate()
		cloth[3] = mini(cloth[3], BODY - used)
		cloth.append(used)
		used += cloth[3]
		place.parts.append(cloth)
		place.skeleton = part.get_skin_reference().get_skeleton()
		var material: ShaderMaterial = part.material_override
		var tones := PackedInt32Array()
		for id: String in COLORS:
			tones.append((material.get_shader_parameter(id) as Color).to_abgr32())
		tones.append(material.get_shader_parameter("muster"))
		var look := tones.to_byte_array()
		look.append_array(PackedFloat32Array([material.get_shader_parameter("schminke"), material.get_shader_parameter("bart"), 0.0, 0.0]).to_byte_array())
		place.looks.append(look)
	place.solid = used

## Haltung aller, die in diesem Bild dran sind: der Spieler immer, wer weiter weg ist, seltener
func _pose() -> void:
	_work.clear()
	_poses.clear()
	var beat := Engine.get_frames_drawn()
	for i in _people.size():
		var who := _people[i]
		if not is_instance_valid(who.figure) or who.parts.is_empty() or who.dressed and (beat + i) % (1 if who.rank == 0 else 2 if who.rank < 7 else 4) > 0:
			continue
		who.bones = _poses.size() / 4
		for bone in _used:
			var at := RenderingServer.skeleton_bone_get_transform(who.skeleton, bone)
			_poses.append(at.basis.x)
			_poses.append(at.basis.y)
			_poses.append(at.basis.z)
			_poses.append(at.origin)
		_work.append(who)

func _bend_people() -> void:
	if _work.is_empty():
		return
	rd.buffer_update(_bones, 0, _poses.size() * 12, _poses.to_byte_array())
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, _bend)
	rd.compute_list_bind_uniform_set(list, _bend_set, 0)
	for what: int in [1, 0]:  # erst einkleiden, wer neu ist, dann alle verformen
		for who in _work:
			if what == 1 and who.dressed:
				continue
			for i in who.parts.size():
				_order(list, who, who.parts[i], who.looks[i], what)
			if what == 1 and who.solid < BODY:
				_order(list, who, PackedInt32Array([0, 0, 0, BODY - who.solid, who.solid]), who.looks[0], 2)
			who.dressed = true
		rd.compute_list_add_barrier(list)
	rd.compute_list_end()
	for who in _work:
		rd.blas_build(who.blas)
	_work.clear()

func _order(list: int, who: Double, part: PackedInt32Array, look: PackedByteArray, what: int) -> void:
	var bytes := PackedInt32Array([part[0], part[1], part[2], part[3], who.corner + part[4] * 9, who.first + part[4], who.bones, what]).to_byte_array()
	bytes.append_array(look)
	rd.compute_list_set_push_constant(list, bytes, bytes.size())
	rd.compute_list_dispatch(list, ceili(part[3] / 64.0), 1, 1)

# ---------------------------------------------------------------------------------------------------- Jedes Bild
func _process(delta: float) -> void:
	if not shown:
		return
	_next -= delta
	if _next < 0.0:
		_next = 0.2
		_gather()
	_next_sky -= delta
	if _daylight.hour != _sky_hour:
		_next_sky = minf(_next_sky, 0.3) if _sky_hour >= 0.0 else INF  # nach dem Start ist die Himmelskarte noch leer
		_sky_hour = _daylight.hour
		_settling = 16  # Godot verteilt die neue auf viele Bilder
	elif _settling > 0:
		_settling -= 1
		if _settling == 0:
			_next_sky = 0.0
	if _next_sky <= 0.0:
		_next_sky = 20.0
		_see_sky()

## Der Himmel klein als Bild, dazu das Licht, das er auf Flächen in sechs Richtungen wirft
func _see_sky() -> void:
	var env := _daylight.env.get_rid()
	var picture := RenderingServer.environment_bake_panorama(env, false, SKY)
	if picture == null or picture.is_empty():
		return
	picture.convert(Image.FORMAT_RGBAH)
	rd.texture_update(_sky, 0, picture.get_data())
	var soft := RenderingServer.environment_bake_panorama(env, true, Vector2i(16, 8))
	_ambient.clear()
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var x := fposmod(atan2(-way.x, -way.z) / TAU, 1.0) * 16.0
		var y := acos(way.y) / PI * 8.0
		var c := soft.get_pixel(int(x) % 16, clampi(int(y), 0, 7))
		_ambient.append_array([c.r, c.g, c.b, 1.0])

func _of_car(car: Car) -> Array:
	var out: Array = []
	var glow := car._lights
	for part: MeshInstance3D in _pieces(car):
		out.append([part, _shape_of(part), car.color, int(glow.z >= 1.5) | int(glow.z >= 1.5) << 1])
	return out

func _pieces(car: Car) -> Array:
	if not car.has_meta("teile"):
		var list: Array = [car._body]
		for node in car.get_children():
			if node is MeshInstance3D and node.name == "Taxischild":
				list.append(node)
		for wheel in car._wheels:
			for node in wheel.get_children():
				if node is MeshInstance3D:
					list.append(node)
		car.set_meta("teile", list)
	return car.get_meta("teile")

func _of_tram(tram: Tram) -> Array:
	var out: Array = []
	for i in tram._nodes.size():
		var part: MeshInstance3D = tram._nodes[i].get_child(0)
		if Tram.PARTS[i][0] != "Balg" and tram._nodes[i].visible:
			out.append([part, _shape_of(part), Color.WHITE, 1 if i == 0 else 2 if i == tram._nodes.size() - 1 else 0])
	return out

## Was sich bewegt und nah genug ist
func _gather() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	_parts.clear()
	for car: Variant in _main.cars + Traffic.cars:
		if is_instance_valid(car) and car.is_visible_in_tree() and car.global_position.distance_squared_to(eye) < REACH * REACH:
			_parts.append_array(_of_car(car))
	for tram: Tram in _main.trams:
		if tram._nodes[3].global_position.distance_squared_to(eye) < (REACH + 20.0) * (REACH + 20.0):
			_parts.append_array(_of_tram(tram))
	for train: Node in _main.railway.get_children():
		if train is Train:
			for wagon: Variant in train.wagons:
				if wagon.body and wagon.body.is_visible_in_tree() and wagon.body.global_position.distance_squared_to(eye) < (REACH + 20.0) * (REACH + 20.0):
					_parts.append([wagon.mesh, _shape_of(wagon.mesh), wagon.mesh.get_instance_shader_parameter("lack"), 0])
	_parts = _parts.filter(func(part: Array): return part[1] != null).slice(0, MOST - CROWD)
	_call_people(eye)
	counts.leute = 0
	for who in _people:
		if who.figure and who.parts:
			_parts.append([who.figure._skeleton, who, Color.WHITE, 0])
			counts.leute += 1
	var table := PackedInt32Array([0, 0, 0, 0])
	for i in _parts.size():
		if _slots.size() < i + 2:
			_slots.append(_slot(_parts[i][1], Transform3D(), _fixed + i + 1, true))
		_slots[i + 1].blas = _parts[i][1].blas
		table.append_array([_parts[i][1].first, 0, (_parts[i][2] as Color).to_abgr32(), _parts[i][3]])
	_slots.resize(_parts.size() + 1)
	rd.buffer_update(_things, _fixed * 16, table.size() * 4, table.to_byte_array())
	counts.bewegt = _parts.size()

## Direkt vor dem Zeichnen: Die Shader sollen das Spiegelbild nur für diese Kamera benutzen.
func _look() -> void:
	var camera := get_viewport().get_camera_3d()
	_eye = camera.get_camera_transform().origin if camera else Vector3.INF  # mit dem Versatz zur Seite, den CameraRig einstellt
	if _wanted != _size:
		_resize(_wanted)
	if shown:
		_pose()
	RenderingServer.global_shader_parameter_set("spiegelauge", Vector4(_eye.x, _eye.y, _eye.z, 1.0) if shown and _drawn and camera and check == 0 else Vector4.ZERO)

## Nur vor dem Zeichnen: Mitten im Bild verlören alle Materialien, die es benutzen, ihre Daten.
func _resize(size: Vector2i) -> void:
	var old := _picture.texture_rd_rid
	_size = size
	_drawn = false
	var usage := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	if OS.is_debug_build():
		usage |= RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT  # der Selbsttest liest es aus
	_picture.texture_rd_rid = rd.texture_create(_format(size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, usage), RDTextureView.new())
	RenderingServer.global_shader_parameter_set("spiegelwelt", _picture)  # noch einmal, sonst behalten die Shader das alte Bild
	if old.is_valid():
		rd.free_rid(old)

func _draw(data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not active or buffers == null or _ambient.is_empty():
		return
	var size := buffers.get_internal_size()
	if data.get_render_scene_data().get_cam_transform().origin.distance_squared_to(_eye) > 0.0001:
		return  # ein anderes Fenster, etwa für ein Vorschaubild
	_wanted = size
	if size != _size or size.x * size.y == 0:
		return
	for i in _parts.size():
		if is_instance_valid(_parts[i][0]):
			_slots[i + 1].transform = (_parts[i][0] as Node3D).global_transform
	_bend_people()
	rd.tlas_build(_moving, _slots)

	var frame := data.get_render_scene_data()
	var eye := frame.get_cam_transform()
	var lens := frame.get_cam_projection()
	var env := _daylight.env
	var sun := _daylight.light
	var from := sun.global_basis.z
	var tone := sun.light_color.srgb_to_linear() * sun.light_energy
	var haze := env.fog_light_color.srgb_to_linear() * env.fog_light_energy
	var town := _daylight.town
	var b := eye.basis
	var o := eye.origin
	var values := PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
		lens.x.x, absf(lens.y.y), lens.z.z, lens.w.z, from.x, from.y, from.z, 0.0, tone.r, tone.g, tone.b, 2.0 / (absf(lens.y.y) * size.y)])
	values.append_array(_ambient)
	values.append_array([haze.r, haze.g, haze.b, env.fog_sun_scatter, env.fog_depth_begin, env.fog_depth_end, env.fog_depth_curve, env.fog_density, town.x, town.y, town.z, town.w])
	var bytes := values.to_byte_array()
	bytes.append_array(PackedInt32Array([size.x, size.y, rays, check]).to_byte_array())
	rd.buffer_update(_scene, 0, bytes.size(), bytes)

	var target := buffers.get_color_layer(0) if check == 1 else _picture.texture_rd_rid
	var screen: Array[RDUniform] = [
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [_smooth, buffers.get_depth_layer(0)]),
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_smooth, buffers.get_texture("forward_clustered", "normal_roughness")]),
		_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 2, [target]),
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 3, [_smooth, _sky]),
		_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 4, [_scene]),
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 5, [_smooth, _sky if check < 2 else buffers.get_color_layer(0)])]
	rd.capture_timestamp("Strahlen Anfang")
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, _pipeline)
	rd.compute_list_bind_uniform_set(list, _set, 0)
	rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shader, 1, screen), 1)
	rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	rd.compute_list_end()
	rd.capture_timestamp("Strahlen Ende")
	_drawn = true

func _exit_tree() -> void:
	if not active:
		return
	turn(false)
	active = false
	RenderingServer.frame_pre_draw.disconnect(_look)
	_daylight.world.compositor = null
	RenderingServer.global_shader_parameter_set("spiegelauge", Vector4.ZERO)
	var old := _picture.texture_rd_rid
	_picture.texture_rd_rid = RID()
	if old.is_valid():
		rd.free_rid(old)
	_own.reverse()
	for id in _own:
		rd.free_rid(id)
	_own.clear()
