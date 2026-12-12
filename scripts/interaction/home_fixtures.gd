class_name HomeFixtures
extends Node3D
## Authored fixture motion with local water visuals. The existing world owns the
## asset wrappers and colliders; moving a wrapper moves both render and physics.

signal state_changed(id: String, active: bool)
signal motion_changed
signal blocked(message: String)

const MANIFEST := "res://data/primary_bath_assets.json"
const WATER_SHADER := preload("res://scripts/interaction/basin_water.gdshader")
const DEFAULT_STATES := {
	"primary-shower-door": true,
	"primary-vanity-drawer": false,
	"primary-basin-faucet": false,
}
const MOTION_MASK := 2 | 4 # Movable furniture and the actual walking capsule.
const SWEEP_PADDING := 0.012
const WATER_ID := "primary-basin-faucet"

var _world: HomeWorld
var _fixtures: Dictionary = {}
var _states: Dictionary = DEFAULT_STATES.duplicate()
var _animations: Dictionary = {}
var _targets: Array[Dictionary] = []
var _app_active := true
var _room := "all"
var _built := false
var _water: Node3D
var _stream: MeshInstance3D
var _stream_material: ShaderMaterial
var _ripples: Array[MeshInstance3D] = []
var _water_level := 0.0
var _water_phase := 0.0


func _ready() -> void:
	set_physics_process(false)


func configure(world: HomeWorld) -> bool:
	if _built:
		return world == _world
	if world == null:
		return false
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not manifest is Dictionary or not manifest.get("fixtures") is Array:
		push_error("The authored bathroom fixture definitions are missing.")
		return false
	var definitions: Array = manifest.fixtures
	if definitions.size() != DEFAULT_STATES.size():
		return false
	# Resolve the entire required set before attaching any runtime nodes.
	var resolved: Dictionary = {}
	for definition: Dictionary in definitions:
		var id := str(definition.get("id", ""))
		var asset := world.get_node_or_null(str(definition.get("asset_id", ""))) as Node3D
		if not DEFAULT_STATES.has(id) or resolved.has(id) or asset == null:
			push_error("An authored fixture asset could not be bound: " + id)
			return false
		resolved[id] = {"definition": definition, "asset": asset}
	_world = world
	for id: String in resolved:
		var item: Dictionary = resolved[id]
		var definition: Dictionary = item.definition
		var asset: Node3D = item.asset
		item["rest"] = asset.transform
		item["amount"] = 1.0 if DEFAULT_STATES[id] else 0.0
		for authored: Dictionary in manifest.assets:
			if str(authored.id) == str(definition.asset_id):
				var minimum := _vector(authored.local_bounds.min)
				item["visual_bounds"] = AABB(minimum, _vector(authored.local_bounds.max) - minimum)
				break
		item["shapes"] = []
		var body := asset.get_node_or_null("FixedCollision") as StaticBody3D
		if body != null and definition.type != "water":
			for shape: CollisionShape3D in body.get_children():
				var expanded := BoxShape3D.new()
				expanded.size = (shape.shape as BoxShape3D).size + Vector3.ONE * SWEEP_PADDING * 2.0
				item.shapes.append({"shape": shape.shape, "expanded": expanded, "local": body.transform * shape.transform})
		var anchor := asset
		if definition.type == "water":
			# Binding to the entire vanity would turn every cabinet click into a
			# faucet action. A child anchor limits it to the actual mixer bounds.
			anchor = Node3D.new()
			anchor.name = "BasinFaucetAction"
			asset.add_child(anchor)
		var bounds: Dictionary = definition.interaction_bounds
		var minimum := _vector(bounds.min)
		_targets.append({"id": id, "label": str(definition.label), "anchor": anchor,
			"bounds": AABB(minimum, _vector(bounds.max) - minimum)})
		_fixtures[id] = item
		asset.visibility_changed.connect(_sync_activity)
	_create_water()
	_built = true
	_sync_activity()
	return true


static func _vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


func get_interaction_targets() -> Array[Dictionary]:
	return _targets.duplicate()


func has_fixture(id: String) -> bool:
	return _built and _fixtures.has(id)


func is_active(id: String) -> bool:
	return has_fixture(id) and bool(_states[id])


func get_states() -> Dictionary:
	return _states.duplicate()


func get_dynamic_bounds() -> Array[AABB]:
	var bounds: Array[AABB] = []
	if not _built or not _app_active:
		return bounds
	for target: Dictionary in _targets:
		var id := str(target.id)
		if _animations.has(id) and _fixture_visible(_fixtures[id]):
			# The drawer's click volume covers its front; reflection visibility
			# must include the complete moving box and its exposed interior.
			bounds.append((_fixtures[id].asset as Node3D).global_transform * (_fixtures[id].visual_bounds as AABB))
	if _water_level > 0.0 and _fixture_visible(_fixtures[WATER_ID]):
		var definition: Dictionary = _fixtures[WATER_ID].definition
		var top := _vector(definition.stream_top)
		var bottom := _vector(definition.stream_bottom)
		var local := AABB(Vector3(bottom.x - 0.037, bottom.y - 0.001, bottom.z - 0.037), Vector3(0.074, top.y - bottom.y + 0.002, 0.074))
		bounds.append((_fixtures[WATER_ID].asset as Node3D).global_transform * local)
	return bounds


func toggle(id: String) -> bool:
	if not has_fixture(id):
		return false
	var active := not bool(_states[id])
	var item: Dictionary = _fixtures[id]
	var target := 1.0 if active else 0.0
	if item.definition.type != "water" and not _path_clear(item, float(item.amount), target):
		blocked.emit("Move clear of the " + str(item.definition.label).to_lower() + " to use it.")
		return false
	_set_state(id, active, false)
	return true


func apply_states(states: Dictionary, immediate: bool = true, candidate_objects: Variant = null) -> bool:
	var request := _restore_request(states, candidate_objects)
	if request.is_empty():
		return false
	var desired: Dictionary = request.desired
	# Candidate imports evaluate future furniture boxes while excluding their
	# old physics bodies; the actual walker and other blockers remain queried.
	for id: String in desired:
		var item: Dictionary = _fixtures[id]
		if item.definition.type != "water" and not _path_clear(item, float(item.amount), 1.0 if desired[id] else 0.0, request.candidates):
			if candidate_objects != null:
				blocked.emit("Fixture/furniture clearance: this layout would obstruct the " + str(item.definition.label).to_lower() + ".")
			else:
				blocked.emit("Move clear of the " + str(item.definition.label).to_lower() + " to restore this state.")
			return false
	for id: String in desired:
		_set_state(id, desired[id], immediate)
	return true


func can_apply_layout_states(states: Dictionary, object_states: Array) -> bool:
	var request := _restore_request(states, object_states)
	if request.is_empty():
		return false
	for id: String in request.desired:
		var item: Dictionary = _fixtures[id]
		if item.definition.type != "water" and not _path_clear(item, float(item.amount), 1.0 if request.desired[id] else 0.0, request.candidates):
			return false
	return true


func _restore_request(states: Dictionary, candidate_objects: Variant) -> Dictionary:
	if not _built:
		return {}
	for id: Variant in states:
		if not id is String or not DEFAULT_STATES.has(id) or not states[id] is bool:
			return {}
	var desired := DEFAULT_STATES.duplicate()
	desired.merge(states, true)
	var candidates: Dictionary = {}
	if candidate_objects != null:
		if not candidate_objects is Array:
			return {}
		candidates = _candidate_furniture(candidate_objects)
		if candidates.is_empty():
			return {}
	return {"desired": desired, "candidates": candidates}


func _candidate_furniture(states: Array) -> Dictionary:
	var objects: Dictionary = _world.get_objects()
	var by_id: Dictionary = {}
	for value: Variant in states:
		if not value is Dictionary:
			return {}
		var id: Variant = value.get("id")
		var position: Variant = value.get("position")
		if not id is String or not objects.has(id) or by_id.has(id) or not position is Array or position.size() != 3:
			return {}
		for coordinate: Variant in position:
			if not _finite_number(coordinate):
				return {}
		if value.has("rotation_y") and not _finite_number(value.rotation_y):
			return {}
		by_id[id] = value
	var boxes: Array[Dictionary] = []
	var excluded: Array[RID] = []
	for id: String in objects:
		var object: HomeObject = objects[id]
		excluded.append(object.get_rid())
		if object.collision_layer & 2 == 0:
			continue
		var pose := object.transform
		if by_id.has(id):
			var state: Dictionary = by_id[id]
			pose.origin = _vector(state.position)
			var angles := object.rotation
			angles.y = float(state.get("rotation_y", angles.y))
			pose.basis = Basis.from_euler(angles, object.rotation_order) * Basis.from_scale(object.scale)
		var parent := object.get_parent() as Node3D
		if parent != null:
			pose = parent.global_transform * pose
		for shape: CollisionShape3D in object.collision_shapes:
			if shape.disabled:
				continue
			if not shape.shape is BoxShape3D:
				# Do not silently accept a future unsupported furniture primitive.
				return {}
			var size: Vector3 = (shape.shape as BoxShape3D).size
			var local := object.global_transform.affine_inverse() * shape.global_transform
			var transform := pose * local
			boxes.append({"transform": transform, "size": size, "bounds": transform * AABB(-size * 0.5, size)})
	return {"boxes": boxes, "exclude": excluded}


static func _finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _set_state(id: String, active: bool, immediate: bool) -> void:
	var changed: bool = _states[id] != active
	_states[id] = active
	var item: Dictionary = _fixtures[id]
	var target := 1.0 if active else 0.0
	if item.definition.type == "water":
		if immediate:
			_water_level = target
			_apply_water()
			motion_changed.emit()
	elif immediate:
		_animations.erase(id)
		item.amount = target
		(item.asset as Node3D).transform = _pose(item, target)
		motion_changed.emit()
	elif absf(float(item.amount) - target) > 0.00001:
		# Reversing a moving fixture starts from its actual current position.
		_animations[id] = {"from": float(item.amount), "to": target, "elapsed": 0.0, "warned": false, "retry": 0.0}
	else:
		_animations.erase(id)
	if changed:
		state_changed.emit(id, active)
	_sync_activity()


func set_app_active(active: bool) -> void:
	if active == _app_active:
		return
	_app_active = active
	_sync_activity()


func set_room(room: String) -> void:
	if room == _room:
		return
	_room = room
	_sync_activity()


func _fixture_visible(item: Dictionary) -> bool:
	return (item.asset as Node3D).is_visible_in_tree() and _room in ["all", str(item.definition.room)]


func _sync_activity() -> void:
	if not _built:
		return
	var animate := false
	if _app_active:
		for id: String in _animations:
			if _fixture_visible(_fixtures[id]):
				animate = true
		var show_water := _fixture_visible(_fixtures[WATER_ID])
		animate = animate or (show_water and (bool(_states[WATER_ID]) or _water_level > 0.0))
	# The surface keeps its last pose when the application loses focus; no TIME
	# shader or particles continue to advance while process callbacks are stopped.
	_water.visible = _fixture_visible(_fixtures[WATER_ID]) and _water_level > 0.0001
	set_physics_process(animate)


func _physics_process(delta: float) -> void:
	if not _built or not _app_active or not is_finite(delta) or delta <= 0.0:
		return
	var moved := false
	for id: String in _animations.keys():
		var item: Dictionary = _fixtures[id]
		if not _fixture_visible(item):
			continue
		var animation: Dictionary = _animations[id]
		if float(animation.retry) > 0.0:
			animation.retry = maxf(0.0, float(animation.retry) - delta)
			continue
		var elapsed := float(animation.elapsed) + delta
		var progress := minf(1.0, elapsed / float(item.definition.duration))
		var eased := 0.5 - 0.5 * cos(PI * progress)
		var candidate := lerpf(float(animation.from), float(animation.to), eased)
		if not _path_clear(item, float(item.amount), candidate):
			if not bool(animation.warned):
				blocked.emit("Move clear of the " + str(item.definition.label).to_lower() + " to let it continue.")
				animation.warned = true
			animation.retry = 0.12
			continue
		animation.elapsed = elapsed
		animation.warned = false
		item.amount = candidate
		(item.asset as Node3D).transform = _pose(item, candidate)
		moved = true
		if progress >= 1.0:
			_animations.erase(id)
	if _fixture_visible(_fixtures[WATER_ID]):
		var desired := 1.0 if _states[WATER_ID] else 0.0
		var previous := _water_level
		_water_level = move_toward(_water_level, desired, delta * 5.0)
		if _water_level > 0.0:
			_water_phase = fposmod(_water_phase + delta, 32.0)
		# Continuous stream motion is exposed through get_dynamic_bounds(); the
		# event signal only invalidates mirrors for finite changes and fades.
		moved = moved or not is_equal_approx(previous, _water_level)
		_apply_water()
	if moved:
		motion_changed.emit()
	_sync_activity()


func _pose(item: Dictionary, amount: float) -> Transform3D:
	var rest: Transform3D = item.rest
	var definition: Dictionary = item.definition
	if definition.type == "hinge":
		var pivot := _vector(definition.pivot)
		var rotation := Basis(Vector3.UP, deg_to_rad(float(definition.closed_yaw_degrees)) * (1.0 - amount))
		return Transform3D(rotation, pivot - rotation * pivot) * rest
	if definition.type == "slide":
		rest.origin += _vector(definition.offset) * amount
	return rest


func _path_clear(item: Dictionary, from: float, to: float, candidates: Dictionary = {}) -> bool:
	if is_equal_approx(from, to) and candidates.is_empty():
		return true
	# A 2-degree hinge step moves the far edge by less than 21 mm; a 12 mm
	# expanded box covers both halves between samples. Slide steps are <=15 mm.
	var span := absf(to - from)
	var steps := maxi(1, ceili(span * (45.0 if item.definition.type == "hinge" else 20.0)))
	var parent := (item.asset as Node3D).get_parent() as Node3D
	var parent_transform := parent.global_transform if parent != null else Transform3D.IDENTITY
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = MOTION_MASK
	query.collide_with_areas = false
	if not candidates.is_empty():
		query.exclude = candidates.exclude
	var space := _world.get_world_3d().direct_space_state
	# Candidate layouts include both endpoints. Even an unchanged open drawer
	# must reject incoming furniture that would occupy its current/target pose.
	for step in range(0 if not candidates.is_empty() else 1, steps + 1):
		var pose := parent_transform * _pose(item, lerpf(from, to, float(step) / steps))
		for part: Dictionary in item.shapes:
			query.shape = part.expanded
			query.transform = pose * (part.local as Transform3D)
			if not space.intersect_shape(query, 1).is_empty():
				return false
			if not candidates.is_empty():
				var size: Vector3 = (part.expanded as BoxShape3D).size
				var bounds: AABB = query.transform * AABB(-size * 0.5, size)
				for candidate: Dictionary in candidates.boxes:
					if bounds.grow(0.00001).intersects(candidate.bounds) and _boxes_overlap(query.transform, size, candidate.transform, candidate.size):
						return false
	return true


static func _boxes_overlap(a: Transform3D, a_size: Vector3, b: Transform3D, b_size: Vector3) -> bool:
	# Separating-axis test for transformed box components. Face normals plus
	# edge cross products cover rotations and nonuniformly scaled child boxes;
	# no physics body is moved or created to evaluate a candidate layout.
	var ae: Array[Vector3] = [a.basis.x * a_size.x * 0.5, a.basis.y * a_size.y * 0.5, a.basis.z * a_size.z * 0.5]
	var be: Array[Vector3] = [b.basis.x * b_size.x * 0.5, b.basis.y * b_size.y * 0.5, b.basis.z * b_size.z * 0.5]
	var axes: Array[Vector3] = [ae[1].cross(ae[2]), ae[2].cross(ae[0]), ae[0].cross(ae[1]), be[1].cross(be[2]), be[2].cross(be[0]), be[0].cross(be[1])]
	for left in ae:
		for right in be:
			axes.append(left.cross(right))
	var offset := b.origin - a.origin
	for axis in axes:
		if axis.length_squared() < 1e-16:
			continue
		axis = axis.normalized()
		var radius_a := absf(axis.dot(ae[0])) + absf(axis.dot(ae[1])) + absf(axis.dot(ae[2]))
		var radius_b := absf(axis.dot(be[0])) + absf(axis.dot(be[1])) + absf(axis.dot(be[2]))
		if absf(axis.dot(offset)) > radius_a + radius_b + 0.000001:
			return false
	return true


func _create_water() -> void:
	var asset: Node3D = _fixtures[WATER_ID].asset
	_water = Node3D.new()
	_water.name = "BasinWater"
	asset.add_child(_water)
	_stream = MeshInstance3D.new()
	_stream.name = "BoundedFaucetStream"
	var cylinder := CylinderMesh.new()
	cylinder.height = 1.0
	cylinder.top_radius = 0.006
	cylinder.bottom_radius = 0.009
	cylinder.radial_segments = 12
	cylinder.rings = 6
	_stream.mesh = cylinder
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stream_material = ShaderMaterial.new()
	_stream_material.shader = WATER_SHADER
	_stream.material_override = _stream_material
	_water.add_child(_stream)
	for index in 2:
		var ripple := MeshInstance3D.new()
		ripple.name = "BasinRipple%d" % index
		ripple.mesh = _ripple_mesh()
		ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = WATER_SHADER
		material.set_shader_parameter("ripple", true)
		ripple.material_override = material
		_water.add_child(ripple)
		_ripples.append(ripple)
	_apply_water()


static func _ripple_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in 24:
		var a := float(segment) * TAU / 24.0
		var b := float(segment + 1) * TAU / 24.0
		var p0 := Vector3(cos(a), 0.0, sin(a))
		var p1 := Vector3(cos(b), 0.0, sin(b))
		for point in [p0 * 0.82, p1 * 0.82, p0, p0, p1 * 0.82, p1]:
			surface.set_normal(Vector3.UP)
			surface.set_uv(Vector2(point.x, point.z) * 0.5 + Vector2.ONE * 0.5)
			surface.add_vertex(point)
	return surface.commit()


func _apply_water() -> void:
	var definition: Dictionary = _fixtures[WATER_ID].definition
	var top := _vector(definition.stream_top)
	var bottom := _vector(definition.stream_bottom)
	var height := (top.y - bottom.y) * _water_level
	_stream.position = top - Vector3(0.0, height * 0.5, 0.0)
	_stream.scale.y = maxf(0.001, height)
	_stream_material.set_shader_parameter("phase", _water_phase)
	_stream_material.set_shader_parameter("amount", _water_level)
	for index in _ripples.size():
		var ripple := _ripples[index]
		var progress := fposmod(_water_phase * 1.4 + float(index) * 0.5, 1.0)
		var radius := lerpf(0.010, 0.025, progress)
		ripple.position = bottom + Vector3(0.0, 0.0005 + index * 0.0001, 0.0)
		ripple.scale = Vector3(radius, 1.0, radius)
		var material := ripple.material_override as ShaderMaterial
		material.set_shader_parameter("phase", _water_phase)
		material.set_shader_parameter("amount", _water_level * (1.0 - progress))
	_water.visible = _water_level > 0.0001 and _fixture_visible(_fixtures[WATER_ID])
