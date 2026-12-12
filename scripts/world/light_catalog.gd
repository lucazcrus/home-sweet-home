class_name HomeLightCatalog
extends RefCounted
## Fixture identities and bounds recovered from the authored house.
## Positions are measured source data; the renderer verifies matching geometry.

const PATH := "res://data/light_fixtures.json"


static func definitions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary or parsed.get("schema_version", 0) != 1:
		push_error("The Home light fixture catalog is invalid.")
		return result
	for item: Dictionary in parsed.get("fixtures", []):
		result.append(item)
	return result


static func get_ids() -> Array[String]:
	var result: Array[String] = []
	for entry in definitions():
		result.append(str(entry.id))
	return result


static func vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


static func bounds(entry: Dictionary) -> AABB:
	var size := vector(entry.size)
	return AABB(vector(entry.center) - size * 0.5, size)
