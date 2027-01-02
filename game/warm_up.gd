class_name WarmUp
extends Node3D
## Draws one of everything that only turns up later, while the screen is still covered.
## See Game._prepare().
##
## The graphics driver gets a shader ready when something is drawn with it for the first
## time, and the game has to wait for that. Without this it would hang for a moment in the
## middle of a fight, when the first shield is hit or the first ship explodes.
##
## The first time on a computer this takes a few seconds in all. Then the driver keeps what
## it has made on the disk, so later on it is quick. A shader that is ready also takes a lot
## of memory, about as much as all the sounds together, so only those that the player needs
## are kept.

## Shaders of things in space, for the two stations that can see them. If you make
## something new with a shader of its own, add that here.
const SHADERS := {
	Roles.PILOT: [
		"asteroid", "barrier", "buoys", "exhaust", "fireball", "gate_vortex", "hull_damage", "jump_tunnel", "kraken_eye", "kraken_maw", "kraken_skin",
		"nest_core", "paint", "paint_with_lamps", "shield_bubble", "storm_arcs", "storm_motes", "titan_hull",
	],
	Roles.GUNNER: [
		"asteroid", "drawn_explosion", "kraken_eye", "kraken_fill", "kraken_maw", "kraken_skin", "nest_core", "paint", "paint_with_lamps", "scanned_fill",
		"storm_arcs", "titan_hull",
	],
}
## The same for what is only on maps. See SpaceMap.
const MAP_SHADERS := {
	Roles.PILOT: ["map_ball", "map_echo", "map_line", "map_model"],
	Roles.COMMS: ["map_ball", "map_echo", "map_haze", "map_ions", "map_line", "map_model", "map_storm"],
}
## And for the space bar. Those are only drawn once on every computer, so that the driver has them on the
## disk when somebody goes there.
const BAR_SHADERS: Array[String] = ["bar_beam", "bar_board", "bar_folk", "bar_room", "bar_tank", "bar_window"]
## What is in the docking bay behind its window, apart from the ship.
const BAY_SHADERS: Array[String] = ["paint", "paint_with_lamps"]
## The ones among them that are also used for things that are drawn many at a time.
const FOR_MANY: Array[String] = ["asteroid", "storm_arcs", "storm_motes", "titan_hull"]
const FOLDER := "res://assets/shaders/%s.gdshader"
## Where the samples are, seen from the ship: in front of everybody who looks ahead.
const AHEAD := Vector3(0, 0, -60)
## Remembers what the driver has already made everything for.
const DONE_PATH := "user://shaders_ready.txt"


## Whether every station has already been drawn once on this computer, the way that things
## are set up now.
static func is_done() -> bool:
	return FileAccess.file_exists(DONE_PATH) and FileAccess.get_file_as_string(DONE_PATH) == _set_up()


static func remember() -> void:
	var file := FileAccess.open(DONE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(_set_up())


## If any of this changes, the driver has to start over.
static func _set_up() -> String:
	var all := [
		Engine.get_version_info().string, ProjectSettings.get_setting("application/config/version"),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(),
		RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(),
	]
	for setting: StringName in Settings.QUALITIES[Settings.HIGH]:
		all.append(Settings.get(setting))
	return "\n".join(all)


func _ready() -> void:
	position = AHEAD


## Draws the station that is open, with samples in front of it if it can see them.
func draw_for(role: int) -> void:
	var tree := get_tree()
	for sample in get_children():
		sample.queue_free()
	if SHADERS.has(role):
		for shader: String in SHADERS[role]:
			var material := ShaderMaterial.new()
			material.shader = load(FOLDER % shader)
			_add(QuadMesh.new(), material)
			if shader in FOR_MANY:
				var one := QuadMesh.new()
				one.material = material
				_add_many(one)
		_add(Game.current.ship.visuals.muzzle_flash.mesh)
		_add_many(Game.current.bolts.multimesh.mesh)
		var spark: CPUParticles3D = Effects.SPARK.instantiate()
		_add_many(spark.mesh)
		spark.free()
		var rubble := QuadMesh.new()
		rubble.material = Rubble.PAINT
		_add_many(rubble)
		# Every shader comes in two versions, with and without a lamp or an explosion nearby.
		var lamp := OmniLight3D.new()
		lamp.omni_range = AHEAD.length() * 2.0
		add_child(lamp)
		await tree.process_frame
		lamp.hide()
	if MAP_SHADERS.has(role):
		_add_small_view(MAP_SHADERS[role])
	await tree.process_frame


## The same for the space bar. The docking bay behind its window has lamps but no sun, which takes yet
## another version of the shaders.
func draw_bar() -> void:
	var map := _add_small_view(BAR_SHADERS + BAY_SHADERS)
	var air: Environment = preload("res://bar/bar_environment.tres").duplicate()
	air.glow_enabled = false  # there is no room for that in such a small picture
	map.camera.environment = air
	var ship := Game.current.ship.visuals.copy()
	ship.scale = Vector3.ONE / SpaceMap.SHIP_LENGTH
	map.stage.add_child(ship)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 10.0
	map.stage.add_child(lamp)
	await get_tree().process_frame


## Not everything is in the same space as the ship.
func _add_small_view(shaders: Array) -> SpaceMap:
	var map := SpaceMap.new()
	map.size = Vector2(16, 16)
	add_child(map)
	for shader: String in shaders:
		var material := ShaderMaterial.new()
		material.shader = load(FOLDER % shader)
		map.stage.add_child(SpaceMap.new_shape(QuadMesh.new(), material))
	return map


func _add(mesh: Mesh, material: Material = null) -> void:
	var sample := MeshInstance3D.new()
	sample.mesh = mesh
	sample.material_override = material
	add_child(sample)


## For things that are drawn many at a time, which takes another version of the shader.
func _add_many(mesh: Mesh) -> void:
	var sample := MultiMeshInstance3D.new()
	sample.multimesh = MultiMesh.new()
	sample.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	sample.multimesh.use_colors = true
	sample.multimesh.mesh = mesh
	sample.multimesh.instance_count = 1
	sample.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	add_child(sample)
