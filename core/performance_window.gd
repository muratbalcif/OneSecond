class_name PerformanceWindow
extends RefCounted

const CAPACITY: int = 20

var samples: Array[RoundPerformance] = []


func append(sample: RoundPerformance) -> void:
	if samples.size() == CAPACITY:
		samples.pop_front()
	samples.append(sample)
