@tool
extends EditorScenePostImport
## Keep embedded review textures mipmapped at import time. glTF's lossless
## embedded-image mode otherwise leaves ImageTextures without distance levels.


func _post_import(scene: Node) -> Object:
	var textures: Dictionary = {}
	var nodes: Array[Node] = [scene]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		if node is MeshInstance3D and node.mesh != null:
			for index in node.mesh.get_surface_count():
				var material := node.mesh.surface_get_material(index) as StandardMaterial3D
				if material == null:
					continue
				for slot in BaseMaterial3D.TEXTURE_MAX:
					var texture: Texture2D = material.get_texture(slot)
					if texture == null:
						continue
					var is_normal := slot == BaseMaterial3D.TEXTURE_NORMAL
					var key := "%s:%s" % [texture.get_instance_id(), is_normal]
					if not textures.has(key):
						var pixels: Image = texture.get_image()
						if pixels == null or pixels.is_empty():
							continue
						if pixels.is_compressed():
							pixels.decompress()
						if not pixels.has_mipmaps():
							pixels.generate_mipmaps(is_normal)
						var mipmapped := ImageTexture.create_from_image(pixels)
						mipmapped.resource_name = texture.resource_name
						textures[key] = mipmapped
					material.set_texture(slot, textures[key])
		for child in node.get_children():
			nodes.append(child)
	return scene
