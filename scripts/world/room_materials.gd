class_name HomeRoomMaterials
extends RefCounted
## The same material contract across the house: authored UV/PBR stays authored,
## while the original architectural boxes receive metric, shared detail maps.

const Detail = preload("res://scripts/living/living_materials.gd")
const TileFloor = preload("res://scripts/living/living_floor.gdshader")
const WoodFloor = preload("res://scripts/world/wood_floor.gdshader")
const WOOD_COLOR = preload("res://assets/materials/oak_albedo.png")
const WOOD_NORMAL = preload("res://assets/materials/oak_normal.png")


static func apply_authored(material: StandardMaterial3D) -> void:
	# Anisotropic sampling of the fallback white albedo corrupts untextured
	# surfaces with constant UVs on the inspected renderer. Keep it for actual
	# image maps only; scalar PBR colors/roughness/metallic remain unchanged.
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if material.albedo_texture != null else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var key := material.resource_name.to_lower()
	if key in ["vidro temperado · coifa", "vidro fumê temperado · forno e micro-ondas"]:
		# Honor source BLEND for these two uniform-alpha panes. They have no
		# opaque texels needing an additional depth prepass; finishes stay intact.
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# glTF's sheen is not reproduced by this importer. A small light-dependent
	# rim keeps close-up textiles soft without new fur geometry or a per-frame job.
	var textile := false
	for word in ["fabric", "linen", "linho", "cotton", "algodão", "tecido", "bouclé", "boucle", "upholstery", "woven", "tapete", "rug", "feltro"]:
		textile = textile or key.contains(word)
	if textile:
		material.rim_enabled = true
		material.rim = 0.08
		material.rim_tint = 0.82
		material.metallic_specular = 0.25
		if material.normal_enabled:
			material.normal_scale *= 0.35
	# Metal, ceramic, stone, glass and leaves keep the exact authored parameters.
	# Never replace baked maps or UV scale with a generic material by name.


static func architecture(base: StandardMaterial3D, entry: Dictionary) -> Material:
	var key := str(entry.material)
	var name := str(entry.name)
	var is_floor := str(entry.group) == "Pisos" or name == "Lavabo escritório - piso cerâmico"
	if is_floor and key in ["woodFloor", "tile", "floor"]:
		var floor_material := ShaderMaterial.new()
		floor_material.resource_name = "HomeWoodFloor" if key == "woodFloor" else "HomePorcelainFloor"
		if key == "woodFloor":
			floor_material.shader = WoodFloor
			floor_material.set_shader_parameter("wood_color", base.albedo_color)
			floor_material.set_shader_parameter("wood_map", WOOD_COLOR)
			floor_material.set_shader_parameter("wood_normal", WOOD_NORMAL)
		else:
			floor_material.shader = TileFloor
			floor_material.set_shader_parameter("tile_color", base.albedo_color)
			floor_material.set_shader_parameter("grout_color", base.albedo_color.darkened(0.12))
			floor_material.set_shader_parameter("grid_origin", Vector2(0.15, 0.15))
		return floor_material
	var detail := ""
	if key in ["warmWhite", "ceilingPlaster", "plaster", "white"]:
		detail = "plaster"
	elif key in ["tile", "floor", "stone", "porcelain", "concrete", "bath", "counter", "paver", "facadeStone"]:
		detail = "stone"
	elif key in ["wood", "oak", "cabinet", "deckWood"]:
		detail = "oak"
	if detail.is_empty():
		return base
	var material: StandardMaterial3D = base.duplicate()
	Detail.apply(material, detail, true)
	if key in ["counter", "bath"]:
		material.normal_scale = 0.12
		material.roughness = 0.62
	return material
