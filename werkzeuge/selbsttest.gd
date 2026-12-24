extends Node
## Spielt sich selbst durch und meldet das Ergebnis: godot --path . -- --test
## Vergleichsbilder von festen Standpunkten: godot --path . -- --fotos
## Bilder landen in user://test (oder im Ordner hinter --bilder=).

const VIEWS := {  # Kamera (Ost, Hoehe, Nord), Blickziel (Ost, Hoehe, Nord)
	rathausplatz = [Vector3(-46, 2.4, -20), Vector3(40, 17.5, -4)],
	perlachturm = [Vector3(-24, 2.0, -22), Vector3(26, 30, 22)],
	brunnen = [Vector3(-17, 1.9, 3), Vector3(12, 9.5, 16)],
	platz_west = [Vector3(12, 3.0, -8), Vector3(-60, 8, -12)],
	maximilianstrasse = [Vector3(28, 2.6, -168), Vector3(62, 9, -260)],
	herkules = [Vector3(103, 2.4, -415), Vector3(128, 12, -520)],
	ulrich = [Vector3(155, 2.6, -690), Vector3(166, 24, -800)],
	dom = [Vector3(-66, 2.5, 352), Vector3(-106, 22, 420)],
	luftbild = [Vector3(-130, 105, -120), Vector3(40, 5, 10)],
}

var main: Node
var folder := "user://test"
var failed := 0

func _ready() -> void:
	main = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bilder="):
			folder = a.trim_prefix("--bilder=")
	DirAccess.make_dir_recursive_absolute(folder)
	if "--fotos" in OS.get_cmdline_user_args():
		_photos.call_deferred()
	else:
		_run.call_deferred()

func _photos() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nur="):
			only = a.trim_prefix("--nur=")
	await ticks(10)
	main.hud.visible = false
	var rig: CameraRig = main.camera_rig
	rig.set_physics_process(false)
	rig.camera.reparent(main)
	for id: String in VIEWS:
		if only != "" and id not in only.split(","):
			continue
		var v: Array = VIEWS[id]
		rig.camera.global_transform = Transform3D(Basis(), Vector3(v[0].x, v[0].y, -v[0].z)).looking_at(Vector3(v[1].x, v[1].y, -v[1].z))
		await shot(id)
		print("Bild ", id)
	await ticks(3)
	get_tree().quit()

func check(label: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["OK    " if ok else "FEHLER", label, info])
	if not ok:
		failed += 1

func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func shot(id: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, id])

func _run() -> void:
	var player: Player = main.player
	await ticks(20)
	check("Figur steht auf dem Boden", player.is_on_floor() and absf(player.position.y) < 0.1, "y=%.2f" % player.position.y)
	await shot("1_start")
	var from := player.position
	Input.action_press("vor")
	await ticks(60)
	var walked := from.distance_to(player.position)
	Input.action_press("rennen")
	await ticks(60)
	await shot("2_rennen")
	check("Laufen und Rennen", walked > 2.5 and from.distance_to(player.position) > walked + 4.0, "%.1f m, dann %.1f m" % [walked, from.distance_to(player.position)])
	Input.action_release("vor")
	Input.action_release("rennen")
	Input.action_press("springen")
	await ticks(4)
	Input.action_release("springen")
	await ticks(10)
	check("Springen", player.position.y > 0.5, "y=%.2f" % player.position.y)
	await ticks(60)
	var car: Car = main.cars[0]
	player.position = car.to_global(Vector3(-1.9, 0, 0))
	player.position.y = 0.05
	await ticks(10)
	main.toggle_car()
	check("Einsteigen", main.car == car and not player.visible)
	Input.action_press("vor")
	await ticks(150)
	var v := car.forward_speed()
	check("Auto faehrt vorwaerts", v > 6.0, "%.0f km/h" % (v * 3.6))
	await shot("3_auto")
	Input.action_release("vor")
	Input.action_press("zurueck")
	await ticks(150)
	Input.action_release("zurueck")
	await ticks(100)
	check("Auto bremst", absf(car.forward_speed()) < 4.0, "%.0f km/h" % (car.forward_speed() * 3.6))
	check("Auto steht auf den Raedern", car.global_basis.y.y > 0.9)
	car.linear_velocity = Vector3.ZERO
	main.toggle_car()
	await ticks(20)
	check("Aussteigen", main.car == null and player.visible and player.is_on_floor(), "Abstand %.1f m" % player.global_position.distance_to(car.global_position))
	check("Haus haelt auf", await _blocked(Vector3(20, 0.1, 25), Vector3(1, 0, 0)))
	print("ERGEBNIS: %s" % ("alles in Ordnung" if failed == 0 else "%d Fehler" % failed))
	get_tree().quit(failed)

## Laeuft die Figur in Richtung Rathaus wirklich gegen die Wand?
func _blocked(at: Vector3, dir: Vector3) -> bool:
	var player: Player = main.player
	player.position = at
	main.camera_rig.yaw = atan2(-dir.x, -dir.z)
	Input.action_press("vor")
	Input.action_press("rennen")
	await ticks(240)
	Input.action_release("vor")
	Input.action_release("rennen")
	return player.position.distance_to(at) < 14.0
