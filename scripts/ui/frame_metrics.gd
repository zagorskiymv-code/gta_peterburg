extends RefCounted


static func summarize(samples: PackedFloat32Array) -> Dictionary:
	if samples.is_empty():
		return {}
	var sorted := samples.duplicate()
	sorted.sort()
	var total := 0.0
	var stutters := 0
	var median := _percentile(sorted, 0.5)
	for sample in samples:
		total += sample
		stutters += int(sample > maxf(33.33, median * 2.0))
	return {
		"mean_ms": total / samples.size(), "mean_fps": 1000.0 * samples.size() / maxf(total, 0.001),
		"p50_ms": median, "p95_ms": _percentile(sorted, 0.95),
		"p99_ms": _percentile(sorted, 0.99), "p999_ms": _percentile(sorted, 0.999),
		"low_1_fps": _tail_fps(sorted, 0.01), "low_01_fps": _tail_fps(sorted, 0.001),
		"stutters": stutters,
	}


static func _percentile(sorted: PackedFloat32Array, quantile: float) -> float:
	return sorted[clampi(ceili(sorted.size() * quantile) - 1, 0, sorted.size() - 1)]


static func _tail_fps(sorted: PackedFloat32Array, fraction: float) -> float:
	var count := maxi(1, ceili(sorted.size() * fraction))
	var total := 0.0
	for i in range(sorted.size() - count, sorted.size()):
		total += sorted[i]
	return 1000.0 * count / maxf(total, 0.001)
