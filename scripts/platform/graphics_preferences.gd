class_name HomeGraphicsPreferences
extends Node
## Per-Mac rendering choices, separate from portable furniture layouts.
## Detailed preserves the reviewed presentation. Lower profiles reduce explicit
## rendering budgets; they do not claim a frame rate or thermal measurement.

signal profile_changed(profile: String)
signal save_failed

const DEFAULT_PATH := "user://graphics.cfg"
const DEFAULT_PROFILE := "detailed"
const PROFILES := {
	"detailed": {"scale": 1.0, "fps": 60, "ssao": true, "lod": 1.0, "mirror_edge": 640, "mirror_hz": 15.0},
	"balanced": {"scale": 0.85, "fps": 60, "ssao": true, "lod": 1.5, "mirror_edge": 480, "mirror_hz": 12.0},
	"quiet": {"scale": 0.75, "fps": 30, "ssao": false, "lod": 2.0, "mirror_edge": 320, "mirror_hz": 8.0},
}

var _viewport: Viewport
var _environment: Environment
var _mirrors: HomeMirrors
var _profile := DEFAULT_PROFILE
var _path := DEFAULT_PATH
var _allow_save := false
var _active := true
var _configured := false


func configure(viewport: Viewport, environment: Environment, mirrors: HomeMirrors, allow_save: bool = true, allow_restore: bool = true, path: String = DEFAULT_PATH) -> void:
	_viewport = viewport
	_environment = environment
	_mirrors = mirrors
	_path = path
	var arguments := OS.get_cmdline_user_args()
	_allow_save = allow_save and not arguments.has("--no-save") and DisplayServer.get_name() != "headless"
	_profile = DEFAULT_PROFILE
	if allow_restore and not arguments.has("--no-restore"):
		_profile = read_profile(_path)
	_configured = true
	_apply()


static func read_profile(path: String) -> String:
	var config := ConfigFile.new()
	if config.load(path) != OK or config.get_value("graphics", "version", 0) != 1:
		return DEFAULT_PROFILE
	var value: Variant = config.get_value("graphics", "profile", DEFAULT_PROFILE)
	return value if value is String and PROFILES.has(value) else DEFAULT_PROFILE


static func write_profile(path: String, profile: String) -> Error:
	if not PROFILES.has(profile):
		return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	config.set_value("graphics", "version", 1)
	config.set_value("graphics", "profile", profile)
	var temporary := path + ".tmp"
	var result := config.save(temporary)
	if result != OK:
		return result
	result = DirAccess.rename_absolute(temporary, path)
	if result != OK:
		DirAccess.remove_absolute(temporary)
	return result


func set_profile(profile: String) -> bool:
	if not PROFILES.has(profile) or not _configured:
		return false
	if profile == _profile:
		return true
	_profile = profile
	_apply()
	save_preferences()
	return true


func get_profile() -> String:
	return _profile


func set_app_active(active: bool) -> void:
	_active = active
	if _configured:
		Engine.max_fps = int(PROFILES[_profile].fps) if active else 15


func save_preferences() -> void:
	if _allow_save and write_profile(_path, _profile) != OK:
		save_failed.emit()


func _apply() -> void:
	var options: Dictionary = PROFILES[_profile]
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	# Scale only the 3D image. Canvas/UI, physical collision, source textures and
	# furniture/layout data stay independent of this per-machine preference.
	_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if forward and float(options.scale) < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	_viewport.scaling_3d_scale = float(options.scale)
	_viewport.fsr_sharpness = 0.5
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.mesh_lod_threshold = float(options.lod)
	_environment.ssao_enabled = forward and bool(options.ssao)
	_mirrors.set_quality_budget(int(options.mirror_edge), float(options.mirror_hz))
	set_app_active(_active)
	profile_changed.emit(_profile)
