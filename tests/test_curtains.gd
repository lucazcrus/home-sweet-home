extends SceneTree
## Actual curtain animation and HUD gesture lifecycle, without personal saves.

const CurtainsScript = preload("res://scripts/living/living_curtains.gd")
const HUDScript = preload("res://scripts/ui/home_hud.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(15.0).timeout.connect(func():
		printerr("Curtain test watchdog expired.")
		quit(1))
	root.size = Vector2i(1000, 680)
	var curtains = CurtainsScript.new()
	root.add_child(curtains)
	await process_frame
	_check(curtains.get_child_count() == 3, "Two fabric panels and one rail are constructed")
	_check(curtains.get_triangle_count() == 7692, "Curtain geometry stays within its 7,692 triangle budget")
	_check(curtains.position.is_equal_approx(Vector3(8.145, 4.4, 19.58)), "Curtains align with the front living glazing")
	_check(is_equal_approx(curtains.position.y - curtains.DROP, 0.11), "Hem stays above the existing floor")
	_check(curtains.find_children("*", "CollisionObject3D", true, false).is_empty(), "Soft curtains do not create rigid walking obstacles")
	_check(is_equal_approx(curtains.get_open_amount(), 0.72), "Initial opening is reproducible")
	curtains.build()
	_check(curtains.get_child_count() == 3, "Repeated build is idempotent")
	for panel in curtains._panels:
		_check(panel.mesh.surface_get_array_len(0) == 2037, "Each panel uses 2,037 shared vertices")
		_check(panel.mesh.surface_get_array_index_len(0) == 11520, "Each panel has indexed pleat geometry")
		_check(panel.custom_aabb.size.z >= 0.28, "Culling envelope includes gathered fold depth")
	var events: Array[float] = []
	curtains.opening_changed.connect(func(value: float): events.append(value))
	curtains.set_open_amount(1.0)
	_check(is_equal_approx(curtains.get_open_amount(), 1.0), "Persistence reads the target during animation")
	await create_timer(0.12).timeout
	var midpoint: float = curtains.get_display_open_amount()
	_check(midpoint > 0.72 and midpoint < 1.0, "Opening passes through an intermediate pose")
	curtains.set_open_amount(0.0)
	_check(is_equal_approx(curtains.get_display_open_amount(), midpoint), "Reversing retains the current pose")
	await create_timer(0.10).timeout
	_check(curtains.get_display_open_amount() < midpoint, "Reversed motion moves continuously toward closed")
	await create_timer(1.15).timeout
	_check(is_equal_approx(curtains.get_display_open_amount(), 0.0), "Closing reaches its exact endpoint")
	_check(events.size() == 2, "Animation emits target changes, not a signal for every frame")
	curtains.set_open_amount(0.35, true)
	_check(is_equal_approx(curtains.get_display_open_amount(), 0.35), "Scrubbing applies a partial opening immediately")
	for material in curtains._fabrics:
		_check(is_equal_approx(material.get_shader_parameter("opening"), 0.35), "Both panel uniforms share the displayed opening")
	curtains.set_open_amount(NAN)
	_check(is_equal_approx(curtains.get_open_amount(), 0.35), "Non-finite input cannot corrupt the animation")
	curtains.set_open_amount(4.0, true)
	_check(is_equal_approx(curtains.get_open_amount(), 1.0), "Out-of-range input is clamped")
	var independent = CurtainsScript.new()
	root.add_child(independent)
	_check(is_equal_approx(independent._fabrics[0].get_shader_parameter("opening"), 0.72), "Separate curtain instances do not share mutable uniforms")
	var hud = HUDScript.new()
	root.add_child(hud)
	await process_frame
	await process_frame
	var counts := {"begin": 0, "preview": 0, "commit": 0, "last": -1.0}
	hud.curtain_edit_started.connect(func(): counts.begin += 1)
	hud.curtain_opening_preview.connect(func(value: float):
		counts.preview += 1
		counts.last = value)
	hud.curtain_opening_requested.connect(func(value: float):
		counts.commit += 1
		counts.last = value)
	hud._curtain_slider.drag_started.emit()
	for value in [0.4, 0.3, 0.2]:
		hud._curtain_slider.value = value
	_check(counts.begin == 1 and counts.preview == 3, "A slider gesture begins one edit with live preview")
	await create_timer(0.25).timeout
	_check(counts.commit == 0, "An active drag never creates timer-driven history entries")
	hud._curtain_slider.drag_ended.emit(true)
	_check(counts.commit == 1 and is_equal_approx(counts.last, 0.2), "Release commits the final value once")
	hud.set_curtain_opening(0.6)
	_check(counts.preview == 3 and counts.commit == 1, "Programmatic synchronization does not emit edits")
	hud._curtain_slider.drag_started.emit()
	hud._curtain_slider.value = 0.1
	hud.cancel_curtain_edit()
	hud.set_curtain_opening(0.6)
	hud._curtain_slider.value = 0.9
	hud._curtain_slider.drag_ended.emit(true)
	_check(counts.commit == 1, "Cancelling a held gesture does not commit its preview")
	_check(is_equal_approx(hud._curtain_slider.value, 0.6), "Cancelled thumb movement restores the prior target")
	hud._curtain_slider.value = 0.65
	await create_timer(0.25).timeout
	_check(counts.commit == 2, "Keyboard changes commit after their short debounce")
	hud._request_curtain_opening(1.0)
	_check(counts.commit == 3 and is_equal_approx(counts.last, 1.0), "Endpoint buttons request one discrete edit")
	hud.set_curtains_available(false)
	_check(not hud._curtain_slider.editable and hud._curtain_open.disabled and hud._curtain_closed.disabled, "Curtain controls can be disabled outside the living room")
	var controls = hud._root.find_child("SceneControls", true, false)
	_check(controls.get_global_rect().end.x <= hud._inspector.get_global_rect().position.x, "Scene controls fit beside the inspector at 1000 px")
	_check(hud._curtain_slider.size.x >= 120.0, "The curtain slider retains a usable width")
	curtains.queue_free()
	independent.queue_free()
	hud.queue_free()
	await process_frame
	print("Curtains: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, message: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: " + message)
