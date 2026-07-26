extends RefCounted

const EDGE_PRESS := &"press"
const EDGE_RELEASE := &"release"

var timestamp_us: int
var edge: StringName
var is_auto_repeat: bool


func _init(value_timestamp_us: int, value_edge: StringName, value_is_auto_repeat: bool = false) -> void:
	timestamp_us = value_timestamp_us
	edge = value_edge
	is_auto_repeat = value_is_auto_repeat


func validate() -> Dictionary:
	if edge != EDGE_PRESS and edge != EDGE_RELEASE:
		return {"ok": false, "error": &"unknown_edge"}
	return {"ok": true}
