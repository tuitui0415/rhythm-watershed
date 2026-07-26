class_name TemporaryCatchStore
extends RefCounted

var _snapshots: Array[Dictionary] = []


func accept(catch_result: Dictionary) -> bool:
	if catch_result.is_empty():
		return false
	_snapshots.append(catch_result.duplicate(true))
	return true


func count() -> int:
	return _snapshots.size()


func snapshots() -> Array[Dictionary]:
	var copied: Array[Dictionary] = []
	for snapshot in _snapshots:
		copied.append(snapshot.duplicate(true))
	return copied
