class_name FishingWorldSliceTreeFactory
extends RefCounted

const EnvironmentProfile = preload("res://scripts/world/fishing_environment_profile.gd")
const EnvironmentZone = preload("res://scripts/world/fishing_environment_zone_3d.gd")
const BlendController = preload("res://scripts/world/fishing_environment_blend_controller.gd")
const CanoeControllerScript = preload("res://scripts/world/canoe_controller.gd")
const SelectableRod = preload("res://scripts/world/selectable_fishing_rod_3d.gd")
const WorldContent = preload("res://scripts/world/fishing_world_demo_content.gd")
const WorldController = preload("res://scripts/world/fishing_world_controller.gd")
const CardRail = preload("res://scripts/presentation/rhythm_card_rail_3d.gd")
const CardView = preload("res://scripts/presentation/rhythm_card_view_3d.gd")
const TensionMeter = preload("res://scripts/presentation/fishing_tension_meter_3d.gd")
const FishingLine = preload("res://scripts/presentation/fishing_line_3d.gd")
const FirstPersonRig = preload("res://scripts/presentation/fishing_first_person_rig_3d.gd")
const AudioGuide = preload("res://scripts/presentation/fishing_audio_guide.gd")
const DemoPresenter = preload("res://scripts/presentation/fishing_demo_presenter.gd")


static func build() -> Dictionary:
	var root := Node3D.new()
	root.name = "FishingWorldSlice"
	var critical_nodes: Array[Node] = []

	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	_build_lighting(world)
	var water := _build_water()
	world.add_child(water)
	var float_node := _build_float()
	float_node.visible = false
	world.add_child(float_node)

	var lake_profile := _profile(&"lake_calm", 30, 4, Color("45a6a6"), 0)
	var river_profile := _profile(&"river_breeze", 50, 4, Color("315f74"), 1)
	var lake_zone = EnvironmentZone.new()
	lake_zone.name = "LakeZone"
	lake_zone.position.x = -14.0
	lake_zone.inner_radius = 8.0
	lake_zone.outer_radius = 34.0
	lake_zone.profile = lake_profile
	world.add_child(lake_zone)
	critical_nodes.append(lake_zone)
	var river_zone = EnvironmentZone.new()
	river_zone.name = "RiverZone"
	river_zone.position.x = 14.0
	river_zone.inner_radius = 8.0
	river_zone.outer_radius = 34.0
	river_zone.profile = river_profile
	world.add_child(river_zone)
	critical_nodes.append(river_zone)

	var canoe := _build_canoe()
	root.add_child(canoe)
	var canoe_controller = CanoeControllerScript.new()
	canoe_controller.name = "Controller"
	canoe_controller.body_path = ^".."
	canoe.add_child(canoe_controller)
	critical_nodes.append(canoe_controller)
	var camera_rig := canoe.get_node("CameraRig") as Node3D
	var remote := RemoteTransform3D.new()
	remote.name = "FishingViewFollower"
	remote.remote_path = ^"../../../Fishing"
	camera_rig.add_child(remote)

	var rods_root := Node3D.new()
	rods_root.name = "Rods"
	canoe.add_child(rods_root)
	var steady_rod = _build_selectable_rod(&"steady", "Steady", Vector3(-0.48, 0.48, -0.25),
		Color("dc8b46"))
	var responsive_rod = _build_selectable_rod(&"responsive", "Responsive",
		Vector3(0.48, 0.48, -0.25), Color("4b83a6"))
	rods_root.add_child(steady_rod)
	rods_root.add_child(responsive_rod)
	critical_nodes.append(steady_rod)
	critical_nodes.append(responsive_rod)

	var blend = BlendController.new()
	blend.name = "EnvironmentBlend"
	blend.sample_target_path = ^"../../Canoe"
	blend.zone_paths.assign([^"../LakeZone", ^"../RiverZone"])
	blend.water_mesh_paths.assign([^"../Water"])
	blend.world_environment_path = ^"../WorldEnvironment"
	blend.ambience_player_path = ^"../Ambience"
	world.add_child(blend)
	critical_nodes.append(blend)

	var fishing := Node3D.new()
	fishing.name = "Fishing"
	root.add_child(fishing)
	var card_scene_built := _build_card_scene()
	if not card_scene_built.get("ok", false):
		root.free()
		return card_scene_built
	var rail = CardRail.new()
	rail.name = "CardRail"
	rail.position = Vector3(0.0, -0.28, -2.15)
	rail.card_scene = card_scene_built.scene
	var cursor := _mesh_instance("Cursor", _sphere_mesh(0.075), Color("f9d65c"), false)
	cursor.position.y = -0.9
	rail.add_child(cursor)
	rail.cursor_path = ^"Cursor"
	fishing.add_child(rail)
	critical_nodes.append(rail)

	var tension = TensionMeter.new()
	tension.name = "TensionMeter"
	tension.position = Vector3(0.0, 0.72, -2.05)
	tension.travel_distance = 1.45
	var tension_track := _mesh_instance("Track", _box_mesh(Vector3(3.2, 0.08, 0.04)),
		Color(0.08, 0.10, 0.13, 0.65), true)
	tension.add_child(tension_track)
	var marker := _mesh_instance("Marker", _sphere_mesh(0.12), Color("f6b84a"), false)
	tension.add_child(marker)
	tension.marker_path = ^"Marker"
	fishing.add_child(tension)
	critical_nodes.append(tension)

	var hands := Node3D.new()
	hands.name = "Hands"
	hands.position = Vector3(0.0, -0.78, -1.15)
	hands.scale = Vector3.ONE * 0.65
	hands.add_child(_mitten("LeftHand", Vector3(-0.34, 0.0, 0.0)))
	hands.add_child(_mitten("RightHand", Vector3(0.34, 0.0, 0.0)))
	hands.visible = false
	fishing.add_child(hands)
	var rod_mount := Node3D.new()
	rod_mount.name = "RodMount"
	rod_mount.position = Vector3(0.22, -0.55, -1.0)
	var rod_tip := Node3D.new()
	rod_tip.name = "RodTip"
	rod_tip.position = Vector3(0.0, 0.1, -2.4)
	rod_mount.add_child(rod_tip)
	fishing.add_child(rod_mount)

	var caught := _result_marker("Caught", Color("62d6ad"))
	var recalled := _result_marker("Recalled", Color("77a9dd"))
	var escaped := _result_marker("Escaped", Color("df786f"))
	fishing.add_child(caught)
	fishing.add_child(recalled)
	fishing.add_child(escaped)
	var hooked := Label3D.new()
	hooked.name = "HookedLabel"
	hooked.text = "上钩啦！"
	hooked.font_size = 112
	hooked.outline_size = 22
	hooked.modulate = Color("ffd34d")
	hooked.position = Vector3(0.0, 0.18, -1.75)
	hooked.visible = false
	fishing.add_child(hooked)
	var outcome_label := Label3D.new()
	outcome_label.name = "OutcomeLabel"
	outcome_label.font_size = 64
	outcome_label.position = Vector3(0.0, 0.0, -1.8)
	outcome_label.visible = false
	fishing.add_child(outcome_label)

	var rig = FirstPersonRig.new()
	rig.name = "Rig"
	rig.camera_path = ^"../../Canoe/CameraRig/Camera3D"
	rig.hands_root_path = ^"../Hands"
	rig.rod_mount_path = ^"../RodMount"
	rig.card_rail_path = ^"../CardRail"
	rig.tension_meter_path = ^"../TensionMeter"
	rig.caught_root_path = ^"../Caught"
	rig.recalled_root_path = ^"../Recalled"
	rig.escaped_root_path = ^"../Escaped"
	fishing.add_child(rig)
	critical_nodes.append(rig)

	var line = FishingLine.new()
	line.name = "Line"
	line.visible = false
	line.rod_tip_path = ^"../RodMount/RodTip"
	line.float_path = ^"../../World/Float"
	fishing.add_child(line)
	critical_nodes.append(line)

	var audio = AudioGuide.new()
	audio.name = "AudioGuide"
	fishing.add_child(audio)
	critical_nodes.append(audio)
	var presenter = DemoPresenter.new()
	presenter.name = "Presenter"
	presenter.external_world_beat_audio = true
	presenter.card_rail_path = ^"../CardRail"
	presenter.audio_guide_path = ^"../AudioGuide"
	presenter.hooked_label_path = ^"../HookedLabel"
	presenter.tension_meter_path = ^"../TensionMeter"
	presenter.first_person_rig_path = ^"../Rig"
	presenter.float_path = ^"../../World/Float"
	presenter.caught_result_path = ^"../Caught"
	presenter.recalled_result_path = ^"../Recalled"
	presenter.escaped_result_path = ^"../Escaped"
	presenter.outcome_label_path = ^"../OutcomeLabel"
	fishing.add_child(presenter)
	critical_nodes.append(presenter)

	var runtime := Node.new()
	runtime.name = "Runtime"
	root.add_child(runtime)
	var content = WorldContent.new()
	content.name = "Content"
	runtime.add_child(content)
	critical_nodes.append(content)
	var controller = WorldController.new()
	controller.name = "WorldController"
	controller.canoe_path = ^"../../Canoe/Controller"
	controller.environment_blend_path = ^"../../World/EnvironmentBlend"
	controller.presenter_path = ^"../../Fishing/Presenter"
	controller.first_person_rig_path = ^"../../Fishing/Rig"
	controller.content_provider_path = ^"../Content"
	controller.rod_paths.assign([
		^"../../Canoe/Rods/Steady", ^"../../Canoe/Rods/Responsive",
	])
	runtime.add_child(controller)
	critical_nodes.append(controller)

	_set_owner_recursive(root, root)
	return {"ok": true, "root": root, "critical_nodes": critical_nodes}


static func _profile(id: StringName, bpm: int, beats: int, color: Color,
		priority: int) -> Resource:
	var profile = EnvironmentProfile.new()
	profile.id = id
	profile.priority = priority
	profile.bpm = bpm
	profile.beats_per_segment = beats
	profile.waiting_card = &"tap"
	profile.min_wait_us = 10_000_000
	profile.max_wait_us = 25_000_000
	profile.fish_weights = {
		&"catfish": 0.2,
		&"crucian_carp": 0.1 if id == &"river_breeze" else 0.5,
		&"snakehead": 0.4 if id == &"river_breeze" else 0.1,
		&"stream_trout": 0.3 if id == &"river_breeze" else 0.2,
	}
	profile.water_color = color
	var is_river := id == &"river_breeze"
	profile.wave_speed = Vector2(0.065, 0.028) if is_river else Vector2(0.035, 0.018)
	profile.wave_scale = 0.22 if is_river else 0.14
	profile.flow_direction = Vector2(0.25, 1.0) if is_river else Vector2(0.9, 0.15)
	profile.fog_density = 0.018 if is_river else 0.008
	profile.ambience_volume_db = -11.0 if is_river else -14.0
	profile.ambient_light_color = Color("b6d4de") if is_river else Color("d9eef3")
	profile.ambient_light_energy = 0.62 if is_river else 0.75
	return profile


static func _build_lighting(world: Node3D) -> void:
	var environment_node := WorldEnvironment.new()
	environment_node.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("91c5d8")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("d9eef3")
	environment.ambient_light_energy = 0.75
	environment_node.environment = environment
	world.add_child(environment_node)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	sun.light_color = Color("ffe0a6")
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	world.add_child(sun)
	var ambience := AudioStreamPlayer.new()
	ambience.name = "Ambience"
	ambience.stream = _build_ambience_stream()
	ambience.autoplay = true
	world.add_child(ambience)


static func _build_ambience_stream() -> AudioStreamWAV:
	const MIX_RATE := 8000
	var data := PackedByteArray()
	data.resize(MIX_RATE * 2)
	for sample_index in MIX_RATE:
		var t := float(sample_index) / float(MIX_RATE)
		var swell := sin(TAU * t) * 0.018
		var ripple := sin(TAU * 7.0 * t) * 0.008
		data.encode_s16(sample_index * 2, int(clampf(swell + ripple, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = MIX_RATE
	stream.data = data
	return stream


static func _build_water() -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(90.0, 90.0)
	plane.subdivide_width = 48
	plane.subdivide_depth = 48
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/stylized_water.gdshader")
	water.material_override = material
	return water


static func _build_canoe() -> CharacterBody3D:
	var canoe := CharacterBody3D.new()
	canoe.name = "Canoe"
	canoe.position.y = 0.35
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 0.45, 3.3)
	collision.shape = shape
	canoe.add_child(collision)
	var bow := _mesh_instance("Bow", _box_mesh(Vector3(1.35, 0.32, 3.2)),
		Color("b86d37"), false)
	canoe.add_child(bow)
	var inner := _mesh_instance("Inner", _box_mesh(Vector3(0.9, 0.16, 2.25)),
		Color("5d3926"), false)
	inner.position.y = 0.2
	canoe.add_child(inner)
	var camera_rig := Node3D.new()
	camera_rig.name = "CameraRig"
	camera_rig.position = Vector3(0.0, 1.25, 0.65)
	canoe.add_child(camera_rig)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	camera.fov = 68.0
	camera_rig.add_child(camera)
	return canoe


static func _build_selectable_rod(id: StringName, node_name: String,
		position: Vector3, color: Color) -> Area3D:
	var rod = SelectableRod.new()
	rod.name = node_name
	rod.rod_id = id
	rod.position = position
	var visual := Node3D.new()
	visual.name = "Visual"
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 0.025
	shaft_mesh.bottom_radius = 0.045
	shaft_mesh.height = 1.5
	var shaft := _mesh_instance("Shaft", shaft_mesh, color, false)
	shaft.rotation_degrees.x = 72.0
	shaft.position.z = -0.62
	visual.add_child(shaft)
	var grip_mesh := CylinderMesh.new()
	grip_mesh.top_radius = 0.065
	grip_mesh.bottom_radius = 0.065
	grip_mesh.height = 0.34
	var grip := _mesh_instance("Grip", grip_mesh, Color("3d2a24"), false)
	grip.rotation_degrees.x = 72.0
	visual.add_child(grip)
	rod.add_child(visual)
	rod.visual_root_path = ^"Visual"
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.3, 0.3, 1.8)
	collision.shape = shape
	collision.position.z = -0.6
	rod.add_child(collision)
	return rod


static func _build_float() -> Node3D:
	var float_node := Node3D.new()
	float_node.name = "Float"
	float_node.position = Vector3(0.0, 0.16, -7.5)
	var top := _mesh_instance("Top", _sphere_mesh(0.16), Color("f26957"), false)
	top.position.y = 0.08
	float_node.add_child(top)
	var bottom := _mesh_instance("Bottom", _sphere_mesh(0.16), Color("f4efe2"), false)
	bottom.position.y = -0.08
	float_node.add_child(bottom)
	return float_node


static func _mitten(node_name: String, position: Vector3) -> Node3D:
	var hand := Node3D.new()
	hand.name = node_name
	hand.position = position
	var palm := _mesh_instance("Palm", _sphere_mesh(0.22), Color("f0a987"), false)
	palm.scale = Vector3(1.25, 0.8, 0.72)
	hand.add_child(palm)
	return hand


static func _result_marker(node_name: String, color: Color) -> Node3D:
	var marker := Node3D.new()
	marker.name = node_name
	marker.position = Vector3(0.0, 0.0, -1.85)
	marker.add_child(_mesh_instance("Burst", _sphere_mesh(0.34), color, false))
	marker.visible = false
	return marker


static func _build_card_scene() -> Dictionary:
	var card = CardView.new()
	card.name = "RhythmCard"
	var animated := Node3D.new()
	animated.name = "Animated"
	card.add_child(animated)
	card.animated_root_path = ^"Animated"
	var panel_material := _material(Color(0.035, 0.045, 0.065, 0.42), true)
	panel_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	var panel := MeshInstance3D.new()
	panel.name = "Panel"
	panel.mesh = _box_mesh(Vector3(1.0, 1.25, 0.045))
	panel.material_override = panel_material
	animated.add_child(panel)
	card.color_target_paths.assign([^"Animated/Panel"])
	var symbols := {
		"Rest": "○", "Tap": "X", "Double": "XX", "Triple": "XXX", "Hold": "▬",
	}
	for symbol_name in symbols:
		var visual := Node3D.new()
		visual.name = symbol_name
		var label := Label3D.new()
		label.name = "Symbol"
		label.text = symbols[symbol_name]
		label.font_size = 96
		label.outline_size = 14
		label.modulate = Color("f8f3df")
		label.outline_modulate = Color("121620")
		label.position.z = 0.055
		label.double_sided = true
		visual.add_child(label)
		animated.add_child(visual)
	card.rest_visual_path = ^"Animated/Rest"
	card.tap_visual_path = ^"Animated/Tap"
	card.double_visual_path = ^"Animated/Double"
	card.triple_visual_path = ^"Animated/Triple"
	card.hold_visual_path = ^"Animated/Hold"
	var hold_fill := Node3D.new()
	hold_fill.name = "HoldFill"
	hold_fill.position = Vector3(0.0, -0.44, 0.06)
	var fill_mesh := _mesh_instance("Fill", _box_mesh(Vector3(0.72, 0.08, 0.035)),
		Color("f6b84a"), false)
	hold_fill.add_child(fill_mesh)
	animated.add_child(hold_fill)
	card.hold_fill_path = ^"Animated/HoldFill"
	_set_owner_recursive(card, card)
	var packed := PackedScene.new()
	var packed_error := packed.pack(card)
	card.free()
	if packed_error != OK:
		return {"ok": false, "error": &"card_scene_pack_failed", "code": packed_error}
	return {"ok": true, "scene": packed}


static func _mesh_instance(node_name: String, mesh: Mesh, color: Color,
		transparent: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = _material(color, transparent)
	return node


static func _material(color: Color, transparent: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.7
	if transparent:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


static func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _sphere_mesh(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return mesh


static func _set_owner_recursive(node: Node, owner_root: Node) -> void:
	for child in node.get_children():
		child.owner = owner_root
		_set_owner_recursive(child, owner_root)
