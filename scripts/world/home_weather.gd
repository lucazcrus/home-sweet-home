class_name HomeWeather
extends Node3D
## Three authored exterior rain volumes. Instance seeds never change per frame;
## one bounded phase uniform animates each visible batch on the GPU.

const RainShader = preload("res://scripts/world/rainfall.gdshader")
const PHASE_PERIOD := 256.0
const EDGE_MARGIN := 0.08
const REGIONS := [
	{"id": "courtyard", "room": "pool", "bounds": AABB(Vector3(0.36, 0.12, 3.94), Vector3(4.96, 5.08, 4.90)), "counts": [250, 160, 64]},
	{"id": "winter", "room": "winter", "bounds": AABB(Vector3(7.03, 0.30, 4.80), Vector3(2.55, 4.50, 2.73)), "counts": [100, 80, 32]},
	{"id": "front", "room": "facade", "bounds": AABB(Vector3(0.25, 0.12, 20.55), Vector3(9.50, 5.48, 4.60)), "counts": [250, 160, 64]},
]
const PROFILES := {"detailed": 0, "balanced": 1, "quiet": 2}

var _world: HomeWorld
var _regions: Array[Dictionary] = []
var _weather := "clear"
var _quality := "detailed"
var _room := "all"
var _focused := true
var _rain_active := false
var _phase := 0.0
var _strength := 0.0
var _phase_updates := 0


func _init() -> void:
	set_process(false)


func configure(world: HomeWorld) -> bool:
	_clear_regions()
	_world = world
	if not is_instance_valid(_world):
		return false
	var mesh := _make_streak()
	for definition: Dictionary in REGIONS:
		if not _fits_source_room(definition):
			push_warning("Rain volume omitted because its authored room bounds changed: " + str(definition.id))
			continue
		_create_region(definition, mesh)
	_refresh_activity()
	return _regions.size() == REGIONS.size()


func _fits_source_room(definition: Dictionary) -> bool:
	var volume: AABB = definition.bounds
	for room: Dictionary in _world.get_rooms():
		if str(room.id) != str(definition.room):
			continue
		var bounds: Dictionary = room.bounds
		return volume.position.x >= float(bounds.x1) and volume.end.x <= float(bounds.x2) \
			and volume.position.z >= float(bounds.z1) and volume.end.z <= float(bounds.z2)
	return false


func _create_region(definition: Dictionary, mesh: ArrayMesh) -> void:
	var bounds: AABB = definition.bounds
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = int(definition.counts[0])
	batch.custom_aabb = AABB(-bounds.size * 0.5, bounds.size)
	# One upload per region at setup, not hundreds of per-instance server calls.
	batch.buffer = _make_seed_buffer(batch.instance_count, bounds.size)
	var material := ShaderMaterial.new()
	material.shader = RainShader
	material.resource_name = "Rain_" + str(definition.id)
	material.set_shader_parameter("volume_height", bounds.size.y)
	material.set_shader_parameter("phase_seconds", _phase)
	material.set_shader_parameter("amount", _strength)
	var instance := MultiMeshInstance3D.new()
	instance.name = "Rain_" + str(definition.id)
	instance.multimesh = batch
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(instance)
	# The source house uses world metres. A centred origin also helps the
	# transparent volume sort behind the real windows when seen from inside.
	instance.global_position = bounds.get_center()
	_regions.append({"id": definition.id, "room": definition.room, "counts": definition.counts,
		"node": instance, "batch": batch, "material": material})


static func _make_seed_buffer(count: int, size: Vector3) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	buffer.resize(count * 16)
	buffer.fill(0.0)
	for index in count:
		# Twelve row-major Transform3D floats, then four custom-data floats.
		# Low-discrepancy points cover the footprint even when Quiet uses only
		# the first instances. The source buffer can be tested without GPU reads.
		var sample := index + 1
		var offset := index * 16
		buffer[offset] = 1.0
		buffer[offset + 5] = 1.0
		buffer[offset + 10] = 1.0
		buffer[offset + 3] = lerpf(-size.x * 0.5 + EDGE_MARGIN, size.x * 0.5 - EDGE_MARGIN, _halton(sample, 2))
		buffer[offset + 11] = lerpf(-size.z * 0.5 + EDGE_MARGIN, size.z * 0.5 - EDGE_MARGIN, _halton(sample, 3))
		buffer[offset + 12] = fposmod(float(sample) * 0.61803398875, 1.0)
		buffer[offset + 13] = float(index % 4) * 0.25 + 0.01
		buffer[offset + 14] = fposmod(float(sample) * 0.41421356237, 1.0)
		buffer[offset + 15] = fposmod(float(sample) * 0.73205080757, 1.0)
	return buffer


static func _halton(index: int, base: int) -> float:
	var result := 0.0
	var fraction := 1.0
	while index > 0:
		fraction /= float(base)
		result += fraction * float(index % base)
		index = int(index / base)
	return result


static func _make_streak() -> ArrayMesh:
	# Two crossed, double-sided quads keep a thin streak visible from every
	# room without camera-facing transforms or one node per raindrop.
	var vertices := PackedVector3Array([
		Vector3(-0.004, -0.075, 0), Vector3(0.004, -0.075, 0), Vector3(0.004, 0.075, 0), Vector3(-0.004, 0.075, 0),
		Vector3(0, -0.075, -0.004), Vector3(0, -0.075, 0.004), Vector3(0, 0.075, 0.004), Vector3(0, 0.075, -0.004)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK,
		Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0),
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 6, 5, 4, 7, 6])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func set_weather(mode: String, immediate: bool = false) -> bool:
	if mode not in ["clear", "overcast", "rain"]:
		return false
	var changed := _weather != mode
	_weather = mode
	# Clear/Overcast stop both rendering and phase immediately. Rain can ease
	# in; changing the quality/context never restarts its shared phase.
	if mode != "rain":
		_strength = 0.0
	elif immediate:
		_strength = 1.0
	elif changed:
		_strength = 0.0
	_write_strength()
	_refresh_activity()
	return true


func set_quality(profile: String) -> bool:
	if not PROFILES.has(profile):
		return false
	_quality = profile
	_refresh_activity()
	return true


func set_app_active(active: bool) -> void:
	_focused = active
	_refresh_activity()


func set_room(id: String) -> void:
	_room = id
	_refresh_activity()


func _region_present(room: String) -> bool:
	# WorldBuilder retains the original front garden explicitly for the tall
	# living window; its generic room-context table covers the two courtyards.
	return is_instance_valid(_world) and (_world.is_room_present(room, _room) or (room == "facade" and _room == "living"))


func _refresh_activity() -> void:
	var any_visible := false
	for region: Dictionary in _regions:
		var instance: MultiMeshInstance3D = region.node
		var present := _weather == "rain" and _region_present(str(region.room))
		instance.visible = present
		(region.batch as MultiMesh).visible_instance_count = int(region.counts[PROFILES[_quality]]) if present else 0
		(region.material as ShaderMaterial).set_shader_parameter("phase_seconds", _phase)
		(region.material as ShaderMaterial).set_shader_parameter("amount", _strength)
		any_visible = any_visible or present
	_rain_active = _focused and any_visible
	set_process(_rain_active)


func _process(delta: float) -> void:
	if not _rain_active or not _focused or _weather != "rain" or not is_finite(delta) or delta <= 0.0:
		return
	var elapsed := minf(delta, 0.1)
	# Every speed is an integer quarter-cycle, so wrapping at 256 seconds is
	# position-continuous and avoids precision loss in long-running sessions.
	_phase = fposmod(_phase + elapsed, PHASE_PERIOD)
	_strength = move_toward(_strength, 1.0, elapsed / 0.6)
	for region: Dictionary in _regions:
		if not (region.node as Node3D).visible:
			continue
		var material: ShaderMaterial = region.material
		material.set_shader_parameter("phase_seconds", _phase)
		material.set_shader_parameter("amount", _strength)
	_phase_updates += 1


func _write_strength() -> void:
	for region: Dictionary in _regions:
		(region.material as ShaderMaterial).set_shader_parameter("amount", _strength)


func get_dynamic_bounds() -> Array[AABB]:
	var result: Array[AABB] = []
	if not _rain_active or _strength <= 0.0:
		return result
	for region: Dictionary in _regions:
		var instance: MultiMeshInstance3D = region.node
		if instance.is_visible_in_tree() and (region.batch as MultiMesh).visible_instance_count > 0:
			result.append(instance.global_transform * (region.batch as MultiMesh).custom_aabb)
	return result


func get_weather() -> String:
	return _weather


func get_quality() -> String:
	return _quality


func is_active() -> bool:
	return _rain_active


func get_state() -> Dictionary:
	var counts: Dictionary = {}
	var visible_drops := 0
	for region: Dictionary in _regions:
		var count := (region.batch as MultiMesh).visible_instance_count
		counts[str(region.id)] = count
		visible_drops += count
	return {"weather": _weather, "quality": _quality, "active": _rain_active, "phase": _phase,
		"strength": _strength, "phase_updates": _phase_updates, "visible_drops": visible_drops,
		"counts": counts, "batches": _regions.size(), "max_instances": 600, "max_draws_per_view": 3}


func _clear_regions() -> void:
	set_process(false)
	_rain_active = false
	for region: Dictionary in _regions:
		var instance: Node = region.node
		if is_instance_valid(instance):
			instance.free()
	_regions.clear()
