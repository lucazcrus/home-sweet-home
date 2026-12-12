class_name HomeVisibleGeometry
extends RefCounted
## Physical collision and optical occlusion differ for glazing and cutaways.
## Keep the walker solid while clicks/reflections follow the rendered geometry.


static func blocks(collider: Node3D, position: Vector3, shape_index: int = -1) -> bool:
	if collider == null or not collider.is_visible_in_tree():
		return false
	if shape_index >= 0 and collider is CollisionObject3D:
		var owner_id := (collider as CollisionObject3D).shape_find_owner(shape_index)
		var shape: Object = (collider as CollisionObject3D).shape_owner_get_owner(owner_id)
		if shape != null and bool(shape.get_meta("optical_transparent", false)):
			return false
	if collider.has_meta("visible_in_room"):
		if not bool(collider.get_meta("visible_in_room")):
			return false
		var surface := collider.get_node_or_null("Surface") as MeshInstance3D
		if surface != null:
			var material := surface.material_override as StandardMaterial3D
			if material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and material.albedo_color.a < 0.25:
				return false
			return surface.is_visible_in_tree() and surface.get_aabb().grow(0.015).has_point(surface.to_local(position))
	return true
