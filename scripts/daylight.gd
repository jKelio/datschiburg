class_name Daylight
extends RefCounted
## Sonne, Himmel und Luft an einem Sommernachmittag. Der Himmel ist ein Foto (werkzeuge/material.py), sein Licht rechnet Godot mit.

const SUN_IN_SKY := Vector2(214.26, 47.9)  # Sonne im Himmelsfoto: Grad ab dem linken Rand, Grad über dem Horizont
const HAZE := Color(0.46, 0.54, 0.67)  # Dunst in der Ferne, linear
const SUN_TURN := -62.0  # Drehung der Sonne um die Hochachse, von ihr hängen die Schatten auf dem Rathausplatz ab

static func setup(main: Node3D) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-SUN_IN_SKY.y, SUN_TURN, 0)
	var to_sun := sun.basis.z
	RenderingServer.global_shader_parameter_set("sonne", to_sun)
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.light_energy = 2.7
	sun.light_angular_distance = 0.0  # mit der echten Größe der Sonne zerfallen die weichen Kanten in Punkte
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.0
	sun.directional_shadow_max_distance = 260.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.45
	main.add_child(sun)

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_512
	env.sky.sky_material = ShaderMaterial.new()
	env.sky.sky_material.shader = load("res://shaders/himmel.gdshader")
	env.sky.sky_material.set_shader_parameter("panorama", load("res://assets/material/himmel.hdr"))
	env.sky.sky_material.set_shader_parameter("drehung", SUN_IN_SKY.x / 360.0 - atan2(to_sun.x, -to_sun.z) / TAU)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	env.tonemap_agx_contrast = 1.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.0
	env.ssao_light_affect = 0.1
	env.ssil_enabled = true
	env.ssr_enabled = true
	env.ssr_max_steps = 96
	# SDFGI ist ausprobiert und verworfen: In engen Gassen wird es viel zu dunkel, und es kostet am meisten.
	# Dunst: nah fast keiner, am Rand der Karte deckt er ganz und hat dort die Farbe des Himmels am Horizont
	env.sky.sky_material.set_shader_parameter("dunst", Vector3(HAZE.r, HAZE.g, HAZE.b))
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 1.0
	env.fog_depth_begin = 60.0
	env.fog_depth_end = 2400.0
	env.fog_depth_curve = 2.0
	env.fog_light_color = HAZE.linear_to_srgb()
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 4.0  # nur Glanzlichter, keine weißen Wände
	var world := WorldEnvironment.new()
	world.environment = env
	main.add_child(world)
