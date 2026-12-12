class_name HomeMedia
extends Node3D
## Original Home TV/soundbar restored as fixed, independently powered devices.
## Animation is local presentation, with no network or audio/video playback.

signal power_changed(enabled: bool)

const SCREEN_SHADER = preload("res://scripts/interaction/tv_screen.gdshader")
const MANIFEST_PATH := "res://data/media_devices.json"
const DEVICE_ID := "living-tv"
const TV_CASE_SIZE := Vector3(0.035, 0.99, 1.65)
const SCREEN_SIZE := Vector2(1.618, 0.958)
const BACKLIGHT_ENERGY := 0.10

var _built := false
var _powered := false
var _foreground := true
var _level := 0.0
var _elapsed := 0.0
var _transition: Tween
var _tv: Node3D
var _bar: Node3D
var _screen: MeshInstance3D
var _screen_material: ShaderMaterial
var _led_materials: Array[StandardMaterial3D] = []
var _backlight_materials: Array[StandardMaterial3D] = []
var _notes: Array[Sprite3D] = []
var _bar_bounds: AABB
var _targets: Array[Dictionary] = []


func _ready() -> void:
	set_process(false)
	visibility_changed.connect(_sync_activity)


func configure(source: Dictionary) -> bool:
	if _built:
		return true
	var panel: Dictionary = {}
	var console: Dictionary = {}
	for entry: Dictionary in source.get("model", {}).get("objects", []):
		if entry.get("name") == "Painel de TV em madeira":
			panel = entry
		elif entry.get("name") == "Rack suspenso - módulo fechado":
			console = entry
	if panel.is_empty() or console.is_empty():
		push_error("Media devices require the original TV panel and console anchors.")
		return false
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not metadata is Dictionary or metadata.get("schema_version") != 1:
		push_error("Home media manifest is missing or unsupported.")
		return false
	var asset: String = metadata.soundbar.asset
	if not ResourceLoader.exists(asset):
		push_error("The original soundbar must be imported before loading Home.")
		return false
	var soundbar_scene := load(asset) as PackedScene
	if soundbar_scene == null:
		push_error("The original soundbar could not be loaded as a scene.")
		return false
	# Offsets are the original reference-scenes.ts/media-devices.ts placements.
	# Derive their world anchors from the unchanged architectural source.
	_tv = Node3D.new()
	_tv.name = "LivingTelevision"
	_tv.set_meta("home_interaction_id", DEVICE_ID)
	add_child(_tv)
	_tv.position = Vector3(float(panel.x) + 0.11, float(panel.z) - 0.38, float(panel.y))
	_create_television()
	_bar = Node3D.new()
	_bar.name = "LivingSoundbar"
	_bar.set_meta("home_interaction_id", DEVICE_ID)
	add_child(_bar)
	_bar.position = Vector3(float(panel.x) + 0.30, float(console.z) + float(console.sz) * 0.5 + 0.001, float(panel.y))
	# Authored grille and indicators face local +Z; +90 turns them into +X,
	# towards the room, matching the original interactive runtime.
	_bar.rotation.y = PI * 0.5
	var soundbar := soundbar_scene.instantiate() as Node3D
	_bar.add_child(soundbar)
	_prepare_bar_materials(soundbar)
	var b: Dictionary = metadata.soundbar.local_bounds
	var minimum := Vector3(float(b.min[0]), float(b.min[1]), float(b.min[2]))
	var maximum := Vector3(float(b.max[0]), float(b.max[1]), float(b.max[2]))
	_bar_bounds = AABB(minimum, maximum - minimum)
	_create_body(_bar, _bar_bounds)
	_create_notes()
	_prepare_backlight()
	_targets.append({"id": DEVICE_ID, "label": "TV and soundbar", "anchor": _tv,
		"bounds": AABB(-TV_CASE_SIZE * 0.5, TV_CASE_SIZE).grow(0.004)})
	_targets.append({"id": DEVICE_ID, "label": "TV and soundbar", "anchor": _bar,
		"bounds": _bar_bounds.grow(0.008)})
	_built = true
	_apply_level(1.0 if _powered else 0.0)
	_sync_activity()
	return true


func _create_television() -> void:
	var shell := MeshInstance3D.new()
	shell.name = "GraphiteTelevisionCase"
	shell.mesh = _rounded_tv_case()
	var graphite := StandardMaterial3D.new()
	graphite.resource_name = "TelevisionGraphite"
	graphite.albedo_color = Color("15191b")
	graphite.roughness = 0.34
	graphite.metallic = 0.45
	graphite.metallic_specular = 0.30
	shell.material_override = graphite
	_tv.add_child(shell)
	_create_body(_tv, AABB(-TV_CASE_SIZE * 0.5, TV_CASE_SIZE))
	_screen = MeshInstance3D.new()
	_screen.name = "LocalAmbientDisplay"
	var plane := QuadMesh.new()
	plane.size = SCREEN_SIZE
	_screen.mesh = plane
	_screen.position.x = 0.0185
	_screen.rotation.y = PI * 0.5
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_screen_material = ShaderMaterial.new()
	_screen_material.resource_name = "HomeAmbientTelevision"
	_screen_material.shader = SCREEN_SHADER
	_screen.material_override = _screen_material
	_tv.add_child(_screen)


func _rounded_tv_case() -> ArrayMesh:
	# Four manufacturing rings preserve the source box envelope while giving
	# its thin metal bezel softly rounded corners; 192 triangles in one draw.
	var rings: Array[PackedVector3Array] = []
	var depth := TV_CASE_SIZE.x * 0.5
	for section: Vector2 in [Vector2(-depth, 0.002), Vector2(-depth + 0.002, 0.0), Vector2(depth - 0.002, 0.0), Vector2(depth, 0.002)]:
		var ring := PackedVector3Array()
		var half_w := TV_CASE_SIZE.z * 0.5 - section.y
		var half_h := TV_CASE_SIZE.y * 0.5 - section.y
		var radius := 0.014 - section.y
		for corner in 4:
			var angle := float(corner) * PI * 0.5
			var center := Vector2(half_w - radius, half_h - radius)
			if corner in [1, 2]: center.x = -center.x
			if corner in [2, 3]: center.y = -center.y
			for step in 6:
				var a := angle + float(step) * PI * 0.5 / 5.0
				var p := center + Vector2(cos(a), sin(a)) * radius
				ring.append(Vector3(section.x, p.y, p.x))
		rings.append(ring)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for section in rings.size() - 1:
		for i in rings[section].size():
			var next := (i + 1) % rings[section].size()
			for p in [rings[section][i], rings[section][next], rings[section + 1][i], rings[section][next], rings[section + 1][next], rings[section + 1][i]]:
				surface.add_vertex(p)
	for section in [0, rings.size() - 1]:
		var center := Vector3(rings[section][0].x, 0.0, 0.0)
		for i in rings[section].size():
			var next := (i + 1) % rings[section].size()
			var points := [center, rings[section][next], rings[section][i]] if section == 0 else [center, rings[section][i], rings[section][next]]
			for p: Vector3 in points:
				surface.add_vertex(p)
	surface.generate_normals()
	return surface.commit()


func _create_body(parent: Node3D, bounds: AABB) -> void:
	var body := StaticBody3D.new()
	body.name = "PhysicalDevice"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("home_interaction_id", DEVICE_ID)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bounds.size
	collision.shape = box
	collision.position = bounds.get_center()
	body.add_child(collision)
	parent.add_child(body)


func _prepare_bar_materials(visual: Node3D) -> void:
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var authored := mesh.get_active_material(index) as StandardMaterial3D
			if authored == null:
				continue
			var material: StandardMaterial3D = authored.duplicate()
			mesh.set_surface_override_material(index, material)
			if material.resource_name == "Soundbar status indicator":
				material.emission_enabled = true
				material.emission = Color("9bd9e5")
				material.emission_energy_multiplier = 0.0
				_led_materials.append(material)


func _create_notes() -> void:
	var texture: Texture2D = load("res://assets/media/music-note.svg")
	for index in 3:
		var note := Sprite3D.new()
		note.name = "MusicNote%d" % index
		note.texture = texture
		note.pixel_size = 0.0019
		note.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		note.no_depth_test = false
		note.shaded = false
		note.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		note.modulate = Color("b7e4e8")
		note.visible = false
		_bar.add_child(note)
		_notes.append(note)


func _prepare_backlight() -> void:
	# The preserved fixed-living batch contains this original diffuser, behind
	# the TV. Bind only that surface; the room's other fixtures remain separate.
	var world := get_parent()
	if world == null:
		return
	for visual: Node in world.get_children():
		if visual.scene_file_path != "res://assets/legacy/fixed-living.glb":
			continue
		var diffuser := visual.find_child("Surface_5", true, false) as MeshInstance3D
		if diffuser == null or diffuser.mesh == null:
			continue
		for index in diffuser.mesh.get_surface_count():
			var authored := diffuser.get_active_material(index) as StandardMaterial3D
			if authored == null or authored.resource_name != "light":
				continue
			var material: StandardMaterial3D = authored.duplicate()
			# The original diffuser extends about 5 cm beyond the case. Its
			# imported white albedo otherwise becomes a solid luminous frame,
			# even with emission disabled. Keep the authored rear placement,
			# but make its passive finish dark and its powered warmth restrained.
			material.albedo_color = Color("252220")
			material.emission_enabled = true
			material.emission_energy_multiplier = 0.0
			diffuser.set_surface_override_material(index, material)
			_backlight_materials.append(material)


func get_interaction_targets() -> Array[Dictionary]:
	return _targets.duplicate()


func is_powered() -> bool:
	return _powered


func set_power(enabled: bool, immediate: bool = false) -> void:
	var changed := _powered != enabled
	if not changed and (not immediate or is_equal_approx(_level, 1.0 if enabled else 0.0)):
		return
	_powered = enabled
	if _transition != null:
		_transition.kill()
		_transition = null
	if immediate or not is_inside_tree() or not is_visible_in_tree() or not _foreground:
		_apply_level(1.0 if enabled else 0.0)
	else:
		_transition = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_transition.tween_method(_apply_level, _level, 1.0 if enabled else 0.0, 0.28)
	_sync_activity()
	if changed:
		power_changed.emit(enabled)


func set_presentation(room: String, _walls: String = "full", _roof: bool = true) -> void:
	# The original wood TV panel and console remain available in cutaways;
	# these devices follow those fixed surfaces rather than floating elsewhere.
	visible = room in ["all", "living"]
	_sync_activity()


func set_foreground(active: bool) -> void:
	_foreground = active
	_sync_activity()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		set_foreground(false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		set_foreground(true)


func _sync_activity() -> void:
	if not _built:
		return
	var active := _powered and is_visible_in_tree() and _foreground
	set_process(active)
	for note in _notes:
		note.visible = active
	if (not is_visible_in_tree() or not _foreground) and _transition != null:
		_transition.kill()
		_transition = null
		_apply_level(1.0 if _powered else 0.0)
	if active:
		_update_animation()


func _apply_level(value: float) -> void:
	_level = clampf(value, 0.0, 1.0)
	if _screen_material != null:
		_screen_material.set_shader_parameter("power", _level)
	for led in _led_materials:
		led.albedo_color = Color("142026").lerp(Color("9bd9e5"), _level)
		led.emission_energy_multiplier = _level * 1.15
	for backlight in _backlight_materials:
		backlight.emission_energy_multiplier = _level * BACKLIGHT_ENERGY


func _process(delta: float) -> void:
	_elapsed = fmod(_elapsed + minf(delta, 0.1), 600.0)
	_update_animation()


func _update_animation() -> void:
	_screen_material.set_shader_parameter("elapsed", _elapsed)
	for index in _notes.size():
		var phase := fmod(_elapsed * 0.42 + float(index) / 3.0, 1.0)
		var fade := smoothstep(0.0, 0.16, phase) * (1.0 - smoothstep(0.70, 1.0, phase))
		var note := _notes[index]
		note.position = Vector3(-0.19 + float(index) * 0.19 + sin(_elapsed * 0.7 + float(index)) * 0.022, 0.11 + phase * 0.25, 0.11)
		note.modulate.a = fade * 0.82
