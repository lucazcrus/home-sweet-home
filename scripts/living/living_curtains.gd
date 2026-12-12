class_name HomeLivingCurtains
extends Node3D
## Two pleated linen panels. Only one shader uniform changes during animation.
## Opening is a stable target value; the displayed pose may be moving toward it.

signal opening_changed(amount: float)
signal pose_changed(amount: float)

const FABRIC_SHADER = preload("res://scripts/living/curtain_fabric.gdshader")
const WINDOW_ORIGIN := Vector3(8.145, 4.40, 19.58)
const HALF_WIDTH := 1.55
const STACK_WIDTH := 0.28
const DROP := 4.29
const HORIZONTAL_SEGMENTS := 96
const VERTICAL_SEGMENTS := 20
const DEFAULT_OPENING := 0.72

var _opening := DEFAULT_OPENING
var _display_opening := DEFAULT_OPENING
var _motion: Tween
var _panels: Array[MeshInstance3D] = []
var _fabrics: Array[ShaderMaterial] = []
var _built := false


func _ready() -> void:
	position = WINDOW_ORIGIN
	build()


func build() -> void:
	if _built:
		return
	_built = true
	for side in [-1.0, 1.0]:
		var panel := MeshInstance3D.new()
		panel.name = "LeftLinenPanel" if side < 0.0 else "RightLinenPanel"
		panel.mesh = _create_panel_mesh(side)
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		# The shader folds and gathers within this conservative, fixed envelope.
		panel.custom_aabb = AABB(Vector3(-HALF_WIDTH, -DROP - 0.02, -0.14), Vector3(HALF_WIDTH * 2.0, DROP + 0.08, 0.28))
		var fabric := ShaderMaterial.new()
		fabric.resource_name = "LivingCurtainLinen"
		fabric.shader = FABRIC_SHADER
		fabric.set_shader_parameter("side", side)
		fabric.set_shader_parameter("half_width", HALF_WIDTH)
		fabric.set_shader_parameter("stack_width", STACK_WIDTH)
		fabric.set_shader_parameter("drop", DROP)
		fabric.set_shader_parameter("fabric_color", Color("e5ddcd"))
		panel.material_override = fabric
		add_child(panel)
		_panels.append(panel)
		_fabrics.append(fabric)
	var rail := MeshInstance3D.new()
	rail.name = "RecessedBronzeTrack"
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(HALF_WIDTH * 2.0 + 0.06, 0.035, 0.065)
	rail.mesh = rail_mesh
	rail.position.y = 0.035
	var bronze := StandardMaterial3D.new()
	bronze.resource_name = "CurtainTrackBronze"
	bronze.albedo_color = Color("514c40")
	bronze.metallic = 0.65
	bronze.roughness = 0.42
	rail.material_override = bronze
	add_child(rail)
	_apply_pose(_display_opening)


func set_open_amount(value: float, immediate: bool = false) -> void:
	if not is_finite(value):
		return
	var target := clampf(value, 0.0, 1.0)
	var changed := not is_equal_approx(_opening, target)
	_opening = target
	if _motion != null:
		_motion.kill()
		_motion = null
	if immediate or not is_inside_tree() or is_equal_approx(_display_opening, target):
		_apply_pose(target)
	else:
		var duration := lerpf(0.18, 1.10, absf(target - _display_opening))
		_motion = create_tween()
		_motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_motion.tween_method(_apply_pose, _display_opening, target, duration)
	if changed:
		opening_changed.emit(_opening)


func get_open_amount() -> float:
	return _opening


func get_display_open_amount() -> float:
	return _display_opening


func get_triangle_count() -> int:
	return HORIZONTAL_SEGMENTS * VERTICAL_SEGMENTS * 4 + 12


func _apply_pose(value: float) -> void:
	_display_opening = value
	for fabric in _fabrics:
		fabric.set_shader_parameter("opening", value)
	pose_changed.emit(value)


func _create_panel_mesh(side: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var stride := HORIZONTAL_SEGMENTS + 1
	for row in VERTICAL_SEGMENTS + 1:
		var v := float(row) / VERTICAL_SEGMENTS
		for column in HORIZONTAL_SEGMENTS + 1:
			var u := float(column) / HORIZONTAL_SEGMENTS
			vertices.append(Vector3(side * (HALF_WIDTH - u * HALF_WIDTH), -v * DROP, 0.0))
			normals.append(Vector3(0, 0, -1))
			uvs.append(Vector2(u, v))
	for row in VERTICAL_SEGMENTS:
		for column in HORIZONTAL_SEGMENTS:
			var index := row * stride + column
			indices.append_array(PackedInt32Array([index, index + stride, index + 1, index + 1, index + stride, index + stride + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
