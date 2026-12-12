class_name HomeSceneInteractions
extends Node
## Non-blocking interaction volumes. Real, visible geometry occludes actions.

const LAYER := 16
const Curtains = preload("res://scripts/living/living_curtains.gd")
var _world: Node3D
var _areas: Array[Area3D] = []
var _owners: Dictionary = {}
var _curtain_shapes: Array[CollisionShape3D] = []


func configure(world: Node3D, lights: Node3D, media: Node3D) -> void:
	_world = world
	for entry: Dictionary in lights.get_light_targets():
		_register(entry, "light")
	for entry: Dictionary in media.get_interaction_targets():
		_register(entry, "media")
	for side in [-1.0, 1.0]:
		var area := _register({"id": "living-curtain", "label": "Curtain", "anchor": world._curtains,
			"bounds": AABB(Vector3.ZERO, Vector3.ONE)}, "curtain")
		var shape := area.get_child(0) as CollisionShape3D
		shape.set_meta("side", side)
		_curtain_shapes.append(shape)
	world.curtain_pose_changed.connect(_update_curtain_bounds)
	_update_curtain_bounds(world._curtains.get_display_open_amount())


func _register(entry: Dictionary, kind: String) -> Area3D:
	var anchor: Node3D = entry.anchor
	var bounds: AABB = entry.bounds
	var area := Area3D.new()
	area.name = ("Action_" + str(entry.id)).validate_node_name()
	area.collision_layer = LAYER
	area.collision_mask = 0
	area.monitoring = false
	area.input_ray_pickable = false
	area.set_meta("home_action", {"id": str(entry.id), "kind": kind, "label": str(entry.get("label", entry.id))})
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bounds.size.max(Vector3.ONE * 0.035)
	shape.shape = box
	shape.position = bounds.get_center()
	area.add_child(shape)
	anchor.add_child(area)
	_areas.append(area)
	if anchor != _world:
		_owners[anchor.get_instance_id()] = area.get_meta("home_action")
	return area


func _update_curtain_bounds(amount: float) -> void:
	var width := lerpf(Curtains.HALF_WIDTH, Curtains.STACK_WIDTH, amount)
	for shape in _curtain_shapes:
		(shape.shape as BoxShape3D).size = Vector3(width, Curtains.DROP, 0.15)
		shape.position = Vector3(float(shape.get_meta("side")) * (Curtains.HALF_WIDTH - width * 0.5), -Curtains.DROP * 0.5, 0.01)


func pick(camera: Camera3D, point: Vector2) -> Dictionary:
	if _world == null:
		return {}
	var origin := camera.project_ray_origin(point)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(point) * 200.0, 1 | 2 | 8 | LAYER)
	query.collide_with_areas = true
	var excluded: Array[RID] = []
	for attempt in 512:
		query.exclude = excluded
		var hit := _world.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return {}
		var collider := hit.collider as Node3D
		if collider == null:
			return {}
		if not _visible_blocker(collider, hit.position):
			excluded.append(hit.rid)
			continue
		if collider.has_meta("home_action"):
			return collider.get_meta("home_action")
		var owner: Node = collider
		while owner != null and owner != _world:
			if _owners.has(owner.get_instance_id()):
				return _owners[owner.get_instance_id()]
			owner = owner.get_parent()
		# A visible wall or another piece of furniture blocks a device behind it.
		return {}
	return {}


func _visible_blocker(collider: Node3D, position: Vector3) -> bool:
	if not collider.is_visible_in_tree():
		return false
	if collider.has_meta("visible_in_room"):
		if not bool(collider.get_meta("visible_in_room")):
			return false
		var surface := collider.get_node_or_null("Surface") as MeshInstance3D
		if surface != null:
			var material := surface.material_override as StandardMaterial3D
			if material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and material.albedo_color.a < 0.25:
				return false
			# A visually lowered wall retains its full physical envelope for walking.
			# Its hidden upper section must not occlude clicks in an overview.
			return surface.is_visible_in_tree() and surface.get_aabb().grow(0.015).has_point(surface.to_local(position))
	return true


func _exit_tree() -> void:
	for area in _areas:
		if is_instance_valid(area):
			area.queue_free()
