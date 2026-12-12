class_name HomePerformanceRecorder
extends Node
## Opt-in, local frame-pacing measurements. Wall-clock intervals include real
## foreground stalls; _process(delta) is deliberately not used as a timer.
## No renderer timing, system RAM, temperatures or native validation are inferred.

signal snapshot_changed(snapshot: Dictionary)
signal recording_changed(state: String)

const LIVE_FRAME_LIMIT := 240
const RECORD_FRAME_LIMIT := 36000
const SEGMENT_LIMIT := 256
const WARMUP_MS := 1000.0
const SLOW_FRAME_MS := 1000.0 / 30.0
const SNAPSHOT_MS := 500.0
const CONTEXT_KEYS := ["room", "view", "quality", "lighting", "weather", "viewport", "render_size", "window_size", "ui_size", "fullscreen", "render_scale", "fps_limit", "frame_cap", "mirror_id"]

var _provider: Callable
var _monitoring := false
var _app_active := true
var _sampling_paused := false
var _state := "idle"
var _last_usec := 0
var _snapshot_elapsed := 0.0
var _warmup_elapsed := 0.0
var _progress_ms := 0.0
var _target_ms := 30000.0
var _pauses := 0
var _live := PackedFloat64Array()
var _live_cursor := 0
var _live_count := 0
var _recorded := PackedFloat64Array()
var _bucket := PackedFloat64Array()
var _bucket_start_ms := 0.0
var _segments: Array[Dictionary] = []
var _buckets: Array[Dictionary] = []
var _bucket_segment_indices: Array[int] = []
var _context: Dictionary = {}
var _metrics: Dictionary = {}
var _system: Dictionary = {}
var _snapshot: Dictionary = {}
var _report: Dictionary = {}
var _started_utc := ""
var _segment_overflow := false


func _ready() -> void:
	_live.resize(LIVE_FRAME_LIMIT)
	set_process(false)
	_system = _system_metadata()
	_metrics = _read_metrics()
	_refresh_snapshot()


func configure(context_provider: Callable) -> void:
	_provider = context_provider
	_refresh_context()
	_refresh_snapshot()


func set_monitoring(enabled: bool) -> void:
	if _monitoring == enabled:
		return
	_monitoring = enabled
	if enabled and not is_recording():
		_clear_live()
		_last_usec = 0
	_update_processing()
	_refresh_snapshot()


func set_app_active(active: bool) -> void:
	if active == _app_active:
		return
	_app_active = active
	_update_availability()


func set_sampling_paused(paused: bool) -> void:
	# Native dialogs and modal controls do not become artificial long frames.
	if paused == _sampling_paused:
		return
	_sampling_paused = paused
	_update_availability()


func _update_availability() -> void:
	_last_usec = 0
	_clear_live()
	if is_recording():
		if not _can_sample():
			if _state != "paused":
				_pauses += 1
				_set_state("paused")
		elif _state == "paused":
			_warmup_elapsed = 0.0
			_set_state("warming")
	_update_processing()
	_refresh_snapshot()


func start_recording(seconds: float = 30.0) -> void:
	if not is_finite(seconds):
		return
	_target_ms = clampf(seconds, 1.0, 120.0) * 1000.0
	_progress_ms = 0.0
	_warmup_elapsed = 0.0
	_pauses = 0
	_recorded.clear()
	_bucket.clear()
	_segments.clear()
	_buckets.clear()
	_bucket_segment_indices.clear()
	_bucket_start_ms = 0.0
	_segment_overflow = false
	_report.clear()
	_started_utc = Time.get_datetime_string_from_system(true) + "Z"
	_last_usec = 0
	_clear_live()
	_refresh_context()
	_set_state("warming" if _can_sample() else "paused")
	_update_processing()
	_refresh_snapshot()


func cancel_recording() -> void:
	if not is_recording():
		return
	_recorded.clear()
	_bucket.clear()
	_segments.clear()
	_buckets.clear()
	_bucket_segment_indices.clear()
	_report.clear()
	_progress_ms = 0.0
	_set_state("idle")
	_update_processing()
	_refresh_snapshot()


func is_recording() -> bool:
	return _state in ["warming", "recording", "paused"]


func get_snapshot() -> Dictionary:
	return _snapshot.duplicate(true)


func get_report() -> Dictionary:
	return _report.duplicate(true)


func _can_sample() -> bool:
	return _app_active and not _sampling_paused


func _update_processing() -> void:
	set_process((_monitoring or is_recording()) and _can_sample())


func _set_state(value: String) -> void:
	if value == _state:
		return
	_state = value
	recording_changed.emit(value)


func _clear_live() -> void:
	_live_cursor = 0
	_live_count = 0
	_snapshot_elapsed = 0.0


func _process(_delta: float) -> void:
	if not _can_sample():
		return
	var now := Time.get_ticks_usec()
	if _last_usec == 0:
		_last_usec = now
		return
	var elapsed_ms := float(now - _last_usec) / 1000.0
	_last_usec = now
	_refresh_context()
	_ingest_interval(elapsed_ms)


func _ingest_interval(elapsed_ms: float) -> void:
	# Kept separate from the clock so statistics can be verified deterministically
	# in the real engine, including stalls that normal _process delta clamps.
	if not _can_sample() or not is_finite(elapsed_ms) or elapsed_ms <= 0.0:
		return
	if _live.size() != LIVE_FRAME_LIMIT:
		_live.resize(LIVE_FRAME_LIMIT)
	_live[_live_cursor] = elapsed_ms
	_live_cursor = (_live_cursor + 1) % LIVE_FRAME_LIMIT
	_live_count = mini(_live_count + 1, LIVE_FRAME_LIMIT)
	if _state == "warming":
		_warmup_elapsed += elapsed_ms
		if _warmup_elapsed >= WARMUP_MS:
			_set_state("recording")
	elif _state == "recording":
		_record_interval(elapsed_ms)
	_snapshot_elapsed += elapsed_ms
	if _snapshot_elapsed >= SNAPSHOT_MS:
		_snapshot_elapsed = 0.0
		_metrics = _read_metrics()
		_refresh_snapshot()


func _record_interval(elapsed_ms: float) -> void:
	var segment_index := _ensure_segment()
	if segment_index >= 0:
		_segments[segment_index]["frame_count"] += 1
		_segments[segment_index]["duration_seconds"] += elapsed_ms / 1000.0
		if segment_index not in _bucket_segment_indices:
			_bucket_segment_indices.append(segment_index)
	_recorded.append(elapsed_ms)
	_bucket.append(elapsed_ms)
	_progress_ms += elapsed_ms
	if _progress_ms - _bucket_start_ms >= 1000.0:
		_flush_bucket()
	if _progress_ms >= _target_ms:
		_finish_recording("duration_reached")
	elif _recorded.size() >= RECORD_FRAME_LIMIT:
		_finish_recording("sample_limit")


func _ensure_segment() -> int:
	if not _segments.is_empty() and _segments.back().context == _context:
		return _segments.size() - 1
	if _segments.size() >= SEGMENT_LIMIT:
		_segment_overflow = true
		return -1
	_segments.append({"start_seconds": _progress_ms / 1000.0, "duration_seconds": 0.0, "frame_count": 0, "context": _context.duplicate(true)})
	return _segments.size() - 1


func _flush_bucket() -> void:
	if _bucket.is_empty():
		return
	var bucket := _statistics(_bucket)
	bucket["start_seconds"] = _bucket_start_ms / 1000.0
	bucket["context_segment_indices"] = _bucket_segment_indices.duplicate()
	bucket["metrics"] = _read_metrics()
	_buckets.append(bucket)
	_bucket.clear()
	_bucket_segment_indices.clear()
	_bucket_start_ms = _progress_ms


func _finish_recording(reason: String) -> void:
	_flush_bucket()
	_report = {
		"format": "home-performance-report",
		"schema_version": 1,
		"app_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"started_utc": _started_utc,
		"system": _system.duplicate(true),
		"capture": {"target_seconds": _target_ms / 1000.0, "duration_seconds": _progress_ms / 1000.0, "warmup_seconds": WARMUP_MS / 1000.0, "pauses": _pauses, "completion_reason": reason},
		"summary": _statistics(_recorded),
		"context_segments": _segments.duplicate(true),
		"context_segments_truncated": _segment_overflow,
		"one_second_samples": _buckets.duplicate(true),
		"limitations": ["Frame intervals include CPU, GPU waits, presentation and frame limiting; they are not GPU execution time.", "The engine process monitor is not isolated CPU execution time and may include rendering waits.", "The fixed slow-frame threshold is 33.33 ms; normal jitter around a 30 FPS cap can exceed it and is not automatically a failure.", "Memory fields are engine/render allocations when available, not total system RAM or unified-memory usage.", "Background/modal time and one second of warmup after start/resume are excluded.", "No temperature, energy or battery measurements are collected.", "Headless and software-rendered sessions do not validate native Mac performance."]
	}
	_set_state("complete")
	_update_processing()
	_refresh_snapshot()


func _refresh_context() -> void:
	if not _provider.is_valid():
		return
	var value: Variant = _provider.call()
	if not value is Dictionary:
		return
	var safe: Dictionary = {}
	for key: String in CONTEXT_KEYS:
		if not value.has(key):
			continue
		var item: Variant = value[key]
		if item is String or item is StringName:
			safe[key] = str(item).left(160)
		elif item is bool or item is int:
			safe[key] = item
		elif item is float and is_finite(item):
			safe[key] = item
		elif item is Vector2i or item is Vector2:
			safe[key] = [item.x, item.y]
		elif item is Array and item.size() == 2 and (item[0] is int or item[0] is float) and (item[1] is int or item[1] is float) and is_finite(float(item[0])) and is_finite(float(item[1])):
			safe[key] = item.duplicate()
	_context = safe


func _refresh_snapshot() -> void:
	var samples := _live.slice(0, _live_count)
	_snapshot = _statistics(samples)
	_snapshot.merge(_metrics, true)
	_snapshot.merge({"state": _state, "progress_seconds": _progress_ms / 1000.0, "target_seconds": _target_ms / 1000.0, "context": _context.duplicate(true), "headless": DisplayServer.get_name() == "headless", "software_renderer": bool(_system.get("software_renderer", false)), "active": _can_sample()}, true)
	snapshot_changed.emit(get_snapshot())


static func _statistics(values: PackedFloat64Array) -> Dictionary:
	var count := values.size()
	var result := {"sample_count": count, "duration_seconds": 0.0, "fps": null, "median_ms": null, "p95_ms": null, "p99_ms": null, "worst_ms": null, "slow_frames": 0, "slow_frame_ratio": null, "slow_frame_threshold_ms": SLOW_FRAME_MS}
	if count == 0:
		return result
	var total := 0.0
	var slow := 0
	for value: float in values:
		total += value
		if value > SLOW_FRAME_MS:
			slow += 1
	var ordered := values.duplicate()
	ordered.sort()
	result["duration_seconds"] = total / 1000.0
	result["fps"] = count * 1000.0 / total
	result["median_ms"] = (ordered[count / 2 - 1] + ordered[count / 2]) * 0.5 if count % 2 == 0 else ordered[count / 2]
	result["p95_ms"] = ordered[maxi(0, ceili(count * 0.95) - 1)]
	result["p99_ms"] = ordered[maxi(0, ceili(count * 0.99) - 1)]
	result["worst_ms"] = ordered[count - 1]
	result["slow_frames"] = slow
	result["slow_frame_ratio"] = float(slow) / count
	return result


static func _read_metrics() -> Dictionary:
	var has_renderer := DisplayServer.get_name() != "headless"
	var memory := Performance.get_monitor(Performance.MEMORY_STATIC) if OS.is_debug_build() else 0.0
	var render_memory := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) if has_renderer else 0.0
	var texture_memory := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) if has_renderer else 0.0
	var buffer_memory := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) if has_renderer else 0.0
	var engine_process_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	return {
		"engine_process_ms": engine_process_ms if engine_process_ms > 0.0 else null,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)) if has_renderer else null,
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)) if has_renderer else null,
		"engine_memory_bytes": int(memory) if memory > 0.0 else null,
		"render_memory_bytes": int(render_memory) if render_memory > 0.0 else null,
		"texture_memory_bytes": int(texture_memory) if texture_memory > 0.0 else null,
		"buffer_memory_bytes": int(buffer_memory) if buffer_memory > 0.0 else null
	}


static func _system_metadata() -> Dictionary:
	var headless := DisplayServer.get_name() == "headless"
	var adapter := RenderingServer.get_video_adapter_name() if not headless else ""
	return {
		"platform": OS.get_name(),
		"godot_version": str(Engine.get_version_info().get("string", "")),
		"rendering_method": RenderingServer.get_current_rendering_method() if not headless else null,
		"rendering_driver": RenderingServer.get_current_rendering_driver_name() if not headless else null,
		"adapter_name": adapter if not headless else null,
		"headless": headless,
		"software_renderer": _is_software_renderer(adapter),
		"debug_build": OS.is_debug_build()
	}


static func _is_software_renderer(adapter_name: String) -> bool:
	var lower := adapter_name.to_lower()
	for renderer in ["llvmpipe", "lavapipe", "softpipe", "swiftshader"]:
		if lower.contains(renderer):
			return true
	return false
