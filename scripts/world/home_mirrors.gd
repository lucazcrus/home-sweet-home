class_name HomeMirrors
extends Node3D
## One shared reflection buffer, only for the useful mirror in front of the viewer.
## The camera stays behind the mirror and clips at its plane. No recursive views,
## GPU readbacks, scene copies, or permanently rendering per-mirror viewports.

const MirrorShader = preload("res://scripts/world/planar_mirror.gdshader")
const Visibility = preload("res://scripts/world/visible_geometry.gd")
const MIRROR_LAYER := 1 << 19
const MAX_EDGE := 640
const UPDATE_INTERVAL := 1.0 / 15.0
const MAX_DISTANCE := 8.0

var _world: Node3D
var _viewer: Camera3D
var _source_environment: Environment
var _viewport: SubViewport
var _camera: Camera3D
var _environment: Environment
var _mirrors: Array[Dictionary] = []
var _active := -1
var _clock := 0.0
var _refresh_remaining := 0.0
var _last_transform := Transform3D.IDENTITY
var _last_projection := Projection()
var _focused := true
var _dirty := true
var _render_requests := 0
var _max_edge := MAX_EDGE
var _update_interval := UPDATE_INTERVAL
var _dynamic_bounds_provider: Callable


func configure(world: Node3D, viewer: Camera3D, environment: Environment) -> void:
	_world = world
	_viewer = viewer
	_source_environment = environment
	var definitions: Array[Dictionary] = world.get_mirror_definitions()
	var assets: Dictionary = {}
	for node: Node in world.find_children("*", "Node3D", true, false):
		if not node.scene_file_path.is_empty():
			assets[node.scene_file_path] = node
	for definition: Dictionary in definitions:
		var asset: Node3D = assets.get(world.resolve_static_asset_path(str(definition.asset)))
		if asset == null:
			continue
		var surfaces: Array[Dictionary] = []
		for mesh: MeshInstance3D in asset.find_children("*", "MeshInstance3D", true, false):
			# Legacy batches can share one material name across unrelated meshes.
			# An explicit face selector binds the retained oval without changing
			# its authored vertices or turning a vase/leaf into a mirror.
			if definition.has("mesh_name") and str(mesh.name) != str(definition.mesh_name):
				continue
			for index in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(index)
				if material == null or material.resource_name != str(definition.material):
					continue
				# Authors give each face its own material/mesh, keeping the frame
				# visible in the reflection and excluding only the optical face.
				if mesh.mesh.get_surface_count() != 1:
					push_warning("A mirror face needs a dedicated mesh: " + str(definition.id))
					continue
				surfaces.append({"mesh": mesh, "surface": index, "original": material, "layers": mesh.layers})
				mesh.layers = MIRROR_LAYER
		if surfaces.is_empty():
			continue
		var item := definition.duplicate(true)
		item.center = _vector(definition.center)
		item.normal = _vector(definition.normal).normalized()
		item.up = _vector(definition.get("up", [0, 1, 0])).normalized()
		item.size = Vector2(definition.size[0], definition.size[1])
		item.surfaces = surfaces
		_mirrors.append(item)
	if _mirrors.is_empty():
		set_process(false)
		return
	_viewport = SubViewport.new()
	_viewport.name = "SharedMirrorBuffer"
	_viewport.size = Vector2i(MAX_EDGE, MAX_EDGE)
	_viewport.world_3d = world.get_world_3d()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.gui_disable_input = true
	_viewport.audio_listener_enable_3d = false
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.mesh_lod_threshold = 2.0
	_viewport.use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.name = "MirrorCamera"
	_camera.cull_mask = ((1 << 20) - 1) & ~MIRROR_LAYER
	_viewport.add_child(_camera)
	_camera.current = true
	_environment = environment.duplicate()
	# Store linear scene light, letting the main camera apply exposure/tone once.
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_environment.tonemap_exposure = 1.0
	_environment.ssao_enabled = false
	_environment.ssil_enabled = false
	_environment.ssr_enabled = false
	_environment.glow_enabled = false
	_camera.environment = _environment
	for item: Dictionary in _mirrors:
		var material := ShaderMaterial.new()
		material.shader = MirrorShader
		material.resource_name = "Reflection_" + str(item.id)
		material.set_shader_parameter("reflection_image", _viewport.get_texture())
		material.set_shader_parameter("linear_texture", _viewport.use_hdr_2d)
		material.set_shader_parameter("plane_center", item.center)
		material.set_shader_parameter("plane_up", item.up)
		material.set_shader_parameter("plane_right", (item.up as Vector3).cross(-(item.normal as Vector3)))
		material.set_shader_parameter("plane_size", item.size)
		item.material = material
	request_refresh()
	# Headless suites exercise the geometry/scheduling methods explicitly. They
	# cannot pretend to render the image or infer Mac performance.
	set_process(DisplayServer.get_name() != "headless")


static func _vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


func request_refresh() -> void:
	_dirty = true
	# Cover the existing 0.8-second lighting transition and shorter device fades.
	_refresh_remaining = 1.0


func set_app_active(active: bool) -> void:
	_focused = active
	if active:
		request_refresh()
	elif _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func get_active_id() -> String:
	return str(_mirrors[_active].id) if _active >= 0 else ""


func set_dynamic_bounds_provider(provider: Callable) -> void:
	_dynamic_bounds_provider = provider


func _has_reflected_motion() -> bool:
	# Called only for an active mirror at its profile's refresh rate. Effects
	# outside the reflected frustum must not keep a settled reflection rendering.
	if not _dynamic_bounds_provider.is_valid() or _camera == null:
		return false
	var planes := _camera.get_frustum()
	var bounds: Array[AABB] = _dynamic_bounds_provider.call()
	for box: AABB in bounds:
		var intersects := true
		for plane: Plane in planes:
			# Normals face out of Godot's frustum. The nearest support vertex being
			# outside proves the entire AABB is outside this plane.
			var nearest := box.position
			for axis in 3:
				if plane.normal[axis] < 0.0:
					nearest[axis] += box.size[axis]
			if plane.is_point_over(nearest):
				intersects = false
				break
		if intersects:
			return true
	return false


func set_quality_budget(edge: int, refresh_hz: float) -> void:
	# Every profile retains the same single buffer and event-driven scheduling.
	# An invalid preference must never request an unbounded texture or update rate.
	_max_edge = clampi(edge, 160, MAX_EDGE)
	_update_interval = 1.0 / clampf(refresh_hz if is_finite(refresh_hz) else 15.0, 1.0, 15.0)
	_clock = 0.0
	request_refresh()


func _process(delta: float) -> void:
	if _viewport == null or not _focused:
		return
	_refresh_remaining = maxf(0.0, _refresh_remaining - delta)
	_clock += delta
	if _clock < _update_interval:
		return
	_clock = fmod(_clock, _update_interval)
	var best := -1
	var largest := 900.0
	if _viewer.projection != Camera3D.PROJECTION_ORTHOGONAL:
		for index in _mirrors.size():
			var score := _candidate_score(_mirrors[index])
			if score > largest:
				largest = score
				best = index
	var changed := best != _active
	if changed:
		_deactivate()
		_active = best
	if _active < 0:
		return
	var projection := _viewer.get_camera_projection()
	var moved := not _last_transform.is_equal_approx(_viewer.global_transform) or not (_last_projection.x.is_equal_approx(projection.x) and _last_projection.y.is_equal_approx(projection.y) and _last_projection.z.is_equal_approx(projection.z) and _last_projection.w.is_equal_approx(projection.w))
	if not changed and not moved and not _dirty and _refresh_remaining <= 0.0 and not _has_reflected_motion():
		return
	var item: Dictionary = _mirrors[_active]
	_update_camera(item)
	for surface: Dictionary in item.surfaces:
		(surface.mesh as MeshInstance3D).set_surface_override_material(int(surface.surface), item.material)
	_environment.ambient_light_color = _source_environment.ambient_light_color
	_environment.ambient_light_energy = _source_environment.ambient_light_energy
	_environment.background_color = _source_environment.background_color
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_render_requests += 1
	_last_transform = _viewer.global_transform
	_last_projection = projection
	_dirty = false


func _deactivate() -> void:
	if _active >= 0:
		for surface: Dictionary in _mirrors[_active].surfaces:
			(surface.mesh as MeshInstance3D).set_surface_override_material(int(surface.surface), surface.original)
	_active = -1
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _candidate_score(item: Dictionary) -> float:
	var surface: MeshInstance3D = item.surfaces[0].mesh
	if not surface.is_visible_in_tree() or not _world.is_room_present(str(item.room)):
		return 0.0
	var center: Vector3 = item.center
	var normal: Vector3 = item.normal
	var eye := _viewer.global_position
	var distance := (eye - center).dot(normal)
	if distance < 0.08 or eye.distance_to(center) > MAX_DISTANCE or _viewer.is_position_behind(center):
		return 0.0
	var up: Vector3 = item.up
	var right := up.cross(-normal)
	var size: Vector2 = item.size
	var rect := Rect2()
	var first := true
	for x in [-0.5, 0.5]:
		for y in [-0.5, 0.5]:
			var point: Vector3 = center + right * size.x * float(x) + up * size.y * float(y)
			if _viewer.is_position_behind(point):
				return 0.0
			var pixel := _viewer.unproject_position(point)
			rect = Rect2(pixel, Vector2.ZERO) if first else rect.expand(pixel)
			first = false
	var area := rect.intersection(_viewer.get_viewport().get_visible_rect()).get_area()
	if area <= 900.0:
		return 0.0
	# Avoid refreshing a mirror behind another room's wall. End just before its
	# plane, accepting its own thin backing collider at the target only.
	var space := _world.get_world_3d().direct_space_state
	for offset in [0.0, -0.28, 0.28]:
		var target: Vector3 = center + right * size.x * float(offset)
		var query := PhysicsRayQueryParameters3D.create(eye, target + normal * 0.005, 1 | 2)
		for pass_index in range(12):
			var hit := space.intersect_ray(query)
			if hit.is_empty() or (hit.position as Vector3).distance_to(target) < 0.06:
				return area
			var collider := hit.collider as Node3D
			if Visibility.blocks(collider, hit.position, int(hit.shape)):
				break
			var excluded := query.exclude
			excluded.append(hit.rid)
			query.exclude = excluded
	return 0.0


func _update_camera(item: Dictionary) -> void:
	var center: Vector3 = item.center
	var normal: Vector3 = item.normal
	var up: Vector3 = item.up
	var size: Vector2 = item.size
	var distance := (_viewer.global_position - center).dot(normal)
	var eye := _viewer.global_position - 2.0 * distance * normal
	var right := up.cross(-normal).normalized()
	_camera.global_transform = Transform3D(Basis(right, up, -normal), eye)
	var aspect := size.x / size.y
	_viewport.size = Vector2i(_max_edge, maxi(2, roundi(_max_edge / aspect))) if aspect >= 1.0 else Vector2i(maxi(2, roundi(_max_edge * aspect)), _max_edge)
	# Off-axis projection: the near rectangle exactly spans the mirror, rather
	# than using the viewer's FOV and stretching a conventional camera image.
	# Camera3D's frustum size is its vertical span (Godot projection.cpp).
	var near := distance + 0.012
	var scale := near / distance
	var offset := Vector2((center - eye).dot(right), (center - eye).dot(up)) * scale
	# Integer viewport aspect is used by the engine; center a <1px border so
	# the physical mirror's metric height and width retain their proportions.
	var viewport_aspect := float(_viewport.size.x) / float(_viewport.size.y)
	_camera.set_frustum(size.y * scale, offset, near, maxf(near + 1.0, 40.0))
	(item.material as ShaderMaterial).set_shader_parameter("image_scale", Vector2(aspect / viewport_aspect, 1.0))
