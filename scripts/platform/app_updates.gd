class_name HomeAppUpdates
extends Node
## Quiet updater bootstrap for an exported, installed Mac application.
## Scheduling this child process is not proof that an update was installed.

const BUNDLED_SCRIPT := "res://assets/platform/check-updates.sh"
var setup_state: Dictionary = {"state": "not_configured"}


func configure(allow_write: bool = true) -> Dictionary:
	var user_arguments := OS.get_cmdline_user_args()
	if not allow_write or user_arguments.has("--no-save"):
		return _skip("disabled_for_session")
	if OS.get_name() != "macOS" or OS.has_feature("editor") or Engine.is_editor_hint():
		return _skip("exported_macos_app_required")
	var executable := OS.get_executable_path()
	var suffix := "/Contents/MacOS/Home"
	if not executable.ends_with(suffix):
		return _skip("not_an_app_bundle")
	var application := executable.trim_suffix(suffix)
	var user_applications := OS.get_environment("HOME").path_join("Applications/Home.app")
	if application not in ["/Applications/Home.app", user_applications]:
		# Downloads, disk images and App Translocation are disposable locations.
		# Never register one of them or create a second app elsewhere.
		return _skip("open_the_installed_application")
	if not FileAccess.file_exists(BUNDLED_SCRIPT):
		return _failed("bundled_updater_missing")
	var script := FileAccess.get_file_as_string(BUNDLED_SCRIPT)
	if not script.begins_with("#!/bin/bash"):
		return _failed("bundled_updater_unreadable")
	var directory := OS.get_user_data_dir().path_join("updater")
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return _failed("updater_directory_unavailable")
	var bootstrap := directory.path_join("bootstrap-%d.sh" % OS.get_process_id())
	var file := FileAccess.open(bootstrap, FileAccess.WRITE)
	if file == null:
		return _failed("updater_bootstrap_unavailable")
	file.store_string(script)
	file.close()
	var pid := OS.create_process("/bin/bash", PackedStringArray([bootstrap, "--install-agent", application]))
	if pid < 0:
		DirAccess.remove_absolute(bootstrap)
		return _failed("updater_process_unavailable")
	setup_state = {"state": "scheduled", "pid": pid, "application": application}
	return setup_state.duplicate()


func _skip(reason: String) -> Dictionary:
	setup_state = {"state": "skipped", "reason": reason}
	return setup_state.duplicate()


func _failed(reason: String) -> Dictionary:
	setup_state = {"state": "failed", "reason": reason}
	push_warning("Home updater setup: " + reason)
	return setup_state.duplicate()
