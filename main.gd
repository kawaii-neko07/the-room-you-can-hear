extends Node3D

# THE ROOM YOU CAN HEAR BEFORE YOU SEE
# Stage 01 — Spatial Blockout

signal trial_completed(mode: String, time: float, distance: float)

const WALK_SPEED = 2.5
const MOUSE_SENSITIVITY = 0.002

var player: CharacterBody3D
var camera: Camera3D
var room_light: OmniLight3D
var gallery_lighting: Node3D
var environment: Environment
var hud_mode: Label
var hud_time: Label
var hud_distance: Label
var hud_acoustics: Label
var hud_progress: Label
var hud_notice: Label

var hud_source_labels: Dictionary = {}
var hud_source_panels: Dictionary = {}

const HUD_TEXT = Color("#edf2f7")
const HUD_MUTED = Color("#9baab9")
const HUD_AUDIO = Color("#91e6df")
const HUD_VISUAL = Color("#e8bd6c")

const HUD_SOURCE_COLORS = {
	"Resonance": Color("#efc36a"),
	"Pulse": Color("#ff626c"),
	"Breath": Color("#91f5ed")
}

var summary_overlay: Control
var summary_mode: Label
var summary_time: Label
var summary_distance: Label
var summary_audio_result: Label
var summary_visual_result: Label
var summary_comparison: Label
var summary_notice: Label

var source_registry: Dictionary = {}

var pulse_last_state = ""

var gravity = 9.8
var lights_enabled = false

var sources: Array[Node3D] = []

const CLEAR_CUTOFF = 20000.0
const OCCLUDED_CUTOFF = 900.0

const CLEAR_VOLUME = -6.0
const OCCLUDED_VOLUME = -14.0

const OCCLUSION_SPEED = 6.0

var acoustic_filters: Dictionary = {}


# ACOUSTIC ZONES

var room_reverb: AudioEffectReverb

var current_zone = "REVERB ZONE"

const REVERB_TRANSITION_SPEED = 2.0

const DRY_WET = 0.12
const DRY_SIZE = 0.2
const DRY_DAMPING = 0.8

const WET_WET = 0.45
const WET_SIZE = 0.85
const WET_DAMPING = 0.25

var discovered: Dictionary = {}
var elapsed: float = 0.0
var travelled: float = 0.0
var trial_mode: String = "audio"
var results: Dictionary = {}
var trial_valid: bool = true
var finished: bool = false

func _ready():
	create_environment()
	create_room()
	create_gallery_architecture()
	create_player()
	create_reverb_bus()
	create_sources()
	create_chamber_bus()
	create_chamber_zone()
	create_pulse_blocked_bus()
	create_absorbed_corridor_bus()
	create_absorbed_corridor_zone()
	create_lighting()
	create_interface()
	trial_completed.connect(_on_trial_completed)

	reset_trial(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ==========================================
# ENVIRONMENT
# ==========================================

func create_environment():
	var world = WorldEnvironment.new()

	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#080b10")

	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#8295ad")
	environment.ambient_light_energy = 0.08
	
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.glow_intensity = 0.35
	environment.glow_strength = 0.8
	environment.glow_bloom = 0.03
	
	world.environment = environment
	add_child(world)


# ==========================================
# MATERIALS
# ==========================================

func make_material(color: Color) -> StandardMaterial3D:
	var material = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	return material


# ==========================================
# GEOMETRY
# ==========================================

func create_box(
	object_name: String,
	box_size: Vector3,
	box_position: Vector3,
	material: StandardMaterial3D
):
	var body = StaticBody3D.new()
	body.name = object_name
	body.position = box_position

	var mesh_instance = MeshInstance3D.new()
	var mesh = BoxMesh.new()

	mesh.size = box_size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material

	body.add_child(mesh_instance)

	var collision = CollisionShape3D.new()
	var shape = BoxShape3D.new()

	shape.size = box_size
	collision.shape = shape

	body.add_child(collision)
	add_child(body)

	return body


# ==========================================
# ROOM
# ==========================================

func create_room():
		var floor_material = make_material(Color("#34383d"))
		floor_material.roughness = 0.42
		floor_material.metallic = 0.12

		var wall_material = make_material(Color("#62666b"))
		wall_material.roughness = 0.82

		var obstacle_material = make_material(Color("#45494f"))
		obstacle_material.roughness = 0.65
		obstacle_material.metallic = 0.15

		apply_surface_texture(floor_material, 0.8, 0.18, 101)
		apply_surface_texture(wall_material, 0.65, 0.35, 202)
		apply_surface_texture(obstacle_material, 1.2, 0.25, 303)

	# Floor
		create_box(
			"Floor",
			Vector3(16, 0.3, 20),
			Vector3(0, -0.15, 0),
			floor_material
	)

	# Ceiling
		create_box(
			"Ceiling",
			Vector3(16, 0.3, 20),
			Vector3(0, 4.15, 0),
			wall_material
	)

	# North wall
		create_box(
			"NorthWall",
			Vector3(16, 4, 0.3),
			Vector3(0, 2, -10),
			wall_material
	)

	# South wall
		create_box(
			"SouthWall",
			Vector3(16, 4, 0.3),
			Vector3(0, 2, 10),
			wall_material
	)

	# West wall
		create_box(
			"WestWall",
			Vector3(0.3, 4, 20),
			Vector3(-8, 2, 0),
			wall_material
	)

	# East wall
		create_box(
			"EastWall",
			Vector3(0.3, 4, 20),
			Vector3(8, 2, 0),
			wall_material
	)

	# Central acoustic obstacle
		create_box(
			"AcousticObstacle",
			Vector3(0.6, 4, 10),
			Vector3(0, 2, 0),
			obstacle_material
	)


# ==========================================
# PLAYER
# ==========================================

func create_player():
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(-5, 0.05, 7)

	var collision = CollisionShape3D.new()
	var capsule = CapsuleShape3D.new()

	capsule.radius = 0.35
	capsule.height = 1.8

	collision.shape = capsule
	collision.position.y = 0.9

	player.add_child(collision)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.position.y = 1.65
	camera.current = true
	camera.fov = 75

	player.add_child(camera)

	var listener = AudioListener3D.new()
	listener.name = "AudioListener"
	camera.add_child(listener)

	add_child(player)
	listener.make_current()


# ==========================================
# SOUND SOURCE OBJECTS
# ==========================================

func create_sources():
	# Resonance — metallic object
	var resonance_mesh = CylinderMesh.new()
	resonance_mesh.top_radius = 0.2
	resonance_mesh.bottom_radius = 0.45
	resonance_mesh.height = 0.9

	create_source(
		"Resonance",
		Vector3(-5, 1.4, -6),
		resonance_mesh,
		Color("#e9b949")
	)

	# Pulse — mechanical cube
	var pulse_mesh = BoxMesh.new()
	pulse_mesh.size = Vector3(0.8, 0.8, 0.8)

	create_source(
		"Pulse",
		Vector3(5, 1.4, -3),
		pulse_mesh,
		Color("#f07845")
	)

	# Breath — organic sphere
	var breath_mesh = SphereMesh.new()
	breath_mesh.radius = 0.5
	breath_mesh.height = 1.0

	create_source(
		"Breath",
		Vector3(5, 1.4, 7),
		breath_mesh,
		Color("#55d9e8")
	)



func create_source(
	source_name: String,
	source_position: Vector3,
	source_mesh: Mesh,
	source_color: Color
):
	var source = Node3D.new()
	source.name = source_name
	source.position = source_position

	# VISUAL OBJECT
	var visual = MeshInstance3D.new()
	visual.name = "Visual"
	visual.mesh = source_mesh
	visual.mesh = null

	var material = make_material(source_color)
	material.emission_enabled = true
	material.emission = source_color
	material.emission_energy_multiplier = 0.7

	visual.material_override = material
	visual.visible = false

	source.add_child(visual)
	build_sound_sculpture(visual, source_name, source_color)

	# SPATIAL AUDIO
	var audio = AudioStreamPlayer3D.new()
	audio.name = "Audio"

	audio.unit_size = 3.0
	audio.max_distance = 25.0
	audio.volume_db = -6.0
	audio.max_db = 0.0
	audio.panning_strength = 1.5
	audio.bus = create_acoustic_bus(source_name)
	
	
	audio.attenuation_model = (
		AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	)

	# LOAD AUDIO FILE
	var sound_path = (
		"res://audio/" + source_name.to_lower() + ".wav"
	)

	var stream = load(sound_path) as AudioStreamWAV

	if stream != null:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(
			stream.get_length() * stream.mix_rate
		)

		audio.stream = stream
		audio.autoplay = true

		print("Audio loaded: ", source_name)
	else:
		push_warning("Missing audio: " + sound_path)

	source.add_child(audio)
	add_child(source)
	sources.append(source)
	if source_name in ["Resonance", "Pulse", "Breath"]:
		create_discovery_area(source, visual)


# ==========================================
# LIGHTING
# ==========================================

func create_lighting():
	room_light = OmniLight3D.new()
	room_light.name = "RoomLight"
	room_light.position = Vector3(0, 3.5, 0)
	room_light.light_color = Color("#dce5ef")
	room_light.light_energy = 1.15
	room_light.omni_range = 30.0
	room_light.shadow_enabled = true
	room_light.visible = false
	add_child(room_light)

	gallery_lighting = Node3D.new()
	gallery_lighting.name = "GalleryLighting"
	add_child(gallery_lighting)

	for x in [-4.0, 4.0]:
		for z in [-7.0, 0.0, 7.0]:
			create_gallery_fixture(Vector3(x, 3.91, z))

	gallery_lighting.visible = false


func toggle_lights():

	lights_enabled = not lights_enabled
	if not finished:
		trial_valid = false

	gallery_lighting.visible = lights_enabled

	if lights_enabled:
		environment.ambient_light_energy = 0.55
	else:
		environment.ambient_light_energy = 0.08

	# Temporary visual inspection mode.
	# Later, discovered objects will remain visible.
	for source in sources:
		source.get_node("Visual").visible = lights_enabled or discovered.has(str(source.name))

	update_interface()


# ==========================================
# INTERFACE
# ==========================================

func create_interface():

	var canvas = CanvasLayer.new()
	canvas.name = "AcousticGalleryHUD"
	add_child(canvas)

	var root = Control.new()
	root.name = "HUDRoot"
	canvas.add_child(root)

	root.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# ======================================
	# TOP LEFT — IDENTITY
	# ======================================

	var identity = hud_panel(root)

	identity.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_LEFT
	)

	identity.offset_left = 24
	identity.offset_top = 24
	identity.offset_right = 374

	var identity_content = VBoxContainer.new()
	identity_content.add_theme_constant_override(
		"separation", 3
	)

	identity.add_child(identity_content)

	hud_label(
		identity_content,
		"THE ROOM YOU CAN HEAR",
		22,
		HUD_TEXT
	)

	hud_label(
		identity_content,
		"B E F O R E   Y O U   S E E",
		13,
		HUD_MUTED
	)

	var identity_separator = HSeparator.new()
	identity_content.add_child(identity_separator)

	hud_mode = hud_label(
		identity_content,
		"AUDIO TRIAL",
		15,
		HUD_AUDIO
	)

	# ======================================
	# TOP RIGHT — METRICS
	# ======================================

	var metrics = hud_panel(root)

	metrics.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT
	)

	metrics.offset_left = -304
	metrics.offset_right = -24
	metrics.offset_top = 24

	var metrics_content = VBoxContainer.new()
	metrics_content.add_theme_constant_override(
		"separation", 8
	)

	metrics.add_child(metrics_content)

	var metrics_row = HBoxContainer.new()
	metrics_row.add_theme_constant_override(
		"separation", 22
	)

	metrics_content.add_child(metrics_row)

	var time_column = VBoxContainer.new()
	time_column.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)
	metrics_row.add_child(time_column)

	hud_label(
		time_column,
		"ELAPSED TIME",
		11,
		HUD_MUTED
	)

	hud_time = hud_label(
		time_column,
		"0.0 s",
		26,
		HUD_TEXT
	)

	var distance_column = VBoxContainer.new()
	distance_column.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)
	metrics_row.add_child(distance_column)

	hud_label(
		distance_column,
		"DISTANCE",
		11,
		HUD_MUTED
	)

	hud_distance = hud_label(
		distance_column,
		"0.0 m",
		26,
		HUD_TEXT
	)

	metrics_content.add_child(HSeparator.new())

	hud_acoustics = hud_label(
		metrics_content,
		"",
		12,
		HUD_MUTED
	)

	# ======================================
	# BOTTOM LEFT — DISCOVERIES
	# ======================================

	var discovery_panel = hud_panel(root)

	discovery_panel.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_LEFT
	)

	discovery_panel.offset_left = 24
	discovery_panel.offset_right = 404
	discovery_panel.offset_top = -166
	discovery_panel.offset_bottom = -70

	var discovery_content = VBoxContainer.new()
	discovery_content.add_theme_constant_override(
		"separation", 10
	)

	discovery_panel.add_child(discovery_content)

	var discovery_header = HBoxContainer.new()
	discovery_content.add_child(discovery_header)

	var discovery_title = hud_label(
		discovery_header,
		"DISCOVERED SOURCES",
		12,
		HUD_MUTED
	)

	discovery_title.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	hud_progress = hud_label(
		discovery_header,
		"0 / 3",
		17,
		HUD_TEXT
	)

	var source_row = HBoxContainer.new()
	source_row.add_theme_constant_override(
		"separation", 8
	)

	discovery_content.add_child(source_row)

	for source_name in [
		"Resonance", "Pulse", "Breath"
	]:

		var source_panel = PanelContainer.new()

		source_panel.size_flags_horizontal = (
			Control.SIZE_EXPAND_FILL
		)

		source_panel.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE
		)

		source_row.add_child(source_panel)

		source_panel.add_theme_stylebox_override(
			"panel",
			hud_style(
				Color("#18212b"),
				Color("#34404c"),
				5
			)
		)

		var source_column = VBoxContainer.new()
		source_column.add_theme_constant_override(
			"separation", 2
		)

		source_panel.add_child(source_column)

		var source_label = hud_label(
			source_column,
			source_name,
			13,
			HUD_MUTED
		)

		source_label.horizontal_alignment = (
			HORIZONTAL_ALIGNMENT_CENTER
		)

		var source_state = hud_label(
			source_column,
			"UNDISCOVERED",
			10,
			HUD_MUTED
		)

		source_state.horizontal_alignment = (
			HORIZONTAL_ALIGNMENT_CENTER
		)

		hud_source_labels[source_name] = source_state
		hud_source_panels[source_name] = source_panel

	# ======================================
	# BOTTOM — CONTROLS
	# ======================================

	var controls = hud_panel(root)

	controls.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_WIDE
	)

	controls.offset_left = 24
	controls.offset_right = -24
	controls.offset_top = -56
	controls.offset_bottom = -18

	var controls_label = hud_label(
		controls,
		"WASD Move  |  Mouse Look  |  R Audio  |  V Visual  |  L Inspect  |  ESC Cursor  |  Q Quit",
		13,
		HUD_MUTED
	)

	controls_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	controls_label.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	# ======================================
	# TOP CENTER — NOTICES
	# ======================================

	hud_notice = hud_label(
		root,
		"",
		15,
		HUD_VISUAL
	)

	hud_notice.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_TOP
	)

	hud_notice.offset_left = -220
	hud_notice.offset_right = 220
	hud_notice.offset_top = 164
	hud_notice.offset_bottom = 194

	hud_notice.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	# ======================================
	# CROSSHAIR
	# ======================================

	var crosshair = ColorRect.new()
	crosshair.color = Color(1, 1, 1, 0.7)

	root.add_child(crosshair)

	crosshair.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER
	)

	crosshair.offset_left = -2
	crosshair.offset_right = 2
	crosshair.offset_top = -2
	crosshair.offset_bottom = 2

	crosshair.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	# Prevent HUD containers from intercepting input.
	hud_ignore_mouse(root)
	create_completion_screen(root)

	update_interface()


func update_interface():

	if not is_instance_valid(hud_mode):
		return

	# CURRENT MODE

	if not trial_valid:
		hud_mode.text = "INSPECTION MODE"
		hud_mode.add_theme_color_override("font_color", HUD_VISUAL)

	elif trial_mode == "visual":
		hud_mode.text = "VISUAL TRIAL"
		hud_mode.add_theme_color_override("font_color", HUD_VISUAL)

	else:
		hud_mode.text = "AUDIO TRIAL"
		hud_mode.add_theme_color_override("font_color", HUD_AUDIO)

	# METRICS

	hud_time.text = "%.1f s" % elapsed
	hud_distance.text = "%.1f m" % travelled

	hud_acoustics.visible = lights_enabled

	if lights_enabled:
		hud_acoustics.text = current_zone

	# DISCOVERY PROGRESS

	hud_progress.text = "%d / 3" % discovered.size()

	for source_name in hud_source_labels:

		var state_label = (
			hud_source_labels[source_name] as Label
		)

		var panel = (
			hud_source_panels[source_name]
			as PanelContainer
		)

		var style = (
			panel.get_theme_stylebox("panel")
			as StyleBoxFlat
		)

		var is_found = discovered.has(source_name)

		if is_found:

			var accent: Color = (
				HUD_SOURCE_COLORS[source_name]
			)

			state_label.text = "DISCOVERED"

			state_label.add_theme_color_override(
				"font_color", accent
			)

			style.border_color = accent

			style.bg_color = Color(
				accent.r * 0.10,
				accent.g * 0.10,
				accent.b * 0.10,
				0.96
			)

		else:

			state_label.text = "UNDISCOVERED"

			state_label.add_theme_color_override(
				"font_color", HUD_MUTED
			)

			style.border_color = Color("#34404c")
			style.bg_color = Color("#18212b")

	# NOTICES

	hud_notice.text = ""

	if finished:

		hud_notice.text = (
			"ALL THREE SOURCES DISCOVERED"
		)

		if not trial_valid:
			hud_notice.text += "\nTrial not scored"
# ==========================================
# MOUSE AND KEYBOARD
# ==========================================

func _unhandled_input(event):
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			player.rotate_y(
				-event.relative.x * MOUSE_SENSITIVITY
			)

			camera.rotate_x(
				-event.relative.y * MOUSE_SENSITIVITY
			)

			camera.rotation.x = clamp(
				camera.rotation.x,
				deg_to_rad(-85),
				deg_to_rad(85)
			)

	if event is InputEventKey:
		if event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

			if event.keycode == KEY_L:
				toggle_lights()
			if event.keycode == KEY_R:
				reset_trial(false)
			if event.keycode == KEY_V:
				reset_trial(true)
			if event.keycode == KEY_Q:
				get_tree().quit()

	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ==========================================
# MOVEMENT
# ==========================================

func _physics_process(delta):
	if not is_instance_valid(player):
		return

	var direction = Vector3.ZERO

	if Input.is_physical_key_pressed(KEY_W):
		direction.z -= 1

	if Input.is_physical_key_pressed(KEY_S):
		direction.z += 1

	if Input.is_physical_key_pressed(KEY_A):
		direction.x -= 1

	if Input.is_physical_key_pressed(KEY_D):
		direction.x += 1

	direction = (
		player.transform.basis * direction
	).normalized()

	player.velocity.x = direction.x * WALK_SPEED
	player.velocity.z = direction.z * WALK_SPEED

	if not player.is_on_floor():
		player.velocity.y -= gravity * delta
	else:
		player.velocity.y = 0

	var previous_position = player.global_position
	player.move_and_slide()
	if not finished:
		elapsed += delta
		travelled += Vector2(player.global_position.x - previous_position.x, player.global_position.z - previous_position.z).length()
	update_acoustic_occlusion(delta)
	update_pulse_occlusion()
	update_acoustic_zone(delta)
	update_interface() 

func create_acoustic_bus(source_name: String) -> String:
	var bus_name = "Acoustic_" + source_name

	var bus_index = AudioServer.get_bus_index(bus_name)

	if bus_index == -1:
		AudioServer.add_bus()
		bus_index = AudioServer.bus_count - 1

		AudioServer.set_bus_name(
			bus_index,
			bus_name
		)

		AudioServer.set_bus_send(
			bus_index,
			"RoomReverb"
		)

	var lowpass = AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = CLEAR_CUTOFF
	lowpass.resonance = 0.5

	AudioServer.add_bus_effect(
		bus_index,
		lowpass
	)

	acoustic_filters[source_name] = lowpass

	return bus_name


func update_acoustic_occlusion(delta: float):
	var space_state = get_world_3d().direct_space_state

	for source in sources:
		if str(source.name) == "Pulse":
			continue
		
		var audio = source.get_node("Audio") as AudioStreamPlayer3D

		var query = PhysicsRayQueryParameters3D.create(
			camera.global_position,
			source.global_position
		)

		query.exclude = [player.get_rid()]
		query.collide_with_bodies = true
		query.collide_with_areas = false

		var result = space_state.intersect_ray(query)

		var is_occluded = not result.is_empty()

		var target_cutoff = CLEAR_CUTOFF
		var target_volume = CLEAR_VOLUME

		if is_occluded:
			target_cutoff = OCCLUDED_CUTOFF
			target_volume = OCCLUDED_VOLUME

		var lowpass = acoustic_filters.get(
			str(source.name)
		) as AudioEffectLowPassFilter

		var blend = 1.0 - exp(
			-OCCLUSION_SPEED * delta
		)

		if lowpass != null:
			lowpass.cutoff_hz = lerpf(
				lowpass.cutoff_hz,
				target_cutoff,
				blend
			)

		audio.volume_db = lerpf(
			audio.volume_db,
			target_volume,
			blend
		)


func create_reverb_bus():
	var bus_index = AudioServer.get_bus_index("RoomReverb")
	if bus_index == -1:
		AudioServer.add_bus()
		bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_index, "RoomReverb")

	AudioServer.set_bus_send(bus_index, "Master")

	room_reverb = AudioEffectReverb.new()
	room_reverb.room_size = WET_SIZE
	room_reverb.damping = WET_DAMPING
	room_reverb.wet = WET_WET
	room_reverb.dry = 1.0
	room_reverb.spread = 1.0

	AudioServer.add_bus_effect(bus_index, room_reverb)

func update_acoustic_zone(delta: float):
	var wet_zone = player.global_position.z > 0.0
	current_zone = "REVERB ZONE" if wet_zone else "DRY ZONE"
	var blend = 1.0 - exp(-REVERB_TRANSITION_SPEED * delta)
	room_reverb.wet = lerpf(room_reverb.wet, WET_WET if wet_zone else DRY_WET, blend)
	room_reverb.room_size = lerpf(room_reverb.room_size, WET_SIZE if wet_zone else DRY_SIZE, blend)
	room_reverb.damping = lerpf(room_reverb.damping, WET_DAMPING if wet_zone else DRY_DAMPING, blend)

func reset_trial(visual_mode: bool):
	if is_instance_valid(summary_overlay):
		summary_overlay.hide()

	player.position = Vector3(-5, 0.05, 7)
	player.rotation = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO

	discovered.clear()

	for key in source_registry:
		source_registry[key]["discovered"] = false

	elapsed = 0.0
	travelled = 0.0
	finished = false
	trial_valid = true

	trial_mode = "visual" if visual_mode else "audio"
	lights_enabled = visual_mode
	gallery_lighting.visible = visual_mode

	environment.ambient_light_energy = 0.55 if visual_mode else 0.08

	for source in sources:
		source.get_node("Visual").visible = visual_mode
		var audio = source.get_node("Audio") as AudioStreamPlayer3D

		if audio.stream != null:
			audio.play(0.0)

	pulse_last_state = ""

	var resonance_bus = AudioServer.get_bus_index("Acoustic_Resonance")

	if resonance_bus != -1:
		AudioServer.set_bus_send(resonance_bus, "RoomReverb")

	var breath = get_node_or_null("Breath/Audio") as AudioStreamPlayer3D

	if breath != null:
		breath.bus = "Acoustic_Breath"

	current_zone = "REVERB ZONE"

	room_reverb.wet = WET_WET
	room_reverb.room_size = WET_SIZE
	room_reverb.damping = WET_DAMPING

	update_interface()

func create_discovery_area(source: Node3D, visual: MeshInstance3D) -> Area3D:
	var area = Area3D.new()
	area.name = "DiscoveryArea"
	var collision = CollisionShape3D.new()
	var sphere = SphereShape3D.new()
	sphere.radius = 1.5
	collision.shape = sphere
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true
	area.add_child(collision)
	source.add_child(area)
	area.body_entered.connect(_on_discovery_entered.bind(source))
	register_source(source, visual, area)
	return area



func _on_discovery_entered(body: Node3D, source: Node3D):
	if body != player or finished:
		return

	var key = str(source.name)

	if not register_discovery(key):
		return

	source_registry[key]["discovered"] = true
	source_registry[key]["visual"].visible = true



func create_chamber_bus():
	var bus_name = "ChamberReverb"

	if AudioServer.get_bus_index(bus_name) != -1:
		return

	AudioServer.add_bus(1)

	var bus_index = 1

	AudioServer.set_bus_name(bus_index, bus_name)
	AudioServer.set_bus_send(bus_index, "Master")

	var reverb = AudioEffectReverb.new()

	reverb.room_size = 0.65
	reverb.damping = 0.4
	reverb.wet = 0.25
	reverb.dry = 1.0
	reverb.spread = 1.0

	AudioServer.add_bus_effect(bus_index, reverb)

	print("ChamberReverb bus created")


func create_chamber_zone():
	var area = Area3D.new()
	area.name = "ResonanceChamber"

	area.position = Vector3(-5, 2, -6)

	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true

	var collision = CollisionShape3D.new()
	var shape = BoxShape3D.new()

	shape.size = Vector3(5, 4, 5)
	collision.shape = shape

	area.add_child(collision)
	add_child(area)

	area.body_entered.connect(_on_chamber_entered)
	area.body_exited.connect(_on_chamber_exited)


func _on_chamber_entered(body: Node3D):
	if body != player:
		return

	var bus_index = AudioServer.get_bus_index(
		"Acoustic_Resonance"
	)

	if bus_index == -1:
		return

	AudioServer.set_bus_send(
		bus_index,
		"ChamberReverb"
	)

	print("ENTER: Resonance Chamber")
	print("Resonance routing: ChamberReverb")


func _on_chamber_exited(body: Node3D):
	if body != player:
		return

	var bus_index = AudioServer.get_bus_index(
		"Acoustic_Resonance"
	)

	if bus_index == -1:
		return

	AudioServer.set_bus_send(
		bus_index,
		"RoomReverb"
	)

	print("EXIT: Resonance Chamber")
	print("Resonance routing: RoomReverb")


func is_pulse_blocked(source: Node3D) -> bool:
	var query = PhysicsRayQueryParameters3D.create(
		camera.global_position,
		source.global_position
	)

	query.exclude = [player.get_rid()]
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var space_state = get_world_3d().direct_space_state
	var result = space_state.intersect_ray(query)

	if result.is_empty():
		return false

	return result["collider"].name == "AcousticObstacle"


func update_pulse_occlusion():
	var source = get_node_or_null("Pulse") as Node3D

	if source == null:
		return

	var blocked = is_pulse_blocked(source)

	var state = "blocked" if blocked else "clear"

	if state == pulse_last_state:
		return

	pulse_last_state = state

	print("Pulse: ", state)

	apply_pulse_audio(source, blocked)

func create_pulse_blocked_bus():
	var bus_name = "PulseBlocked"

	if AudioServer.get_bus_index(bus_name) != -1:
		return

	AudioServer.add_bus()

	var index = AudioServer.bus_count - 1

	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "RoomReverb")

	var lowpass = AudioEffectLowPassFilter.new()

	lowpass.cutoff_hz = 900.0
	lowpass.resonance = 0.5

	AudioServer.add_bus_effect(index, lowpass)

	print("PulseBlocked bus created")


func apply_pulse_audio(source: Node3D, blocked: bool):
	var audio = source.get_node("Audio") as AudioStreamPlayer3D

	if blocked:
		audio.bus = "PulseBlocked"
	else:
		audio.bus = "Acoustic_Pulse"

	print("Pulse routing: ", audio.bus)

func register_source(source: Node3D, visual: MeshInstance3D, area: Area3D):
	var key = str(source.name)
	source_registry[key] = {
		"audio": source.get_node("Audio") as AudioStreamPlayer3D,
		"visual": visual,
		"area": area,
		"discovered": false
	}
	print("Registered source: ", key)


func create_absorbed_corridor_bus():
	var bus_name = "AbsorbedCorridor"

	if AudioServer.get_bus_index(bus_name) != -1:
		return

	AudioServer.add_bus()
	var bus_index = AudioServer.bus_count - 1

	AudioServer.set_bus_name(bus_index, bus_name)
	AudioServer.set_bus_send(bus_index, "Master")

	var lowpass = AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = 1200.0
	lowpass.resonance = 0.5

	AudioServer.add_bus_effect(bus_index, lowpass)

	var reverb = AudioEffectReverb.new()
	reverb.room_size = 0.2
	reverb.damping = 0.85
	reverb.wet = 0.06
	reverb.dry = 1.0
	reverb.spread = 0.4

	AudioServer.add_bus_effect(bus_index, reverb)

	print("AbsorbedCorridor bus created")


func create_absorbed_corridor_zone():
	var area = Area3D.new()
	area.name = "AbsorbedCorridorZone"
	area.position = Vector3(5, 2, 7)

	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true

	var collision = CollisionShape3D.new()
	var shape = BoxShape3D.new()

	shape.size = Vector3(4, 4, 4)
	collision.shape = shape

	area.add_child(collision)
	add_child(area)

	area.body_entered.connect(_on_absorbed_corridor_entered)
	area.body_exited.connect(_on_absorbed_corridor_exited)

	print("AbsorbedCorridor zone created")

func _on_absorbed_corridor_entered(body: Node3D):
	if body != player:
		return

	print("ENTER: Absorbed Corridor")

	for source in sources:
		if source.name == "Breath":
			var audio = source.get_node("Audio") as AudioStreamPlayer3D
			audio.bus = "AbsorbedCorridor"
			print("Breath routing: ", audio.bus)
			break


func _on_absorbed_corridor_exited(body: Node3D):
	if body != player:
		return

	print("EXIT: Absorbed Corridor")

	for source in sources:
		if source.name == "Breath":
			var audio = source.get_node("Audio") as AudioStreamPlayer3D
			audio.bus = "Acoustic_Breath"
			print("Breath routing: ", audio.bus)
			break


func register_discovery(source_name: String) -> bool:
	if not source_registry.has(source_name):
		return false

	if discovered.has(source_name):
		print("Already discovered: ", source_name)
		return false

	discovered[source_name] = true

	print("Discovered: ", source_name)
	print("Found: ", discovered.size(), "/3")

	
	if discovered.size() == 3 and not finished:
		finished = true

		if trial_valid:
			results[trial_mode] = [elapsed, travelled]

		print("Trial complete: ", trial_mode, " | ", elapsed, " s | ", travelled, " m")
		trial_completed.emit(trial_mode, elapsed, travelled)

	update_interface()
	return true


func _on_trial_completed(
	mode: String,
	time: float,
	distance: float
):

	print("SIGNAL RECEIVED: trial_completed")
	print("Mode: ", mode)
	print("Time: ", time)
	print("Distance: ", distance)

	show_completion_screen()

func create_gallery_fixture(fixture_position: Vector3):
	var fixture = Node3D.new()
	fixture.position = fixture_position
	gallery_lighting.add_child(fixture)

	var housing = MeshInstance3D.new()
	var housing_mesh = BoxMesh.new()
	housing_mesh.size = Vector3(0.24, 0.12, 3.2)
	housing.mesh = housing_mesh
	housing.material_override = make_material(Color("#15191e"))
	fixture.add_child(housing)

	var diffuser = MeshInstance3D.new()
	var diffuser_mesh = BoxMesh.new()
	diffuser_mesh.size = Vector3(0.12, 0.025, 3.0)
	diffuser.mesh = diffuser_mesh
	diffuser.position.y = -0.07

	var diffuser_material = StandardMaterial3D.new()
	diffuser_material.albedo_color = Color("#dce6ef")
	diffuser_material.emission_enabled = true
	diffuser_material.emission = Color("#dce6ef")
	diffuser_material.emission_energy_multiplier = 1.6

	diffuser.material_override = diffuser_material
	fixture.add_child(diffuser)

	var light = SpotLight3D.new()
	light.position.y = -0.12
	light.rotation_degrees.x = -90.0
	light.light_color = Color("#dce6ef")
	light.light_energy = 4.0
	light.spot_range = 9.0
	light.spot_angle = 72.0
	light.spot_angle_attenuation = 0.45
	light.shadow_enabled = true
	fixture.add_child(light)

func create_visual_box(
	parent: Node3D,
	object_name: String,
	box_size: Vector3,
	box_position: Vector3,
	material: Material
) -> MeshInstance3D:

	var instance = MeshInstance3D.new()
	instance.name = object_name

	var mesh = BoxMesh.new()
	mesh.size = box_size

	instance.mesh = mesh
	instance.position = box_position
	instance.material_override = material

	parent.add_child(instance)

	return instance 
	
func create_gallery_architecture():

	var architecture = Node3D.new()
	architecture.name = "GalleryArchitecture"
	add_child(architecture)

	var panel_material = make_material(Color("#50555b"))
	panel_material.roughness = 0.88

	var seam_material = make_material(Color("#20252b"))
	seam_material.roughness = 0.95

	var trim_material = make_material(Color("#252a30"))
	trim_material.metallic = 0.45
	trim_material.roughness = 0.4

	var obstacle_panel = make_material(Color("#393e44"))
	obstacle_panel.roughness = 0.85

	apply_surface_texture(panel_material, 0.85, 0.35, 404)
	apply_surface_texture(obstacle_panel, 1.5, 0.45, 505)

	# SIDE WALL PANELS

	for side in [-1, 1]:
		for i in range(10):

			var z = -9.0 + i * 2.0

			create_visual_box(
				architecture,
				"SidePanel_%s_%s" % [side, i],
				Vector3(0.035, 3.65, 1.94),
				Vector3(side * 7.82, 2.0, z),
				panel_material
			)

	# NORTH AND SOUTH WALL PANELS

	for side in [-1, 1]:
		for i in range(8):

			var x = -7.0 + i * 2.0

			create_visual_box(
				architecture,
				"EndPanel_%s_%s" % [side, i],
				Vector3(1.94, 3.65, 0.035),
				Vector3(x, 2.0, side * 9.82),
				panel_material
			)

	# BASEBOARD TRIMS

	for side in [-1, 1]:

		create_visual_box(
			architecture,
			"SideTrim_%s" % side,
			Vector3(0.065, 0.15, 19.65),
			Vector3(side * 7.79, 0.075, 0),
			trim_material
		)

		create_visual_box(
			architecture,
			"EndTrim_%s" % side,
			Vector3(15.65, 0.15, 0.065),
			Vector3(0, 0.075, side * 9.79),
			trim_material
		)

	# FLOOR JOINTS

	for i in range(-3, 4):

		create_visual_box(
			architecture,
			"FloorJointX_%s" % i,
			Vector3(0.028, 0.006, 19.65),
			Vector3(i * 2.0, 0.005, 0),
			seam_material
		)

	for i in range(-4, 5):

		create_visual_box(
			architecture,
			"FloorJointZ_%s" % i,
			Vector3(15.65, 0.006, 0.028),
			Vector3(0, 0.006, i * 2.0),
			seam_material
		)

	# CENTRAL ACOUSTIC WALL PANELS

	for side in [-1, 1]:
		for i in range(20):

			var z = -4.75 + i * 0.5

			create_visual_box(
				architecture,
				"AcousticPanel_%s_%s" % [side, i],
				Vector3(0.055, 3.7, 0.44),
				Vector3(side * 0.33, 2.0, z),
				obstacle_panel
			)

	# CENTRAL WALL EDGE TRIMS

	for side in [-1, 1]:

		create_visual_box(
			architecture,
			"ObstacleEdge_%s" % side,
			Vector3(0.72, 3.8, 0.065),
			Vector3(0, 2.0, side * 5.01),
			trim_material
		)

func apply_surface_texture(
	material: StandardMaterial3D,
	texture_scale: float,
	normal_strength: float,
	seed_value: int
):
	var noise = FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.055
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4

	var surface_texture = NoiseTexture2D.new()
	surface_texture.width = 512
	surface_texture.height = 512
	surface_texture.seamless = true
	surface_texture.noise = noise

	var gradient = Gradient.new()
	gradient.colors = PackedColorArray([
		Color("#b0b0b0"),
		Color("#dedede"),
		Color("#ffffff")
	])
	gradient.offsets = PackedFloat32Array([
		0.0, 0.5, 1.0
	])

	surface_texture.color_ramp = gradient

	var normal_texture = NoiseTexture2D.new()
	normal_texture.width = 512
	normal_texture.height = 512
	normal_texture.seamless = true
	normal_texture.noise = noise
	normal_texture.as_normal_map = true
	normal_texture.bump_strength = 3.0

	material.albedo_texture = surface_texture
	material.normal_enabled = true
	material.normal_texture = normal_texture
	material.normal_scale = normal_strength

	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * texture_scale

func sculpture_material(
	color: Color,
	metallic: float,
	roughness: float,
	emission_strength: float
) -> StandardMaterial3D:

	var material = StandardMaterial3D.new()

	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness

	material.emission_enabled = emission_strength > 0.0
	material.emission = color
	material.emission_energy_multiplier = emission_strength

	return material


func sculpture_part(
	parent: Node3D,
	mesh: Mesh,
	material: Material,
	part_position: Vector3,
	part_rotation: Vector3
) -> MeshInstance3D:

	var part = MeshInstance3D.new()

	part.mesh = mesh
	part.material_override = material
	part.position = part_position
	part.rotation_degrees = part_rotation

	parent.add_child(part)

	return part
	
func build_sound_sculpture(
	parent: Node3D,
	source_name: String,
	_source_color: Color
):

	var dark_material = sculpture_material(
		Color("#20262d"), 0.85, 0.28, 0.0
	)

	match source_name:

		"Resonance":

			var gold = sculpture_material(
				Color("#d9a441"), 0.8, 0.25, 0.35
			)

			var luminous_gold = sculpture_material(
				Color("#ffd47a"), 0.35, 0.3, 1.2
			)

			for i in range(5):

				var radius = 0.18 + i * 0.115

				var ring = TorusMesh.new()
				ring.inner_radius = radius - 0.022
				ring.outer_radius = radius + 0.022
				ring.rings = 64
				ring.ring_segments = 24

				sculpture_part(
					parent,
					ring,
					luminous_gold if i % 2 == 0 else gold,
					Vector3.ZERO,
					Vector3(
						90.0 + i * 12.0,
						i * 22.0,
						i * 8.0
					)
				)

			var core = SphereMesh.new()
			core.radius = 0.13
			core.height = 0.26

			sculpture_part(
				parent,
				core,
				luminous_gold,
				Vector3.ZERO,
				Vector3.ZERO
			)

		"Pulse":

			var red = sculpture_material(
				Color("#e84d58"), 0.65, 0.28, 0.65
			)

			var luminous_red = sculpture_material(
				Color("#ff626c"), 0.3, 0.3, 1.5
			)

			var core = BoxMesh.new()
			core.size = Vector3(0.42, 0.42, 0.42)

			sculpture_part(
				parent,
				core,
				dark_material,
				Vector3.ZERO,
				Vector3(25, 35, 15)
			)

			for axis in [
				Vector3.RIGHT,
				Vector3.LEFT,
				Vector3.UP,
				Vector3.DOWN,
				Vector3.FORWARD,
				Vector3.BACK
			]:

				for i in range(2):

					var module = BoxMesh.new()
					module.size = Vector3.ONE * (
						0.24 - i * 0.07
					)

					sculpture_part(
						parent,
						module,
						red if i == 0 else luminous_red,
						axis * (0.32 + i * 0.24),
						Vector3(
							i * 20.0,
							i * 35.0,
							i * 15.0
						)
					)

		"Breath":

			var cyan = sculpture_material(
				Color("#54cbd0"), 0.55, 0.3, 0.65
			)

			var luminous_cyan = sculpture_material(
				Color("#91f5ed"), 0.2, 0.35, 1.25
			)

			for strand in range(3):

				var phase = TAU * strand / 3.0

				for i in range(48):

					var t = float(i) / 47.0
					var angle = t * TAU * 1.4 + phase
					var radius = 0.24 + 0.16 * sin(t * PI)

					var bead = SphereMesh.new()
					bead.radius = 0.055
					bead.height = 0.11
					bead.radial_segments = 16
					bead.rings = 8

					var point = Vector3(
						cos(angle) * radius,
						(t - 0.5) * 1.15,
						sin(angle) * radius
					)

					sculpture_part(
						parent,
						bead,
						luminous_cyan if strand == 0 else cyan,
						point,
						Vector3.ZERO
					)

func hud_style(
	background_color: Color,
	border_color: Color,
	corner_radius: int = 8
) -> StyleBoxFlat:

	var style = StyleBoxFlat.new()

	style.bg_color = background_color
	style.border_color = border_color
	style.set_border_width_all(1)
	style.set_corner_radius_all(corner_radius)

	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10

	return style


func hud_panel(parent: Control) -> PanelContainer:

	var panel = PanelContainer.new()

	panel.add_theme_stylebox_override(
		"panel",
		hud_style(
			Color("#e60b1118"),
			Color("#34404c")
		)
	)

	# Explicit RGBA for translucent background.
	var style = panel.get_theme_stylebox("panel") as StyleBoxFlat
	style.bg_color = Color(0.043, 0.067, 0.094, 0.90)

	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)

	return panel


func hud_label(
	parent: Control,
	content: String,
	font_size: int,
	text_color: Color
) -> Label:

	var label = Label.new()

	label.text = content
	label.add_theme_font_size_override(
		"font_size", font_size
	)

	label.add_theme_color_override(
		"font_color", text_color
	)

	label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	parent.add_child(label)

	return label 
	
func hud_ignore_mouse(node: Node):

	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE

	for child in node.get_children():
		hud_ignore_mouse(child)

func create_completion_screen(parent: Control):

	summary_overlay = Control.new()
	summary_overlay.name = "CompletionScreen"

	parent.add_child(summary_overlay)

	summary_overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	var backdrop = ColorRect.new()
	backdrop.color = Color(0.025, 0.035, 0.05, 0.82)

	summary_overlay.add_child(backdrop)

	backdrop.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	var center = CenterContainer.new()
	summary_overlay.add_child(center)

	center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	var panel = hud_panel(center)
	panel.custom_minimum_size = Vector2(560, 0)

	var style = hud_style(
		Color("#101720"),
		Color("#465462"),
		12
	)

	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 20
	style.content_margin_bottom = 20

	panel.add_theme_stylebox_override(
		"panel", style
	)

	var content = VBoxContainer.new()
	content.add_theme_constant_override(
		"separation", 10
	)

	panel.add_child(content)

	# HEADER

	var eyebrow = hud_label(
		content,
		"ACOUSTIC EXPERIENCE / SESSION REPORT",
		11,
		HUD_MUTED
	)

	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var heading = hud_label(
		content,
		"Experience complete",
		30,
		HUD_TEXT
	)

	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	summary_mode = hud_label(
		content,
		"",
		14,
		HUD_AUDIO
	)

	summary_mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	content.add_child(HSeparator.new())

	# DISCOVERED SOURCES

	var source_row = HBoxContainer.new()
	source_row.add_theme_constant_override(
		"separation", 10
	)

	content.add_child(source_row)

	for source_name in [
		"Resonance", "Pulse", "Breath"
	]:

		var accent: Color = HUD_SOURCE_COLORS[source_name]

		var source_panel = PanelContainer.new()

		source_panel.size_flags_horizontal = (
			Control.SIZE_EXPAND_FILL
		)

		source_panel.add_theme_stylebox_override(
			"panel",
			hud_style(
				Color("#18212b"),
				accent,
				6
			)
		)

		source_row.add_child(source_panel)

		var column = VBoxContainer.new()
		source_panel.add_child(column)

		var symbol = "◎"

		match source_name:
			"Pulse":
				symbol = "▦"
			"Breath":
				symbol = "≋"

		var icon_label = hud_label(
			column, symbol, 26, accent
		)

		icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

		var name_label = hud_label(
			column, source_name, 15, HUD_TEXT
		)

		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

		var state = hud_label(
			column, "DISCOVERED", 10, accent
		)

		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# SESSION METRICS

	var metrics = HBoxContainer.new()

	metrics.add_theme_constant_override(
		"separation", 24
	)

	content.add_child(metrics)

	var time_column = VBoxContainer.new()

	time_column.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	metrics.add_child(time_column)

	hud_label(
		time_column,
		"ELAPSED TIME",
		11,
		HUD_MUTED
	)

	summary_time = hud_label(
		time_column,
		"0.0 s",
		32,
		HUD_TEXT
	)

	var distance_column = VBoxContainer.new()

	distance_column.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	metrics.add_child(distance_column)

	hud_label(
		distance_column,
		"DISTANCE",
		11,
		HUD_MUTED
	)

	summary_distance = hud_label(
		distance_column,
		"0.0 m",
		32,
		HUD_TEXT
	)

	content.add_child(HSeparator.new())

	# SESSION COMPARISON

	hud_label(
		content,
		"SESSION COMPARISON",
		12,
		HUD_MUTED
	)

	summary_audio_result = hud_label(
		content,
		"",
		15,
		HUD_AUDIO
	)

	summary_visual_result = hud_label(
		content,
		"",
		15,
		HUD_VISUAL
	)

	summary_comparison = hud_label(
		content,
		"",
		13,
		HUD_TEXT
	)

	summary_comparison.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	summary_notice = hud_label(
		content,
		"",
		12,
		HUD_VISUAL
	)

	summary_notice.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	content.add_child(HSeparator.new())

	var restart_hint = hud_label(
		content,
		"R  Audio trial     |     V  Visual trial",
		14,
		HUD_TEXT
	)

	restart_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	summary_overlay.hide()

	hud_ignore_mouse(summary_overlay)
	
func show_completion_screen():

	if not is_instance_valid(summary_overlay):
		return

	summary_time.text = "%.1f s" % elapsed
	summary_distance.text = "%.1f m" % travelled

	summary_notice.text = ""
	summary_comparison.text = ""

	if not trial_valid:

		summary_mode.text = "INSPECTION SESSION"

		summary_mode.add_theme_color_override(
			"font_color", HUD_VISUAL
		)

		summary_notice.text = (
			"Inspection session — results not scored"
		)

	elif trial_mode == "visual":

		summary_mode.text = "VISUAL TRIAL COMPLETED"

		summary_mode.add_theme_color_override(
			"font_color", HUD_VISUAL
		)

	else:

		summary_mode.text = "AUDIO TRIAL COMPLETED"

		summary_mode.add_theme_color_override(
			"font_color", HUD_AUDIO
		)

	summary_audio_result.text = (
		"AUDIO     —     No recorded trial"
	)

	summary_visual_result.text = (
		"VISUAL    —     No recorded trial"
	)

	if results.has("audio"):

		var audio_result = results["audio"]

		summary_audio_result.text = (
			"AUDIO     %.1f s     |     %.1f m"
			% [audio_result[0], audio_result[1]]
		)

	if results.has("visual"):

		var visual_result = results["visual"]

		summary_visual_result.text = (
			"VISUAL    %.1f s     |     %.1f m"
			% [visual_result[0], visual_result[1]]
		)

	if results.has("audio") and results.has("visual"):

		var audio_result = results["audio"]
		var visual_result = results["visual"]

		var time_difference = (
			float(audio_result[0]) -
			float(visual_result[0])
		)

		var distance_difference = (
			float(audio_result[1]) -
			float(visual_result[1])
		)

		summary_comparison.text = (
			"Audio − Visual: %+.1f s  |  %+.1f m"
			% [time_difference, distance_difference]
		)

	else:

		summary_comparison.text = (
			"Complete both trial modes to compare results"
		)

	summary_overlay.show() 
