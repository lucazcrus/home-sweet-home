class_name HomeWorld
extends Node3D
## Architecture in meters, a single source-data bridge and replaceable GLB assets.
## Source dimensions stay stable while individual furniture assets can evolve.

const HomeObjectScript = preload("res://scripts/objects/home_object.gd")
const SOURCE_PATH := "res://data/home_source.json"
const LIVING_ASSETS_PATH := "res://data/living_assets.json"
const LIVING_FIXED_PATH := "res://data/living_fixed_assets.json"
const ROOM_ASSET_PATHS := [
	"res://data/kitchen_assets.json",
	"res://data/private_room_assets.json",
	"res://data/outdoor_assets.json",
	"res://data/primary_bath_assets.json",
	"res://data/powder_room_assets.json",
	"res://data/closet_assets.json",
	"res://data/bathroom_context.json",
	"res://data/bathroom_architecture.json",
]
const CurtainsScript = preload("res://scripts/living/living_curtains.gd")
const LivingMaterials = preload("res://scripts/living/living_materials.gd")
const RoomMaterials = preload("res://scripts/world/room_materials.gd")
const LivingArchitectureScript = preload("res://scripts/living/living_architecture.gd")
const FRONT_GLAZING_NAME := "Vidro alto frontal"
const FRONT_GARDEN_NAME := "Jardim e acesso frontal — extensão estimada por foto"
const FRONT_CONTEXT_ASSETS := ["res://assets/legacy/facade-site.glb", "res://assets/legacy/fixed-facade.glb"]
const ROOM_CONTEXTS := {"kitchen": ["pool"], "master": ["pool"], "bath": ["pool"], "office": ["winter"], "guest": ["winter"], "corridor": ["winter"]}

signal curtain_pose_changed(amount: float)

var data: Dictionary = {}
var _objects: Dictionary = {}
var _materials: Dictionary = {}
var _architecture: Array[Dictionary] = []
var _static_assets: Array[Dictionary] = []
var _active_room := "all"
var _roof_visible := false
var _walls_mode := "low"
var _office_door: Node3D
var _door_animation: AnimationPlayer
var _door_open := false
var _water: MeshInstance3D
var _curtains: HomeLivingCurtains
var _living_art: Node3D
var _living_architecture: Node3D
var _front_light_materials: Array[StandardMaterial3D] = []
var _fixed_manifest: Dictionary = {}
var _room_manifests: Array[Dictionary] = []
var _static_replacements: Dictionary = {}
var _room_light_definitions: Dictionary = {}


func build_world() -> bool:
	if not _architecture.is_empty():
		return true
	if not FileAccess.file_exists(SOURCE_PATH):
		push_error("Missing source data: " + SOURCE_PATH)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE_PATH))
	if not parsed is Dictionary or parsed.get("schema_version", 0) != 1:
		push_error("Unsupported Home source data.")
		return false
	data = parsed
	var fixed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIVING_FIXED_PATH))
	if not fixed is Dictionary or not fixed.get("assets") is Array:
		push_error("Missing reviewed fixed living assets.")
		return false
	_fixed_manifest = fixed
	if not _apply_living_assets():
		return false
	if not _apply_room_assets():
		return false
	_create_palette()
	for entry: Dictionary in data.model.objects:
		if _replaced_fixed_architecture(entry):
			continue
		if entry.get("furniture", false):
			_create_furniture(entry)
		else:
			_create_architecture(entry)
	for manifest: Dictionary in _room_manifests:
		for entry: Dictionary in manifest.get("architecture", []):
			_create_architecture(entry)
	for entry: Dictionary in data.static_assets:
		if str(entry.path).is_empty():
			continue
		var visual := _load_asset(String(entry.path))
		if visual == null:
			return false
		add_child(visual)
		_prepare_asset_materials(visual, str(entry.get("material_profile", "legacy")))
		_restore_legacy_vertex_colors(visual)
		_prepare_front_context(visual, String(entry.path))
		_prepare_retained_room_finishes(visual, String(entry.path))
		if entry.get("collision", false):
			_add_asset_collisions(visual, entry.get("collision_parts", []))
		_static_assets.append({"node": visual, "room": entry.room, "category": entry.category, "path": entry.path})
	if not _create_reviewed_fixed_assets():
		return false
	_office_door = _load_asset(String(data.office_door_asset))
	if _office_door != null:
		add_child(_office_door)
		_prepare_asset_materials(_office_door, str(data.get("office_door_material_profile", "legacy")))
		_restore_legacy_vertex_colors(_office_door)
		_add_mesh_collisions(_office_door)
		for child: Node in _office_door.find_children("*", "AnimationPlayer", true, false):
			_door_animation = child as AnimationPlayer
			break
	_curtains = CurtainsScript.new()
	_curtains.name = "LivingCurtains"
	add_child(_curtains)
	_curtains.pose_changed.connect(func(value: float): curtain_pose_changed.emit(value))
	_living_architecture = LivingArchitectureScript.new()
	_living_architecture.name = "LivingArchitecture"
	add_child(_living_architecture)
	if not _living_architecture.configure(data):
		return false
	_restore_living_art()
	_create_pool_water()
	_apply_visibility()
	return _objects.size() == data.furniture_assets.size()


func _replaced_fixed_architecture(entry: Dictionary) -> bool:
	var replacements: Array = _fixed_manifest.get("replaced_architecture", []).duplicate()
	for manifest: Dictionary in _room_manifests:
		replacements.append_array(manifest.get("replaced_architecture", []))
	for replaced: Dictionary in replacements:
		var matches := true
		for key in ["name", "group", "x", "y", "z", "sx", "sy", "sz"]:
			if entry.get(key) != replaced.get(key):
				matches = false
				break
		if matches:
			return true
	return false


func _create_reviewed_fixed_assets() -> bool:
	var fixtures: Array = _fixed_manifest.assets.duplicate()
	if _fixed_manifest.get("wall_details") is Dictionary:
		fixtures.append(_fixed_manifest.wall_details)
	for manifest: Dictionary in _room_manifests:
		fixtures.append_array(manifest.get("assets", []))
	for entry: Dictionary in fixtures:
		var visual := _load_asset(str(entry.asset))
		if visual == null:
			return false
		var fixture := Node3D.new()
		fixture.name = str(entry.id)
		add_child(fixture)
		fixture.position = Vector3(entry.position[0], entry.position[1], entry.position[2])
		fixture.rotation_degrees = Vector3(entry.rotation_degrees[0], entry.rotation_degrees[1], entry.rotation_degrees[2])
		fixture.add_child(visual)
		_prepare_asset_materials(visual, str(entry.get("material_profile", "legacy")))
		_restore_legacy_vertex_colors(visual)
		if not bool(entry.get("cast_shadows", true)):
			for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if entry.get("collision", false):
			var parts: Array = entry.get("collision_parts", [])
			_add_asset_collisions(fixture if not parts.is_empty() else visual, parts)
		_static_assets.append({"node": fixture, "room": entry.room, "category": entry.category, "path": entry.asset})
	return true


func _add_asset_collisions(parent: Node3D, parts: Array) -> void:
	if parts.is_empty():
		_add_mesh_collisions(parent)
		return
	var body := StaticBody3D.new()
	body.name = "FixedCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	for part: Dictionary in parts:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(part.size[0], part.size[1], part.size[2])
		shape.shape = box
		shape.position = Vector3(part.center[0], part.center[1], part.center[2])
		shape.quaternion = Quaternion(part.rotation[0], part.rotation[1], part.rotation[2], part.rotation[3])
		shape.set_meta("optical_transparent", bool(part.get("optical_transparent", false)))
		body.add_child(shape)


func _prepare_asset_materials(visual: Node3D, profile: String) -> void:
	if profile not in ["living_reviewed", "authored"]:
		return
	# Meshes and their imported textures are shared; only the editable finish is
	# instance-owned. Reimporting an authored room cannot erase its behavior.
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var original := mesh.get_active_material(index) as StandardMaterial3D
			if original == null:
				continue
			var material: StandardMaterial3D = original.duplicate()
			if profile == "living_reviewed":
				LivingMaterials.apply(material, "", false, true)
			else:
				RoomMaterials.apply_authored(material)
			mesh.set_surface_override_material(index, material)


func _apply_room_assets() -> bool:
	for path: String in ROOM_ASSET_PATHS:
		var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not manifest is Dictionary or manifest.get("schema_version", 0) != 1:
			push_error("The authored room manifest could not be loaded: " + path)
			return false
		_room_manifests.append(manifest)
		for entry: Dictionary in data.model.objects:
			var id := str(entry.get("id", ""))
			if not manifest.get("objects", {}).has(id):
				continue
			var asset: Dictionary = manifest.objects[id]
			data.furniture_assets[id] = asset.asset
			entry.collision_parts = asset.get("collision_parts", entry.get("collision_parts", []))
			entry.material_profile = asset.get("material_profile", "authored")
			entry.tint_materials = asset.get("tint_materials", [entry.get("material", "wood")])
		for replacement: Dictionary in manifest.get("replaced_static", []):
			_static_replacements[str(replacement.source)] = str(replacement.replacement)
			for entry: Dictionary in data.static_assets:
				if str(entry.path) != str(replacement.source):
					continue
				entry.path = str(replacement.replacement)
				for key in ["material_profile", "category", "collision", "collision_parts"]:
					if replacement.has(key):
						entry[key] = replacement[key]
		for fixture: Dictionary in manifest.get("light_fixtures", []):
			_room_light_definitions[str(fixture.id)] = fixture
		if manifest.has("office_door_asset"):
			data.office_door_asset = manifest.office_door_asset
			data.office_door_material_profile = "authored"
	return true


func resolve_static_asset_path(path: String) -> String:
	# A later detail pass may partition a previous authored residual. Follow
	# that chain once, without reviving an obsolete batch or looping on bad data.
	var seen: Dictionary = {}
	while _static_replacements.has(path) and not seen.has(path):
		seen[path] = true
		path = str(_static_replacements[path])
	return path


func get_light_definitions(originals: Array[Dictionary]) -> Array[Dictionary]:
	var definitions: Array[Dictionary] = []
	var seen: Dictionary = {}
	for original: Dictionary in originals:
		definitions.append(resolve_light_fixture(original))
		seen[str(original.id)] = true
	for id: String in _room_light_definitions:
		if not seen.has(id):
			definitions.append(resolve_light_fixture(_room_light_definitions[id]))
	return definitions


func get_mirror_definitions() -> Array[Dictionary]:
	var mirrors: Array[Dictionary] = []
	for manifest: Dictionary in _room_manifests:
		for definition: Dictionary in manifest.get("mirrors", []):
			mirrors.append(definition.duplicate(true))
	return mirrors


func resolve_light_fixture(original: Dictionary) -> Dictionary:
	# Stable saved light IDs survive a geometry replacement, including fixtures
	# whose reviewed diffuser has moved within the same original cabinetry.
	var fixture := original.duplicate(true)
	fixture.merge(_room_light_definitions.get(str(original.id), {}), true)
	if fixture.has("asset"):
		fixture.asset = resolve_static_asset_path(str(fixture.asset))
	return fixture


func _apply_living_assets() -> bool:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIVING_ASSETS_PATH))
	if not manifest is Dictionary or not manifest.get("objects") is Dictionary:
		push_error("The living-room asset manifest could not be loaded.")
		return false
	for entry: Dictionary in data.model.objects:
		var id := str(entry.get("id", ""))
		if not manifest.objects.has(id):
			continue
		var asset: Dictionary = manifest.objects[id]
		data.furniture_assets[id] = asset.asset
		entry.collision_parts = asset.collision_parts
		entry.material_profile = asset.get("material_profile", "living")
		entry.tint_materials = asset.get("tint_materials", [entry.get("material", "wood")])
	return true


func get_curtain_opening() -> float:
	return _curtains.get_open_amount() if _curtains != null else 0.72


func set_curtain_opening(value: float, immediate: bool = false) -> void:
	if _curtains != null:
		_curtains.set_open_amount(value, immediate)


func _restore_living_art() -> void:
	# These are the two existing prints from the original canvas artwork,
	# restored as a reusable vector texture inside their existing oak frames.
	_living_art = Node3D.new()
	_living_art.name = "LivingPrints"
	add_child(_living_art)
	var paper := StandardMaterial3D.new()
	paper.resource_name = "OriginalAbstractPrint"
	paper.albedo_texture = load("res://assets/living/abstract_print.svg")
	paper.roughness = 0.95
	for depth in [16.82, 18.0]:
		var print_face := MeshInstance3D.new()
		var surface := QuadMesh.new()
		surface.size = Vector2(0.615, 0.885)
		print_face.mesh = surface
		print_face.material_override = paper
		print_face.position = Vector3(9.620, 2.05, depth)
		print_face.rotation.y = -PI / 2.0
		print_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_living_art.add_child(print_face)


func get_objects() -> Dictionary:
	return _objects


func get_rooms() -> Array:
	return data.get("rooms", [])


func get_home_bounds() -> AABB:
	var model: Dictionary = data.get("model", {})
	var dimensions: Dictionary = model.get("dimensions", {"width": 10.0, "depth": 20.0})
	return AABB(Vector3(0.0, -1.3, 0.0), Vector3(float(dimensions.width), 6.5, float(dimensions.depth) + 5.0))


func set_room(id: String) -> void:
	_active_room = id if id == "all" or not _find_room(id).is_empty() else "all"
	_apply_visibility()


func set_roof_visible(value: bool) -> void:
	_roof_visible = value
	_apply_visibility()


func set_walls_mode(mode: String) -> void:
	if mode not in ["full", "low", "hidden"]:
		return
	_walls_mode = mode
	_apply_visibility()


func set_office_door_open(value: bool) -> void:
	var was_open := _door_open
	_door_open = value
	if _door_animation == null:
		return
	var animation_name := ""
	for candidate: String in _door_animation.get_animation_list():
		if candidate.ends_with("Open"):
			animation_name = candidate
			break
	if animation_name.is_empty():
		return
	var length := _door_animation.get_animation(animation_name).length
	var position := length if was_open else 0.0
	if _door_animation.assigned_animation == animation_name:
		position = _door_animation.current_animation_position
	# Changing direction must retain the current pose, even midway through a
	# click sequence. Explicit seek avoids restarting at either endpoint.
	_door_animation.play(animation_name, -1.0, 1.0 if value else -1.0, false)
	_door_animation.seek(clampf(position, 0.0, length), true)


func is_office_door_open() -> bool:
	return _door_open


func _create_palette() -> void:
	for key: String in data.colors:
		var material := StandardMaterial3D.new()
		material.resource_name = key
		material.albedo_color = Color.html(String(data.colors[key]))
		material.roughness = 0.78
		if key in ["metal", "brass"]:
			material.metallic = 0.75
			material.roughness = 0.28
		if key == "glass":
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color.a = 0.18
			material.roughness = 0.08
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if key == "light":
			material.emission_enabled = true
			material.emission = Color.html("#ffcf93")
			material.emission_energy_multiplier = 0.5
		_materials[key] = material


func _create_architecture(entry: Dictionary) -> void:
	# This mirrors the web viewer's skip list: both are replaced by detailed GLBs.
	if entry.name == "Moldura clara do pano de vidro" or String(entry.name).contains("Palmeira -"):
		return
	var body := StaticBody3D.new()
	body.name = "Architecture_%03d" % _architecture.size()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("source_name", entry.name)
	add_child(body)
	body.position = Vector3(float(entry.x), float(entry.z), float(entry.y))
	body.rotation.y = -deg_to_rad(float(entry.get("rotation", 0.0)))
	var dimensions := Vector3(float(entry.sx), float(entry.sz), float(entry.sy))
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var visual := MeshInstance3D.new()
	visual.name = "Surface"
	visual.mesh = mesh
	visual.material_override = _materials.get(entry.material, _materials.warmWhite)
	if entry.material == "glass":
		# Window panes remain solid to the walker, but transmit the direct sun.
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if entry.material == "glass" and minf(dimensions.x, dimensions.z) < 0.08:
		# One optical surface avoids compositing front/back faces into milky
		# glazing. The original full-thickness physical collider stays below.
		var pane := QuadMesh.new()
		var side_facing := dimensions.x < dimensions.z
		pane.size = Vector2(dimensions.z if side_facing else dimensions.x, dimensions.y)
		visual.mesh = pane
		visual.set_meta("pane_axis", "x" if side_facing else "z")
		if side_facing:
			visual.rotation.y = PI * 0.5
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var glass := StandardMaterial3D.new()
		glass.resource_name = "LivingClearGlazing" if String(entry.name) == FRONT_GLAZING_NAME else "HomeClearGlazing"
		glass.albedo_color = Color(0.93, 0.97, 0.96, 0.075)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		glass.roughness = 0.07
		glass.metallic_specular = 0.35
		visual.material_override = glass
	# Meter-scale detail follows world coordinates, avoiding stretched wall UVs.
	if float(entry.x) >= 6.2 and float(entry.y) >= 12.5 and float(entry.y) <= 20.3:
		var detail_key := "plaster" if entry.material in ["warmWhite", "ceilingPlaster", "plaster", "white"] else "stone" if entry.material in ["floor", "tile", "stone", "porcelain", "concrete"] else ""
		if not detail_key.is_empty():
			var detailed: StandardMaterial3D = visual.material_override.duplicate()
			LivingMaterials.apply(detailed, detail_key, true)
			visual.material_override = detailed
	else:
		visual.material_override = RoomMaterials.architecture(visual.material_override, entry)
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	collision.shape = box
	body.add_child(collision)
	var group := String(entry.group).to_lower()
	var category := "structure"
	if group.contains("parede"):
		category = "wall"
	elif group.contains("cobertura") or group.contains("forro"):
		category = "roof"
	elif group.contains("terreno") or group.contains("paisagismo"):
		category = "site"
	var shadow: MeshInstance3D
	if category in ["wall", "roof"]:
		# A cutaway is a camera aid: the hidden upper wall/roof still shades the
		# room. Otherwise every overview floods the interiors with direct sun.
		shadow = MeshInstance3D.new()
		shadow.name = "FullEnvelopeShadow"
		var envelope := BoxMesh.new()
		envelope.size = dimensions
		shadow.mesh = envelope
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		body.add_child(shadow)
	_architecture.append({
		"body": body, "visual": visual, "size": dimensions,
		"center": body.position, "category": category,
		"keep_full": entry.get("keepFullHeight", false), "source": entry,
		"shadow": shadow
	})


func _restore_legacy_vertex_colors(visual: Node3D) -> void:
	# Static migration batches retain the original linear GLTF vertex colors,
	# but import with a shared white material and the vertex-color flag off.
	# Restore source colors on instance-owned materials, before any special
	# lighting overrides. Movable furniture has its separate tinting pipeline.
	for candidate: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh := candidate as MeshInstance3D
		if mesh.mesh == null:
			continue
		for index in mesh.mesh.get_surface_count():
			if not (mesh.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_COLOR):
				continue
			var authored := mesh.get_active_material(index) as StandardMaterial3D
			if authored == null:
				continue
			var colored: StandardMaterial3D = authored.duplicate()
			colored.vertex_color_use_as_albedo = true
			colored.vertex_color_is_srgb = false
			mesh.set_surface_override_material(index, colored)


func _prepare_front_context(visual: Node3D, path: String) -> void:
	if path != "res://assets/legacy/facade-site.glb":
		return
	for candidate: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var surface := candidate as MeshInstance3D
		if surface.mesh == null or surface.mesh.get_surface_count() == 0:
			continue
		var original := surface.get_active_material(0) as StandardMaterial3D
		if original == null:
			continue
		if surface.name == "Surface_0":
			var concrete: StandardMaterial3D = original.duplicate()
			LivingMaterials.apply(concrete, "stone", true)
			concrete.roughness = 0.92
			surface.set_surface_override_material(0, concrete)
		elif surface.name == "Surface_2":
			# The existing front-path strip is part of the original house, not a
			# new fixture. It glows in the warm presets without adding shadow lights.
			var diffuser: StandardMaterial3D = original.duplicate()
			diffuser.emission_enabled = true
			diffuser.emission = Color("ffe0b7")
			diffuser.emission_energy_multiplier = 0.0
			surface.set_surface_override_material(0, diffuser)
			_front_light_materials.append(diffuser)


func _prepare_retained_room_finishes(visual: Node3D, path: String) -> void:
	# These two batches have one verified material role each. The guest-bath
	# "oak" batch also contains an ivory door and dark handle, so it deliberately
	# keeps its original finish rather than texturing unrelated pieces as wood.
	var surface_name := ""
	var finish := ""
	if path == "res://assets/legacy/fixed-officeBath.glb":
		surface_name = "Surface_2"
		finish = "oak"
	elif path == "res://assets/legacy/fixed-corridor.glb":
		surface_name = "Surface_1"
		finish = "plaster"
	if finish.is_empty():
		return
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if str(mesh.name) != surface_name:
			continue
		for index in mesh.mesh.get_surface_count():
			var original := mesh.get_active_material(index) as StandardMaterial3D
			if original != null:
				var material: StandardMaterial3D = original.duplicate()
				LivingMaterials.apply(material, finish, true)
				mesh.set_surface_override_material(index, material)


func set_lighting_preset(preset: String) -> void:
	var energy := 0.42 if preset == "night" else 0.22 if preset == "evening" else 0.0
	for material in _front_light_materials:
		material.emission_energy_multiplier = energy


func _create_furniture(entry: Dictionary) -> void:
	var object_id := String(entry.id)
	var path := String(data.furniture_assets.get(object_id, ""))
	var visual := _load_asset(path)
	if visual == null:
		push_error("Missing furniture asset for " + object_id)
		return
	var furniture = HomeObjectScript.new()
	add_child(furniture)
	furniture.configure(entry, visual)
	_objects[object_id] = furniture


func _load_asset(path: String) -> Node3D:
	if path.is_empty() or not ResourceLoader.exists(path):
		push_error("Missing imported asset: " + path)
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("Asset is not an imported 3D scene: " + path)
		return null
	return scene.instantiate() as Node3D


func _add_mesh_collisions(node: Node3D) -> void:
	# Static exact meshes avoid one large box blocking an entire room. These
	# bodies belong to the imported scene so a door's collider follows its hinge.
	for candidate: Node in node.find_children("*", "MeshInstance3D", true, false):
		var visual := candidate as MeshInstance3D
		# The migration bridge tags source leaf geometry before visual batching.
		# Pots, shelves and other rigid pieces retain their own physical surfaces.
		if visual.mesh == null or String(visual.name).begins_with("VisualOnly_Foliage_"):
			continue
		var shape := visual.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var body := StaticBody3D.new()
		body.name = "StaticCollision"
		body.collision_layer = 1
		body.collision_mask = 0
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		visual.add_child(body)


func _create_pool_water() -> void:
	# Foundation substitute for the browser's renderer-specific water shader.
	# It preserves the true water level and cannot close the open pool volume.
	_water = MeshInstance3D.new()
	_water.name = "PoolWater"
	var pool: Dictionary = data.layout.pool
	var plane := PlaneMesh.new()
	plane.size = Vector2(float(pool.x2) - float(pool.x1), float(pool.z2) - float(pool.z1))
	_water.mesh = plane
	_water.position = Vector3((float(pool.x1) + float(pool.x2)) * 0.5, float(pool.water), (float(pool.z1) + float(pool.z2)) * 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.13, 0.40, 0.38, 0.66)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.18
	material.metallic = 0.15
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_water.material_override = material
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)


func _find_room(id: String) -> Dictionary:
	for room: Dictionary in get_rooms():
		if room.id == id:
			return room
	return {}


func _room_matches(id: String) -> bool:
	if _active_room == "all" or id == "all" or id == _active_room:
		return true
	if id in ROOM_CONTEXTS.get(_active_room, []):
		return true
	return (_active_room == "facade" and id == "garage") or (_active_room == "garage" and id == "facade")


func is_room_present(id: String, view: String = "") -> bool:
	if view.is_empty():
		return _room_matches(id)
	if view == "all" or id == "all" or id == view or id in ROOM_CONTEXTS.get(view, []):
		return true
	return view in ["garage", "facade"] and id in ["garage", "facade"]


func _is_window_context(source: Dictionary) -> bool:
	var contexts: Array = ROOM_CONTEXTS.get(_active_room, [])
	var group := str(source.group)
	# Keep existing exterior geometry outside the isolated room's actual window.
	# Whole interior floor slabs are still clipped, so other rooms do not reappear.
	if "pool" in contexts and group in ["Pátio e piscina", "Paredes do pátio"]:
		return true
	return "winter" in contexts and group == "Paredes jardim de inverno"


func _apply_visibility() -> void:
	var room := _find_room(_active_room)
	for item: Dictionary in _architecture:
		var visual: MeshInstance3D = item.visual
		var body: StaticBody3D = item.body
		var extent: Vector3 = item.size
		var center: Vector3 = item.center
		var minimum := center - extent * 0.5
		var maximum := center + extent * 0.5
		# A room view keeps the real front garden visible through its window.
		# Keep the original finite footprint rather than clipping it to the room
		# or creating a second backdrop/landscape.
		var front_garden: bool = _active_room == "living" and String(item.source.name) == FRONT_GARDEN_NAME
		var window_context := _is_window_context(item.source)
		if not room.is_empty() and not front_garden and not window_context:
			var bounds: Dictionary = room.bounds
			minimum.x = maxf(minimum.x, float(bounds.x1) - 0.13)
			minimum.z = maxf(minimum.z, float(bounds.z1) - 0.13)
			maximum.x = minf(maximum.x, float(bounds.x2) + 0.13)
			maximum.z = minf(maximum.z, float(bounds.z2) + 0.13)
		var show := maximum.x > minimum.x and maximum.z > minimum.z
		var within_room := show
		if item.category == "roof":
			show = show and _roof_visible
		elif item.category == "site":
			show = show and (front_garden or window_context or _active_room in ["all", "facade", "garage", "pool", "winter"])
		elif item.category == "wall":
			show = show and _walls_mode != "hidden"
			if _walls_mode == "low" and not item.keep_full:
				maximum.y = minf(maximum.y, 1.15)
				show = show and maximum.y > minimum.y
		visual.visible = show
		if show:
			if visual.mesh is BoxMesh:
				(visual.mesh as BoxMesh).size = maximum - minimum
			elif visual.mesh is QuadMesh:
				var pane_width := maximum.z - minimum.z if str(visual.get_meta("pane_axis", "z")) == "x" else maximum.x - minimum.x
				(visual.mesh as QuadMesh).size = Vector2(pane_width, maximum.y - minimum.y)
			visual.position = (minimum + maximum) * 0.5 - center
		var shadow: MeshInstance3D = item.get("shadow")
		if shadow != null:
			shadow.visible = within_room and (not show or not (maximum - minimum).is_equal_approx(extent))
		# Full colliders are retained during a visual wall cut so editing cannot
		# accidentally move furniture through the real architectural envelope.
		body.set_meta("visible_in_room", show)
	for item: Dictionary in _static_assets:
		var show := _room_matches(String(item.room))
		var path := String(item.get("path", ""))
		if _active_room == "living" and path in FRONT_CONTEXT_ASSETS:
			show = true
		if path == "res://assets/legacy/facade-details.glb":
			var living_context := _active_room == "living"
			show = show or living_context
			for child: Node in item.node.find_children("*", "MeshInstance3D", true, false):
				child.visible = not living_context or String(child.name) in ["Surface_3", "Surface_4", "Surface_5"]
		if item.category == "roof":
			show = show and _roof_visible
		if item.category == "wall_detail":
			show = show and _walls_mode != "hidden"
		(item.node as Node3D).visible = show
	for furniture: Node3D in _objects.values():
		var show := true
		if not room.is_empty():
			var bounds: Dictionary = room.bounds
			show = furniture.position.x >= float(bounds.x1) - 0.15 and furniture.position.x <= float(bounds.x2) + 0.15 and furniture.position.z >= float(bounds.z1) - 0.15 and furniture.position.z <= float(bounds.z2) + 0.15
		furniture.visible = show
	if _office_door != null:
		_office_door.visible = _active_room in ["all", "office", "officeBath"]
	if _water != null:
		_water.visible = _room_matches("pool")
	if _curtains != null:
		_curtains.visible = _active_room in ["all", "living"] and _walls_mode != "hidden"
	if _living_art != null:
		_living_art.visible = _active_room in ["all", "living"] and _walls_mode != "hidden"
	if _living_architecture != null:
		_living_architecture.set_presentation(_active_room, _walls_mode, _roof_visible)
