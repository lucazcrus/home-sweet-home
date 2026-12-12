class_name HomeLivingArchitecture
extends Node3D
## Small finish details derived from the existing house, not a new room shell.
## Every static finish is batched by material/visibility. No collision is added.

const FLOOR_SHADER = preload("res://scripts/living/living_floor.gdshader")
const FLOOR_NAME := "Sala frontal 3,40 x 7,15 m"
const GLAZING_NAME := "Vidro alto frontal"
const EAST_NAME := "Lateral leste - sala alta"
const BACK_NAME := "Sala jantar - parede de fundo da estante"
const WEST_NAME := "Parede de retorno junto à entrada"
const CEILING_NAME := "Forro de gesso - Cobertura da sala alta"
const SKIRT_HEIGHT := 0.070
const SKIRT_DEPTH := 0.009
const FRAME_WIDTH := 0.028
const FLOOR_OFFSET := 0.0008

var _built := false
var _groups: Dictionary = {}
var _batches: Dictionary = {}
var _room := "all"
var _walls := "low"
var _roof := false
var _source_floor: AABB
var _source_glazing: AABB
var _triangle_count := 0


func configure(source: Dictionary) -> bool:
	if _built:
		return true
	var entries: Dictionary = {}
	for entry: Dictionary in source.get("model", {}).get("objects", []):
		entries[str(entry.get("name", ""))] = entry
	for required in [FLOOR_NAME, GLAZING_NAME, EAST_NAME, BACK_NAME, WEST_NAME, CEILING_NAME]:
		if not entries.has(required):
			push_error("Living finish requires its existing source geometry: " + required)
			return false
	_source_floor = _bounds(entries[FLOOR_NAME])
	_source_glazing = _bounds(entries[GLAZING_NAME])
	var east := _bounds(entries[EAST_NAME])
	var back := _bounds(entries[BACK_NAME])
	var west := _bounds(entries[WEST_NAME])
	var ceiling := _bounds(entries[CEILING_NAME])
	var floor_y := _source_floor.end.y
	for category in ["floor", "skirting", "window", "ceiling"]:
		var group := Node3D.new()
		group.name = category.capitalize() + "Finishes"
		add_child(group)
		_groups[category] = group
	var paint := _material("WarmPaintSkirting", Color("e1dcd1"), 0.76)
	var reveal := _material("RecessedFinishJoint", Color("aaa59a"), 0.93)
	var aluminium := _material("PowderCoatedWindowFrame", Color("343b39"), 0.44, 0.30)
	var gasket := _material("WindowCompressionGasket", Color("252b29"), 0.92)
	var bead := _material("WindowRetainingBead", Color("5e6661"), 0.48, 0.35)
	_create_floor(source.get("colors", {}))
	# Follow only the actual walls. The kitchen/hall opening has no baseboard
	# stretched across it, and there is no invented front wall under the glass.
	_add_skirting("east", east.position.x, maxf(_source_floor.position.z, east.position.z),
		minf(_source_floor.end.z, east.end.z), floor_y, paint, reveal)
	_add_skirting("west", west.end.x, maxf(_source_floor.position.z, west.position.z),
		minf(_source_floor.end.z, west.end.z), floor_y, paint, reveal)
	_add_skirting("back", back.end.z, maxf(_source_floor.position.x, back.position.x),
		minf(east.position.x, back.end.x), floor_y, paint, reveal)
	_create_window(aluminium, gasket, bead)
	# Fine shadow joints at existing plaster/wall meetings. This is not a new
	# decorative cove or a new light fixture. Their underside follows the source.
	var joint_y := ceiling.position.y - 0.002
	var east_start := maxf(ceiling.position.z, east.position.z)
	var east_end := minf(ceiling.end.z, east.end.z)
	_add_box("ceiling", reveal, Vector3(east.position.x - 0.003, joint_y, (east_start + east_end) * 0.5), Vector3(0.006, 0.004, east_end - east_start))
	_add_box("ceiling", reveal, Vector3((back.position.x + east.position.x) * 0.5, joint_y, back.end.z + 0.003), Vector3(east.position.x - back.position.x, 0.004, 0.006))
	_flush_batches()
	_built = true
	set_presentation(_room, _walls, _roof)
	return true


func set_presentation(room: String, walls: String, roof: bool) -> void:
	_room = room
	_walls = walls
	_roof = roof
	if not _built:
		return
	var interior := room in ["all", "living"]
	_groups.floor.visible = interior
	_groups.skirting.visible = interior and walls != "hidden"
	_groups.window.visible = room in ["all", "living", "facade"] and walls != "hidden"
	_groups.ceiling.visible = interior and roof and walls == "full"


func get_geometry_stats() -> Dictionary:
	return {"triangles": _triangle_count, "draw_surfaces": _batches.size() + 1,
		"source_floor": _source_floor, "source_glazing": _source_glazing}


func _bounds(entry: Dictionary) -> AABB:
	var size := Vector3(float(entry.sx), float(entry.sz), float(entry.sy))
	var center := Vector3(float(entry.x), float(entry.z), float(entry.y))
	return AABB(center - size * 0.5, size)


func _material(label: String, color: Color, roughness: float, metal: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = label
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metal
	material.metallic_specular = 0.28
	return material


func _create_floor(colors: Dictionary) -> void:
	var surface := MeshInstance3D.new()
	surface.name = "PorcelainFinish"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(_source_floor.size.x, _source_floor.size.z)
	surface.mesh = mesh
	surface.position = _source_floor.get_center()
	surface.position.y = _source_floor.end.y + FLOOR_OFFSET
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var porcelain := ShaderMaterial.new()
	porcelain.resource_name = "LivingPorcelain090m"
	porcelain.shader = FLOOR_SHADER
	porcelain.set_shader_parameter("tile_color", Color(str(colors.get("tile", "#d8d2c5"))))
	porcelain.set_shader_parameter("grid_origin", Vector2(_source_floor.position.x, _source_floor.position.z))
	surface.material_override = porcelain
	_groups.floor.add_child(surface)
	_triangle_count += 2


func _add_skirting(side: String, fixed: float, start: float, end: float, floor_y: float, paint: Material, reveal: Material) -> void:
	if end <= start:
		return
	# Three slim sections suggest a softly chamfered top instead of a hard block.
	var sign_value := -1.0 if side == "east" else 1.0
	var middle := (start + end) * 0.5
	var long_axis := Vector3(0.0, 0.0, 1.0) if side in ["east", "west"] else Vector3(1.0, 0.0, 0.0)
	var inward := Vector3(sign_value, 0.0, 0.0) if side in ["east", "west"] else Vector3(0.0, 0.0, 1.0)
	var origin := Vector3(fixed, floor_y, middle) if side in ["east", "west"] else Vector3(middle, floor_y, fixed)
	var normal_size := inward.abs()
	_add_box("skirting", paint, origin + inward * SKIRT_DEPTH * 0.5 + Vector3.UP * (SKIRT_HEIGHT - 0.002) * 0.5,
		long_axis * (end - start) + normal_size * SKIRT_DEPTH + Vector3.UP * (SKIRT_HEIGHT - 0.002))
	_add_box("skirting", paint, origin + inward * (SKIRT_DEPTH - 0.001) * 0.5 + Vector3.UP * (SKIRT_HEIGHT - 0.001),
		long_axis * (end - start) + normal_size * (SKIRT_DEPTH - 0.001) + Vector3.UP * 0.002)
	_add_box("skirting", reveal, origin + inward * 0.0015 + Vector3.UP * (SKIRT_HEIGHT + 0.001),
		long_axis * (end - start) + normal_size * 0.003 + Vector3.UP * 0.002)


func _create_window(aluminium: Material, gasket: Material, bead: Material) -> void:
	# Existing source: a single fixed pane. No new transoms or interior mullions.
	var minimum := _source_glazing.position
	var maximum := _source_glazing.end
	var center := _source_glazing.get_center()
	# The single optical plane is at the source pane's centre. Keep it captured
	# inside a 44 mm deep profile instead of leaving a gap behind the trim.
	var inner_z := center.z - 0.016
	var bottom := minimum.y - FRAME_WIDTH
	var top := maximum.y + FRAME_WIDTH
	# The original stone sill is supplied by facade-details.glb, Surface_4.
	# These four profiles retain the original pane opening and rest at its edge.
	_ring("window", aluminium, Vector2(minimum.x - FRAME_WIDTH, bottom), Vector2(maximum.x + FRAME_WIDTH, top), FRAME_WIDTH, inner_z, 0.044)
	_ring("window", gasket, Vector2(minimum.x - 0.004, minimum.y - 0.004), Vector2(maximum.x + 0.004, maximum.y + 0.004), 0.004, inner_z - 0.024, 0.004)
	_ring("window", bead, Vector2(minimum.x - 0.011, minimum.y - 0.011), Vector2(maximum.x + 0.011, maximum.y + 0.011), 0.005, inner_z - 0.022, 0.004)
	set_meta("window_clear_center", Vector3(center.x, center.y, inner_z))


func _ring(category: String, material: Material, minimum: Vector2, maximum: Vector2, width: float, z: float, depth: float) -> void:
	var size := maximum - minimum
	var center := (minimum + maximum) * 0.5
	for x in [minimum.x + width * 0.5, maximum.x - width * 0.5]:
		_add_box(category, material, Vector3(x, center.y, z), Vector3(width, size.y, depth))
	for y in [minimum.y + width * 0.5, maximum.y - width * 0.5]:
		_add_box(category, material, Vector3(center.x, y, z), Vector3(size.x - width * 2.0, width, depth))


func _add_box(category: String, material: Material, center: Vector3, size: Vector3) -> void:
	if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
		return
	var key := category + ":" + material.resource_name
	if not _batches.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batches[key] = {"surface": surface, "material": material, "category": category}
	var box := BoxMesh.new()
	box.size = size
	(_batches[key].surface as SurfaceTool).append_from(box, 0, Transform3D(Basis.IDENTITY, center))
	_triangle_count += 12


func _flush_batches() -> void:
	for key: String in _batches:
		var batch: Dictionary = _batches[key]
		var mesh := MeshInstance3D.new()
		mesh.name = str(batch.material.resource_name)
		mesh.mesh = (batch.surface as SurfaceTool).commit()
		mesh.material_override = batch.material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_groups[batch.category].add_child(mesh)
