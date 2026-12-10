extends RefCounted


static func summarize(samples: PackedFloat32Array) -> Dictionary:
	if samples.is_empty():
		return {}
	var sorted := samples.duplicate()
	sorted.sort()
	var total := 0.0
	var stutters := 0
	var over_33_ms := 0
	var median := _percentile(sorted, 0.5)
	for sample in samples:
		total += sample
		stutters += int(sample > maxf(33.33, median * 2.0))
		over_33_ms += int(sample > 33.33)
	return {
		"mean_ms": total / samples.size(), "mean_fps": 1000.0 * samples.size() / maxf(total, 0.001),
		"p50_ms": median, "p95_ms": _percentile(sorted, 0.95),
		"p99_ms": _percentile(sorted, 0.99), "p999_ms": _percentile(sorted, 0.999),
		"low_1_fps": _tail_fps(sorted, 0.01), "low_01_fps": _tail_fps(sorted, 0.001),
		"stutters": stutters, "frames_over_33_33_ms": over_33_ms,
	}


static func pipeline_counts() -> Dictionary:
	return {
		"canvas": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS)),
		"mesh": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)),
		"surface": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)),
		"draw": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)),
		"specialization": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)),
	}


static func counter_delta(before: Dictionary, after: Dictionary) -> Dictionary:
	var counts := {}
	for key in before:
		counts[key] = maxi(0, after[key] - before[key])
	return counts


static func bottleneck(frame_ms: float, cpu_render: float, gpu: float, physics: float,
		streaming: float, pipelines: Dictionary) -> String:
	if frame_ms < 17.5:
		return "within_budget"
	if pipelines.get("draw", 0) > 0 or pipelines.get("surface", 0) > 0:
		return "shader_compilation"
	if streaming >= 3.0:
		return "streaming"
	if physics >= maxf(4.0, frame_ms * 0.35):
		return "physics"
	if gpu >= frame_ms * 0.7 and gpu > cpu_render * 1.1:
		return "gpu"
	if gpu > 0.0 and cpu_render > 0.0 and gpu < frame_ms * 0.55:
		return "cpu_or_frame_wait"
	return "unknown"


static func _percentile(sorted: PackedFloat32Array, quantile: float) -> float:
	return sorted[clampi(ceili(sorted.size() * quantile) - 1, 0, sorted.size() - 1)]


static func _tail_fps(sorted: PackedFloat32Array, fraction: float) -> float:
	var count := maxi(1, ceili(sorted.size() * fraction))
	var total := 0.0
	for i in range(sorted.size() - count, sorted.size()):
		total += sorted[i]
	return 1000.0 * count / maxf(total, 0.001)
