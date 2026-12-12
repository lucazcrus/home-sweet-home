extends SceneTree
## The retained oval is a real bounded reflection, while its legacy materials,
## silhouette, other meshes and stable lamp identity remain unchanged.

const CONTEXT := "res://assets/bathrooms/closet-master-context.glb"
var _checks := 0
var _failures := 0
var _app: Node3D


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func():
		printerr("FAIL: vanity mirror validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/closet_assets.json"))
	var source_hash := str(manifest.replaced_static[0].geometry.sha256)
	_check(FileAccess.get_sha256(CONTEXT) == source_hash, "Adding a reflection definition leaves the existing bedroom GLB unchanged")
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await physics_frame
	await physics_frame
	_check(_app._world_ready, "The production house builds with the retained oval reflection")
	_app.camera_rig.set_process(false)
	_app.camera_rig.set_physics_process(false)
	var mirrors: HomeMirrors = _app._mirrors
	var item := _find_mirror(mirrors, "master-vanity-mirror")
	_check(not item.is_empty(), "The existing bedroom oval is bound to the mirror system")
	if item.is_empty():
		_finish()
		return
	_check(item.surfaces.size() == 1 and str(item.surfaces[0].mesh.name) == "Surface_5", "The explicit mesh selector binds only the original optical face")
	_check(mirrors.find_children("*", "SubViewport", true, false).size() == 1 and mirrors.find_children("*", "Camera3D", true, false).size() == 1, "The bedroom reuses one shared reflection viewport and camera")
	var face: MeshInstance3D = item.surfaces[0].mesh
	var geometry := face.mesh
	var original := geometry.surface_get_material(0) as StandardMaterial3D
	_check(original != null and original.resource_name == "LegacyPBR" and original.metallic > .95, "The imported fallback remains the original metallic finish")
	_test_oval(face)
	var context := face.get_parent()
	var preserved: Array[Dictionary] = []
	for candidate: Node in context.get_children():
		if not candidate is MeshInstance3D or candidate == face:
			continue
		var mesh := candidate as MeshInstance3D
		preserved.append({"mesh": mesh, "material": mesh.get_active_material(0), "layers": mesh.layers})
	_check(preserved.size() == 5, "All five neighboring vanity, plant, shelf and lamp meshes remain present")
	var duplicate_names := 0
	for entry: Dictionary in preserved:
		if (entry.material as Material).resource_name == "LegacyPBR":
			duplicate_names += 1
		_check((int(entry.layers) & HomeMirrors.MIRROR_LAYER) == 0 and entry.material is StandardMaterial3D, "A neighboring mesh sharing the legacy batch keeps its original rendering: " + str(entry.mesh.name))
	_check(duplicate_names == 2, "Both unrelated vase and foliage materials share the optical face's legacy name")
	_app._set_room("master")
	_app._set_walls("full")
	_app._set_roof(true)
	var viewer: Camera3D = _app.camera_rig.get_camera()
	viewer.projection = Camera3D.PROJECTION_PERSPECTIVE
	viewer.global_position = Vector3(5.75, 1.65, 2.25)
	viewer.look_at(item.center)
	await physics_frame
	mirrors.request_refresh()
	mirrors._process(0.1)
	_check(mirrors.get_active_id() == "master-vanity-mirror", "Looking at the real vanity from inside the bedroom activates its reflection")
	_check(face.get_active_material(0) is ShaderMaterial and face.mesh == geometry, "The optical face receives a reflection without replacing its oval geometry")
	_check(geometry.surface_get_material(0) == original, "Runtime reflection never mutates the imported source material")
	_check((mirrors._camera.cull_mask & face.layers) == 0, "The retained oval is excluded from reflected views, preventing recursion")
	var unchanged := true
	for entry: Dictionary in preserved:
		unchanged = unchanged and entry.mesh.get_active_material(0) == entry.material and entry.mesh.layers == entry.layers
	_check(unchanged, "Activating the oval does not alter the neighboring vase, foliage, wood or lamp materials")
	_check(_app._lighting.has_light("master-vanity-mirror"), "The existing vanity light keeps its stable saved identity")
	_app._lighting.set_light_power("master-vanity-mirror", true, true)
	mirrors._process(0.1)
	_check(_app._lighting.is_light_on("master-vanity-mirror"), "The oval reflection remains compatible with switching its original lamp on")
	_app._lighting.set_light_power("master-vanity-mirror", false, true)
	_check(not _app._lighting.is_light_on("master-vanity-mirror"), "Switching the original lamp off still works independently of the reflection")
	_app._set_room("living")
	mirrors._process(0.1)
	_check(mirrors.get_active_id().is_empty() and face.get_active_material(0) == item.surfaces[0].original, "Leaving the bedroom stops the reflection and restores its inactive finish")
	_app.queue_free()
	await process_frame
	_finish()


func _test_oval(face: MeshInstance3D) -> void:
	var arrays := face.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	_check(indices.size() == 48 * 3, "The oval still uses its original 48 triangles")
	var inside_ellipse := true
	var projected_area := 0.0
	for vertex: Vector3 in vertices:
		var position := face.global_transform * vertex
		var ellipse_radius := pow((position.y - 1.6) / .8, 2) + pow((position.z - 2.01) / .27, 2)
		inside_ellipse = inside_ellipse and absf(position.x - 6.685) < .0002 and ellipse_radius <= 1.001
	for index in range(0, indices.size(), 3):
		var a := face.global_transform * vertices[indices[index]]
		var b := face.global_transform * vertices[indices[index + 1]]
		var c := face.global_transform * vertices[indices[index + 2]]
		projected_area += absf((b - a).cross(c - a).x) * .5
	_check(inside_ellipse, "Every imported vertex remains on the authored plane and inside its physical ellipse")
	_check(projected_area / (.54 * 1.6) > .77 and projected_area / (.54 * 1.6) < .80, "The reflection keeps the curved silhouette rather than filling its rectangular bounding box")


func _find_mirror(mirrors: HomeMirrors, id: String) -> Dictionary:
	for item: Dictionary in mirrors._mirrors:
		if str(item.id) == id:
			return item
	return {}


func _finish() -> void:
	print("Vanity mirror: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
