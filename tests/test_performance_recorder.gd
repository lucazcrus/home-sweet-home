extends SceneTree
## Deterministic statistics + real wall-clock/engine behavior. These checks are
## not an FPS benchmark and never write a personal layout or diagnostic report.

const Recorder = preload("res://scripts/platform/performance_recorder.gd")

var _checks := 0
var _failures := 0
var _context := {"room": "living", "view": "overview", "quality": "detailed", "lighting": "day", "viewport": Vector2i(1440, 900)}
var _recorder: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_recorder = Recorder.new()
	root.add_child(_recorder)
	_recorder.configure(func(): return _context)
	_check(not _recorder.is_processing(), "Sampling has no per-frame work before it is requested")
	_check(_recorder.get_snapshot().fps == null, "No frames means unavailable FPS, not an invented zero")
	_check(_recorder.get_report().is_empty(), "There is no report before a completed recording")
	_check(_recorder.get_snapshot().headless, "Headless mode is identified explicitly")
	_check(_recorder.get_snapshot().has("software_renderer"), "Live snapshots expose software-renderer classification separately from headless")
	_check(_recorder.get_snapshot().draw_calls == null and _recorder.get_snapshot().render_memory_bytes == null, "Missing renderer measurements are unavailable rather than zero")
	_test_statistics()
	_test_recording_and_context()
	_test_pause_and_resume()
	_test_live_window()
	await _test_real_clock()
	_recorder.queue_free()
	await process_frame
	print("Home performance recorder: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_statistics() -> void:
	var smooth := PackedFloat64Array()
	for index in range(60):
		smooth.append(1000.0 / 60.0)
	var stats: Dictionary = Recorder._statistics(smooth)
	_check(is_equal_approx(stats.fps, 60.0), "Average FPS is frames divided by total measured time")
	_check(is_equal_approx(stats.p95_ms, 1000.0 / 60.0) and stats.slow_frames == 0, "A smooth 60 Hz sample reports its actual interval")
	var uneven := PackedFloat64Array([10.0, 30.0])
	stats = Recorder._statistics(uneven)
	_check(is_equal_approx(stats.fps, 50.0), "FPS does not average instantaneous frame rates")
	_check(is_equal_approx(stats.median_ms, 20.0), "An even sample uses the midpoint for its median")
	var stalled := PackedFloat64Array()
	for index in range(98):
		stalled.append(16.0)
	stalled.append(80.0)
	stalled.append(420.0)
	stats = Recorder._statistics(stalled)
	_check(stats.p95_ms == 16.0 and stats.p99_ms == 80.0 and stats.worst_ms == 420.0, "Nearest-rank percentiles retain real long-frame outliers")
	_check(stats.slow_frames == 2 and is_equal_approx(stats.slow_frame_ratio, 0.02), "Long frames are counted above 33.33 ms without hiding the worst stall")
	_check(is_equal_approx(stats.duration_seconds, 2.068), "Duration includes every stalled frame")
	_check(is_equal_approx(stats.slow_frame_threshold_ms, 1000.0 / 30.0), "The threshold used to count slow frames is explicit in the statistics")
	var quiet := Recorder._statistics(PackedFloat64Array([33.32, 33.34]))
	_check(quiet.slow_frames == 1 and is_equal_approx(quiet.slow_frame_threshold_ms, 1000.0 / 30.0), "Ordinary jitter around 30 FPS is counted using the disclosed threshold, without an invented pass/fail verdict")
	_check(Recorder._is_software_renderer("llvmpipe (LLVM 15.0.6, 256 bits)"), "The real software-Vulkan adapter name used by local captures is recognized")
	_check(Recorder._is_software_renderer("Mesa lavapipe") and Recorder._is_software_renderer("softpipe") and Recorder._is_software_renderer("Google SwiftShader"), "The known alternate software renderer names are recognized without case sensitivity")
	_check(not Recorder._is_software_renderer("Apple M2") and not Recorder._is_software_renderer(""), "Apple and absent adapter names are not mistaken for known software renderers")


func _test_recording_and_context() -> void:
	_recorder.start_recording(1.0)
	_recorder.set_process(false)
	_check(_recorder.get_snapshot().state == "warming" and _recorder.is_recording(), "A recording starts with a separate warmup")
	_recorder._ingest_interval(1000.0)
	_check(_recorder._state == "recording" and _recorder._recorded.is_empty(), "The warmup interval never enters the result")
	for index in range(20):
		_recorder._ingest_interval(25.0)
	_context["room"] = "kitchen"
	_context["quality"] = "balanced"
	_context["private_path"] = "/private/not-for-report"
	_recorder._refresh_context()
	for index in range(20):
		_recorder._ingest_interval(25.0)
	var report: Dictionary = _recorder.get_report()
	_check(_recorder._state == "complete" and not _recorder.is_recording(), "The requested foreground duration produces a completed report")
	_check(report.summary.sample_count == 40 and is_equal_approx(report.summary.fps, 40.0), "The report contains exactly the post-warmup frames")
	_check(is_equal_approx(report.capture.duration_seconds, 1.0) and report.capture.completion_reason == "duration_reached", "Target and measured recording duration are explicit")
	_check(report.context_segments.size() == 2, "A room or quality change splits the measurement context")
	_check(report.context_segments[0].context.room == "living" and report.context_segments[1].context.room == "kitchen", "Each segment retains the room actually being sampled")
	_check(report.context_segments[0].frame_count == 20 and report.context_segments[1].frame_count == 20, "Frames are attributed to their corresponding context")
	_check(report.one_second_samples.size() == 1 and report.one_second_samples[0].context_segment_indices == [0, 1], "A one-second sample identifies both contexts when they changed inside it")
	_check(report.context_segments[0].context.viewport == [1440, 900], "Viewport metadata is JSON-compatible")
	_check(not JSON.stringify(report).contains("private/not-for-report"), "Unrelated fields and filesystem paths are not copied into reports")
	_check(report.system.rendering_driver == null and report.system.adapter_name == null, "Headless runs do not pretend to identify a GPU")
	_check(report.system.has("software_renderer") and report.summary.has("slow_frame_threshold_ms"), "The exported report retains renderer classification and its interval threshold")
	_check(report.one_second_samples[0].metrics.has("engine_process_ms") and not report.one_second_samples[0].metrics.has("cpu_process_ms"), "Report counters use engine-process timing without claiming isolated CPU execution")
	_check(not report.system.has("username") and not report.system.has("device_name"), "System metadata avoids personal account and device identifiers")
	var decoded: Variant = JSON.parse_string(JSON.stringify(report))
	_check(decoded is Dictionary and decoded.format == "home-performance-report", "The completed report round-trips through JSON")
	report.summary["fps"] = 999.0
	_check(is_equal_approx(_recorder.get_report().summary.fps, 40.0), "Reading a report does not expose its internal mutable state")
	_check(not _recorder.is_processing(), "Recording completion stops frame work while the panel is closed")


func _test_pause_and_resume() -> void:
	_recorder.start_recording(1.0)
	_recorder.set_process(false)
	_recorder._ingest_interval(1000.0)
	_recorder._ingest_interval(100.0)
	_recorder.set_app_active(false)
	_check(_recorder._state == "paused" and not _recorder.is_processing(), "Focus loss suspends measurement")
	_recorder._ingest_interval(4000.0)
	_check(is_equal_approx(_recorder._progress_ms, 100.0), "Background elapsed time does not become a slow foreground frame")
	_recorder.set_sampling_paused(true)
	_recorder.set_app_active(true)
	_check(_recorder._state == "paused", "Returning focus does not resume through an open modal dialog")
	_recorder.set_sampling_paused(false)
	_recorder.set_process(false)
	_check(_recorder._state == "warming" and _recorder._last_usec == 0, "Resume starts a new wall-clock boundary and short warmup")
	_recorder._ingest_interval(1200.0)
	_check(_recorder._recorded.size() == 1 and is_equal_approx(_recorder._progress_ms, 100.0), "Resume warmup cannot contaminate the saved sample")
	_recorder._ingest_interval(900.0)
	var report: Dictionary = _recorder.get_report()
	_check(report.summary.worst_ms == 900.0, "A genuine foreground stall remains visible after resume")
	_check(report.capture.pauses == 1 and report.summary.sample_count == 2, "Overlapping focus and modal pauses form one interruption")
	_recorder.start_recording(1.0)
	_recorder.set_process(false)
	_recorder._ingest_interval(1000.0)
	_recorder._ingest_interval(200.0)
	_recorder.cancel_recording()
	_check(_recorder._state == "idle" and _recorder.get_report().is_empty(), "Cancel discards the partial report instead of presenting it as complete")
	_recorder.start_recording(NAN)
	_check(not _recorder.is_recording(), "Invalid requested durations do not create a recording")


func _test_live_window() -> void:
	_recorder.set_monitoring(true)
	_recorder.set_process(false)
	for index in range(1, 301):
		_recorder._ingest_interval(float(index))
	_recorder._refresh_snapshot()
	var snapshot: Dictionary = _recorder.get_snapshot()
	_check(snapshot.sample_count == Recorder.LIVE_FRAME_LIMIT and _recorder._live.size() == Recorder.LIVE_FRAME_LIMIT, "Live frame history is a bounded 240-frame ring")
	_check(is_equal_approx(snapshot.median_ms, 180.5), "The live window drops the oldest intervals as new frames arrive")
	_check(snapshot.worst_ms == 300.0, "The live window still exposes its largest retained stall")
	var before: int = _recorder._live_count
	_recorder._ingest_interval(NAN)
	_recorder._ingest_interval(-30.0)
	_check(_recorder._live_count == before, "Nonfinite and invalid intervals cannot poison the statistics")
	_recorder.set_monitoring(false)
	_check(not _recorder.is_processing(), "Closing live monitoring stops its sampling loop")


func _test_real_clock() -> void:
	_recorder.set_monitoring(true)
	_recorder.set_process(false)
	_recorder._last_usec = Time.get_ticks_usec()
	OS.delay_msec(85)
	_recorder._process(0.001)
	_recorder._refresh_snapshot()
	_check(_recorder.get_snapshot().worst_ms >= 80.0, "A real 85 ms wall-clock stall is measured even when supplied delta is only 1 ms")
	_recorder.set_process(true)
	var before := Time.get_ticks_usec()
	await create_timer(0.1).timeout
	_recorder.set_process(false)
	_recorder._refresh_snapshot()
	_check(_recorder.get_snapshot().sample_count > 1 and Time.get_ticks_usec() > before, "The recorder receives actual SceneTree process frames")
	_recorder.set_app_active(false)
	_check(_recorder.get_snapshot().fps == null and not _recorder.get_snapshot().active, "Pausing clears stale live measurements")
	_recorder.set_monitoring(false)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
	else:
		print("PASS: " + description)
