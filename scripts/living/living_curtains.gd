class_name HomeLivingCurtains
extends Node3D
## Two wave-heading linen panels and one instanced track assembly.
## Fabric deforms in its shader; twenty carriers move only while the pose changes.
## Opening is a stable target value; the displayed pose may be moving toward it.

signal opening_changed(amount: float)
signal pose_changed(amount: float)

const FABRIC_SHADER = preload("res://scripts/living/curtain_fabric.gdshader")
# The existing facade has a pocket between the upper closure and the glazing.
# It also has a right jamb at x=9.54; the track must finish before that jamb.
const WINDOW_ORIGIN := Vector3(8.145, 4.40, 19.72)
const HALF_WIDTH := 1.38
const STACK_WIDTH := 0.34
const DROP := 4.325
const PLEATS := 10
const HORIZONTAL_SEGMENTS := 160
# Extra rows resolve the doubled header and weighted hem, rather than spending
# geometry uniformly on the nearly straight vertical middle of the fabric.
const VERTICAL_LEVELS := [0.0, 0.012, 0.028, 0.06, 0.10, 0.15, 0.20, 0.25, 0.30, 0.35, 0.40, 0.45, 0.50, 0.55, 0.60, 0.65, 0.70, 0.75, 0.80, 0.85, 0.90, 0.94, 0.972, 0.986, 1.0]
const VERTICAL_SEGMENTS := 24
const DEFAULT_OPENING := 0.72
const TRACK_HALF_WIDTH := HALF_WIDTH + 0.01

var _opening := DEFAULT_OPENING
var _display_opening := DEFAULT_OPENING
var _motion: Tween
var _panels: Array[MeshInstance3D] = []
var _fabrics: Array[ShaderMaterial] = []
var _track: MultiMeshInstance3D
var _track_transforms: Array[Transform3D] = []
var _carriers: Array[Dictionary] = []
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
		var envelope_x := -HALF_WIDTH - 0.012 if side < 0.0 else -0.012
		panel.custom_aabb = AABB(Vector3(envelope_x, -DROP - 0.008, -0.065), Vector3(HALF_WIDTH + 0.024, DROP + 0.020, 0.150))
		var fabric := ShaderMaterial.new()
		fabric.resource_name = "LivingCurtainLinen"
		fabric.shader = FABRIC_SHADER
		fabric.set_shader_parameter("side", side)
		fabric.set_shader_parameter("half_width", HALF_WIDTH)
		fabric.set_shader_parameter("stack_width", STACK_WIDTH)
		fabric.set_shader_parameter("drop", DROP)
		fabric.set_shader_parameter("pleats", float(PLEATS))
		fabric.set_shader_parameter("fabric_color", Color("e3ddcf"))
		panel.material_override = fabric
		add_child(panel)
		_panels.append(panel)
		_fabrics.append(fabric)
	_build_track()
	_apply_pose(_display_opening)


func _build_track() -> void:
	# Rails, capped ends and three ceiling mounts share a single instanced draw.
	# The source ceiling underside is y=4.53, so the mounting plates meet it.
	var pieces: Array[Transform3D] = []
	for z in [-0.024, 0.024]:
		pieces.append(_box_transform(Vector3(0, 0.040, z), Vector3(TRACK_HALF_WIDTH * 2.0, 0.025, 0.012)))
	pieces.append(_box_transform(Vector3(0, 0.0565, 0), Vector3(TRACK_HALF_WIDTH * 2.0, 0.008, 0.060)))
	for side in [-1.0, 1.0]:
		pieces.append(_box_transform(Vector3(side * (TRACK_HALF_WIDTH - 0.006), 0.040, 0), Vector3(0.012, 0.025, 0.060)))
	for x in [-HALF_WIDTH + 0.08, 0.0, HALF_WIDTH - 0.08]:
		pieces.append(_box_transform(Vector3(x, 0.088, 0), Vector3(0.025, 0.075, 0.035)))
		pieces.append(_box_transform(Vector3(x, 0.126, 0), Vector3(0.060, 0.008, 0.060)))
	for side in [-1.0, 1.0]:
		for index in PLEATS:
			# At these half-period points the heading wave meets the rail plane.
			var u := (float(index) + 0.5) / float(PLEATS)
			_carriers.append({"index": pieces.size(), "side": side, "u": u})
			pieces.append(Transform3D.IDENTITY)
			pieces.append(Transform3D.IDENTITY)
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = BoxMesh.new()
	instances.instance_count = pieces.size()
	for index in pieces.size():
		instances.set_instance_transform(index, pieces[index])
	# Retain the submitted geometry too: the headless renderer does not retain
	# MultiMesh transform buffers for geometric clearance/culling validation.
	_track_transforms = pieces
	_track = MultiMeshInstance3D.new()
	_track.name = "RecessedBronzeTrack"
	_track.multimesh = instances
	_track.custom_aabb = AABB(Vector3(-TRACK_HALF_WIDTH, -0.002, -0.032), Vector3(TRACK_HALF_WIDTH * 2.0, 0.132, 0.064))
	var bronze := StandardMaterial3D.new()
	bronze.resource_name = "CurtainTrackBronze"
	bronze.albedo_color = Color("625d52")
	bronze.metallic = 0.55
	bronze.roughness = 0.55
	_track.material_override = bronze
	add_child(_track)


func _box_transform(center: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(size), center)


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
	return HORIZONTAL_SEGMENTS * VERTICAL_SEGMENTS * 4 + (_track.multimesh.instance_count * 12 if _track != null else 0)


func _apply_pose(value: float) -> void:
	_display_opening = value
	for fabric in _fabrics:
		fabric.set_shader_parameter("opening", value)
	if _track != null:
		var width := lerpf(HALF_WIDTH, STACK_WIDTH, value)
		for carrier in _carriers:
			var x := float(carrier.side) * (HALF_WIDTH - float(carrier.u) * width)
			_set_track_transform(carrier.index, _box_transform(Vector3(x, 0.034, 0), Vector3(0.020, 0.012, 0.028)))
			_set_track_transform(carrier.index + 1, _box_transform(Vector3(x, 0.013, 0), Vector3(0.006, 0.030, 0.008)))
	pose_changed.emit(value)


func _set_track_transform(index: int, value: Transform3D) -> void:
	_track_transforms[index] = value
	_track.multimesh.set_instance_transform(index, value)


func _create_panel_mesh(side: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var stride := HORIZONTAL_SEGMENTS + 1
	for row in VERTICAL_SEGMENTS + 1:
		var v: float = VERTICAL_LEVELS[row]
		for column in HORIZONTAL_SEGMENTS + 1:
			var u := float(column) / HORIZONTAL_SEGMENTS
			vertices.append(Vector3(side * (HALF_WIDTH - u * HALF_WIDTH), -v * DROP, 0.0))
			normals.append(Vector3(0, 0, -1))
			uvs.append(Vector2(u, v))
	for row in VERTICAL_SEGMENTS:
		for column in HORIZONTAL_SEGMENTS:
			var index := row * stride + column
			# Both mirrored panels must keep the same clockwise room-facing winding.
			if side < 0.0:
				indices.append_array(PackedInt32Array([index, index + stride, index + 1, index + 1, index + stride, index + stride + 1]))
			else:
				indices.append_array(PackedInt32Array([index, index + 1, index + stride, index + 1, index + stride + 1, index + stride]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
