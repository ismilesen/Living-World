extends Node

var flags: Dictionary[String, bool] = {}
var events: Array[Dictionary] = []

func set_flag(name: String, value: bool) -> void:
	flags[name] = value

func get_flag(name: String) -> bool:
	return flags.get(name, false) as bool

func add_event(e: Dictionary) -> void:
	e["time_ms"] = Time.get_ticks_msec()
	events.append(e)

func get_recent_events(limit: int = 5) -> Array[Dictionary]:
	var start: int = max(0, events.size() - limit) as int
	var arr: Array = events.slice(start, events.size())
	return arr as Array[Dictionary]
