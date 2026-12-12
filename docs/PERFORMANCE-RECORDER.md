# Local performance recording

`HomePerformanceRecorder` measures the running application when the Performance panel is open or a recording is active. Closing the panel stops live sampling unless a recording is still in progress. Reports remain in memory until the user explicitly copies or saves one; the recorder performs no disk writes or network requests.

## What the numbers mean

Frame intervals come from the monotonic `Time.get_ticks_usec()` clock between actual process callbacks. They include frame limiting, presentation waits and real foreground stalls. The `_process(delta)` argument is not used to measure them. An 85 ms wall-clock stall with a supplied 1 ms delta is covered by the engine regression test. These intervals describe pacing, not isolated GPU execution time.

FPS is frame count divided by total interval duration. The report includes a median, nearest-rank p95/p99, worst interval, and count/proportion of intervals longer than 33.33 ms. Every statistics object includes the exact `slow_frame_threshold_ms` value, `1000 / 30`. The live display retains the latest 240 intervals; the completed report uses every accepted recording interval. This fixed threshold is not a per-profile pass/fail judgment: ordinary timing jitter around Quiet's 30 FPS cap can exceed it without establishing a performance problem.

`TIME_PROCESS` is stored separately as `engine_process_ms`, an engine process monitor, not isolated CPU execution time. In the inspected upstream engine source, its measured span includes `RenderingServer::draw`, and a maximum is published approximately once per second. It can therefore include rendering waits and does not replace the recorder's per-frame intervals. An initially unavailable zero remains `null`. Draw calls and rendered primitives describe the latest engine monitor sample, including relevant rendering passes; they are not mesh asset triangle counts. Godot may update some monitor values less often than process callbacks. Memory fields are engine/render allocations where available. They are not total process resident memory, system RAM, or a complete accounting of Apple's unified memory. `MEMORY_STATIC` is unavailable in release builds and is returned as `null`; unavailable rendering memory values also remain `null`. Temperatures, energy and battery use are not collected.

Sources: [Godot Performance monitors](https://docs.godotengine.org/en/stable/classes/class_performance.html), [Godot monotonic Time methods](https://docs.godotengine.org/en/stable/classes/class_time.html), and the upstream [Godot process-loop implementation](https://github.com/godotengine/godot/blob/master/main/main.cpp) (`process_ticks`, `process_max`, `set_process_time`).

## Recording behavior

A normal recording requests 30 seconds of foreground samples. The first second is warmup and is excluded. Losing application focus or opening a guarded modal dialog pauses sampling without inserting the time away as a huge frame. Resuming starts a new clock boundary and another one-second warmup. Genuine stalls after that warmup remain in the sample, without clipping or discarding them.

Switching room, view, atmosphere, quality or display size creates a context segment. An approximately one-second summary lists every segment that contributed to it. This prevents a measurement spanning several rooms or settings from being labeled as one unchanged view. The aggregate remains an aggregate; compare like-for-like views and quality choices when assessing a Mac.

The recorder accepts durations from 1 to 120 seconds and limits storage to 36,000 frame intervals and 256 context segments. If the frame budget is exhausted, completion records `sample_limit` instead of claiming the requested duration was reached. Segment overflow is explicit. Neither limit is expected during a normal 30-second capture at Home's 30/60 FPS caps.

## Report format

The JSON format is `home-performance-report`, schema version 1. It contains:

- App version and UTC start timestamp.
- Platform, Godot version, rendering method/driver and adapter name when available. There are no usernames, local filesystem paths, account identifiers or hostnames.
- Requested/measured duration, warmup per start/resume, pause count and completion reason.
- Aggregate interval statistics, bounded context segments and approximately one-second samples with engine counters.
- Explicit measurement limitations. Headless runs are marked separately. `software_renderer` identifies the known `llvmpipe`, `lavapipe`, `softpipe` and `SwiftShader` adapter names, including the adapter used by the local software captures. A false value means no known name was matched, not that native Mac acceptance has occurred. The report never represents a headless or software-rendered run as native Mac validation.

Only known context fields are copied from the application. Dictionary snapshots and completed reports are deep copies, so UI consumers cannot accidentally mutate an in-progress measurement. Canceled recordings do not produce completed reports.

## Integration and verification

The application calls `configure(context_provider)`, `set_monitoring`, `set_app_active` and `set_sampling_paused`; availability setters are idempotent. `start_recording`, `cancel_recording`, `is_recording`, `get_snapshot` and `get_report` serve the interface. `snapshot_changed` updates live readings approximately twice per second, subject to the application's actual frame rate. `recording_changed` emits `idle`, `warming`, `recording`, `paused` or `complete`.

`tests/test_performance_recorder.gd` runs against the real Godot engine. It checks timing mathematics, percentile/outlier handling, warmup, pause/resume, foreground stalls, context changes, bounded live history, JSON compatibility, absent metrics and privacy of metadata. It also receives actual SceneTree frames. The test's deterministic intervals and short clock stall validate the recorder; they are not a performance benchmark of the house or either Mac.
