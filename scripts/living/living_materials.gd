class_name HomeLivingMaterials
extends RefCounted
## Shared, mipmapped detail maps; per-object material instances keep tint edits local.

static var _textures: Dictionary = {}
const TILES := {"linen": 0.12, "oak": 0.8, "rug": 0.3, "plaster": 1.0, "stone": 1.0}


static func apply(material: StandardMaterial3D, surface: String = "", world_space: bool = false, preserve_authored: bool = false) -> void:
	if preserve_authored:
		_apply_reviewed_finish(material)
		return
	var key := surface
	if key.is_empty():
		match material.resource_name.to_lower():
			"upholstery", "terracotta", "linen", "fabric", "sage": key = "linen"
			"oak", "wood": key = "oak"
			"rug", "woven", "rug_fiber": key = "rug"
			_: return
	if not TILES.has(key):
		return
	material.albedo_texture = _texture(key, "albedo")
	material.normal_enabled = true
	material.normal_texture = _texture(key, "normal")
	material.normal_scale = 0.45 if key == "linen" else 0.65 if key == "rug" else 0.25
	material.roughness = 1.0
	material.roughness_texture = _texture(key, "roughness")
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.uv1_scale = Vector3.ONE / float(TILES[key])
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.uv1_triplanar = world_space
	material.uv1_world_triplanar = world_space
	if key in ["linen", "rug"]:
		material.rim_enabled = true
		material.rim = 0.16 if key == "linen" else 0.23
		material.rim_tint = 0.85
		material.metallic_specular = 0.3
	elif key == "oak":
		material.metallic_specular = 0.4


static func _apply_reviewed_finish(material: StandardMaterial3D) -> void:
	# The review export has directional UVs and baked PBR maps. Replacing those
	# with the generic detail library erased its wood grain, leather and rug.
	# Untextured scalar finishes must not anisotropically sample the engine's
	# fallback albedo. Actual image maps still retain their oblique-angle detail.
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if material.albedo_texture != null else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var key := material.resource_name.to_lower()
	if key in ["upholstery", "fabric", "sage", "throw", "throw_fringe", "upholstery_welt", "upholstery_stitch", "linen", "rug_fiber", "rug_binding", "book_linen"]:
		# Godot does not reproduce the source glTF sheen extension. This small,
		# light-dependent response approximates fibres without adding geometry.
		material.rim_enabled = true
		material.rim = 0.14 if key in ["linen", "rug_fiber"] else 0.09
		material.rim_tint = 0.82
		material.metallic_specular = 0.24
		# Source relief was baked for the review renderer. Keep that same map
		# and metric weave, with a restrained response to moving realtime light.
		# Full-strength relief made linen sparkle at the normal room distance.
		if material.normal_enabled:
			material.normal_scale *= 0.45 if key in ["linen", "rug_fiber"] else 0.28
	elif key in ["terracotta", "terracotta_soft", "leather_welt"]:
		# These are authored leather surfaces, not the old terracotta fabric.
		material.rim_enabled = false
		material.metallic_specular = 0.45
	# Keep authored maps, roughness channels, metallic response and UV scale.
	# In particular, brass, polished ceramic and opal glass must remain distinct.


static func _texture(surface: String, channel: String) -> Texture2D:
	var key := surface + "_" + channel
	if not _textures.has(key):
		_textures[key] = load("res://assets/materials/" + key + ".png")
	return _textures[key] as Texture2D
