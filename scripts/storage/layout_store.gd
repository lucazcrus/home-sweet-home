class_name HomeLayoutStore
extends RefCounted
## Explicit, versioned layout files. Imported assets remain in res://, saves in user://.

const SAVE_PATH := "user://home-layout.json"
const FORMAT_VERSION := 1
const MAX_FILE_BYTES := 8 * 1024 * 1024


static func validate(payload: Variant) -> Dictionary:
	if not payload is Dictionary:
		return {"ok": false, "error": "The file must contain a Home layout object."}
	if payload.get("format", "") != "home-godot-layout" or payload.get("version", 0) != FORMAT_VERSION:
		return {"ok": false, "error": "Unsupported layout format. Choose a Home Godot layout (version 1)."}
	var objects: Variant = payload.get("objects")
	if not objects is Array or objects.size() > 5000:
		return {"ok": false, "error": "Invalid furniture list."}
	var seen: Dictionary = {}
	var normalized: Array[Dictionary] = []
	for item in objects:
		if not item is Dictionary or not item.get("id") is String:
			return {"ok": false, "error": "Every furniture entry needs an identifier."}
		var id: String = item["id"]
		if id.is_empty() or id.length() > 160 or seen.has(id):
			return {"ok": false, "error": "Invalid or duplicate furniture identifier."}
		var coords: Variant = item.get("position")
		if not coords is Array or coords.size() != 3:
			return {"ok": false, "error": "Invalid position for " + id + "."}
		for coordinate in coords:
			if not _is_number(coordinate) or not is_finite(float(coordinate)) or absf(float(coordinate)) > 1000.0:
				return {"ok": false, "error": "Position is outside the supported range for " + id + "."}
		var rotation_value: Variant = item.get("rotation_y", 0.0)
		if not _is_number(rotation_value) or not is_finite(float(rotation_value)) or absf(float(rotation_value)) > 100000.0:
			return {"ok": false, "error": "Invalid rotation for " + id + "."}
		var tint_value: Variant = item.get("tint", "")
		if not tint_value is String:
			return {"ok": false, "error": "Invalid material colour for " + id + "."}
		if not tint_value.is_empty() and (not tint_value.begins_with("#") or tint_value.length() != 7 or not tint_value.substr(1).is_valid_hex_number()):
			return {"ok": false, "error": "Material colours must use #RRGGBB."}
		seen[id] = true
		normalized.append({"id": id, "position": [float(coords[0]), float(coords[1]), float(coords[2])], "rotation_y": float(rotation_value), "tint": tint_value})
	# Optional for compatibility with the first native layouts. Validate before
	# touching the running scene, so a malformed environment cannot partly load.
	var environment: Variant = payload.get("environment", {})
	if not environment is Dictionary:
		return {"ok": false, "error": "Invalid environment settings."}
	var opening: Variant = environment.get("curtain_opening", 0.72)
	if not _is_number(opening) or not is_finite(float(opening)) or float(opening) < 0.0 or float(opening) > 1.0:
		return {"ok": false, "error": "Curtain opening must be a number between 0 and 1."}
	var night: Variant = environment.get("night", false)
	var door: Variant = environment.get("office_door_open", false)
	if not night is bool or not door is bool:
		return {"ok": false, "error": "Lighting and door settings must be true or false."}
	var preset: Variant = environment.get("lighting_preset", "night" if night else "day")
	if not preset is String or preset not in ["day", "evening", "night"]:
		return {"ok": false, "error": "Choose Day, Evening or Night for lighting."}
	var weather: Variant = environment.get("weather", "clear")
	if not weather is String or weather not in ["clear", "overcast", "rain"]:
		return {"ok": false, "error": "Choose Clear, Cloudy or Rain for weather."}
	var fixture_states: Variant = environment.get("fixture_states", {})
	if not fixture_states is Dictionary or fixture_states.size() > 128:
		return {"ok": false, "error": "Invalid room fixture settings."}
	for id: Variant in fixture_states:
		if not id is String or id.is_empty() or id.length() > 160 or not fixture_states[id] is bool:
			return {"ok": false, "error": "Each room fixture needs a valid identifier and a true or false state."}
	var light_overrides: Variant = environment.get("light_overrides", {})
	var media_power: Variant = environment.get("media_power", false)
	if not light_overrides is Dictionary or light_overrides.size() > 128 or not media_power is bool:
		return {"ok": false, "error": "Invalid device power settings."}
	for id: Variant in light_overrides:
		if not id is String or id.is_empty() or id.length() > 160 or not light_overrides[id] is bool:
			return {"ok": false, "error": "Each light needs a valid identifier and a true or false power state."}
	# The optional preset extends version 1 without invalidating earlier saves.
	# Mirror the legacy night flag so older readers can still open this layout.
	var scene_state := {"curtain_opening": float(opening), "night": preset == "night", "lighting_preset": preset, "office_door_open": door,
		"light_overrides": light_overrides.duplicate(true), "media_power": media_power,
		"weather": weather, "fixture_states": fixture_states.duplicate(true)}
	return {"ok": true, "layout": {"format": "home-godot-layout", "version": FORMAT_VERSION, "objects": normalized, "environment": scene_state, "source_commit": str(payload.get("source_commit", ""))}}


static func _is_number(value: Variant) -> bool:
	return value is float or value is int


static func read_layout(path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "missing": true, "error": "No saved layout yet."}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "Could not open this layout."}
	if file.get_length() > MAX_FILE_BYTES:
		return {"ok": false, "error": "Layout file exceeds the 8 MB limit."}
	var parser := JSON.new()
	var parse_error := parser.parse(file.get_as_text())
	if parse_error != OK:
		return {"ok": false, "error": "Invalid JSON at line %d." % parser.get_error_line()}
	return validate(parser.data)


static func write_layout(payload: Dictionary, path: String = SAVE_PATH) -> Dictionary:
	var checked := validate(payload)
	if not checked.get("ok", false):
		return checked
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write the layout. Choose a writable location."}
	file.store_string(JSON.stringify(checked["layout"], "\t") + "\n")
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return {"ok": false, "error": "The layout could not be fully written."}
	if FileAccess.file_exists(path):
		var backup_error := DirAccess.copy_absolute(path, path + ".bak")
		if backup_error != OK:
			return {"ok": false, "error": "Could not back up the previous layout; it has been preserved."}
	var rename_error := DirAccess.rename_absolute(temp_path, path)
	if rename_error != OK:
		return {"ok": false, "error": "Could not replace the layout; the previous file has been preserved."}
	return {"ok": true, "path": path}
