extends SceneTree
## Bilder sitzender Menschen für die Fenster der Züge: godot --path . --script werkzeuge/fahrgaeste.gd   (nicht mit --headless)
## Schreibt assets/material/fahrgaeste.webp, danach --import. Jede Zeile zeigt eine unserer Figuren, die letzte sitzt am Fahrerpult.
## Die Spalten zeigen sie von vorn, dann in Schritten von 30 Grad über die Seite bis von hinten, die andere Seite spiegelt der Shader.
## Farbe schon mit der Deckung malgenommen, so bleiben die Ränder auch verkleinert sauber.
const PEOPLE := 12
const VIEWS := 7
const TILE := 192
const FINE := 4          # so viel feiner wird gerechnet
const SPAN := 1.06       # so viele Meter zeigt ein Bild, vom Boden aus ab LOW. Beides steht auch in zug.gdshader.
const LOW := 0.44

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage := SubViewport.new()
	stage.size = Vector2i.ONE * TILE * FINE
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.use_hdr_2d = true  # liefert lineare Werte
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_CLEAR_COLOR
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.55
	stage.add_child(sky)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = SPAN
	stage.add_child(camera)
	var sun := DirectionalLight3D.new()  # das Licht kommt durch das Fenster, durch das man schaut
	sun.light_energy = 0.75
	stage.add_child(sun)
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var sheet := Image.create(VIEWS * TILE, PEOPLE * TILE, false, Image.FORMAT_RGBA8)
	for row in PEOPLE:
		var look := Figure.random_look(dice)
		if row == PEOPLE - 1:
			look = {body = "mann3", parts = [], skin = "d2a084", hair = "3a2b22", top = "2f3f55", pants = "2c3038", shoes = "26241f"}
			var who: Dictionary = Figure.people().mann3
			var top: String = who.oben.keys()[0]
			look.parts = ["kopf_" + String(who.oben[top].koepfe[0]), "oben_" + top, "unten_" + String(who.oben[top].unten[0])]
		var body := MeshInstance3D.new()
		body.mesh = Figure.still(root, look, "Sitting_Idle", dice.randf() * 3.0)
		stage.add_child(body)
		for view in VIEWS:
			var toward := Vector3(0, 0, -1).rotated(Vector3.UP, view * PI / (VIEWS - 1.0))  # vorn ist -z
			camera.look_at_from_position(Vector3(0, LOW + SPAN / 2.0, 0) + toward * 4.0, Vector3(0, LOW + SPAN / 2.0, 0))
			sun.look_at_from_position(toward.rotated(Vector3.UP, 0.5) * 2.0 + Vector3(0, 1.1, 0), Vector3.ZERO)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var image := stage.get_texture().get_image()
			image.convert(Image.FORMAT_RGBAF)
			image.resize(TILE, TILE, Image.INTERPOLATE_TRILINEAR)
			for y in TILE:
				for x in TILE:
					var c := image.get_pixel(x, y)
					sheet.set_pixel(view * TILE + x, row * TILE + y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), clampf(c.a, 0.0, 1.0)).linear_to_srgb())
		body.free()
	sheet.save_webp("res://assets/material/fahrgaeste.webp")  # verlustfrei, sonst bekommt der leere Rand helle Klötzchen
	print("fahrgaeste.webp ", sheet.get_size())
	quit()
