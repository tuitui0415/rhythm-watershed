extends RefCounted

var _cards: Array[Dictionary] = []
var _frozen := false


func append_card(result: Dictionary) -> Dictionary:
	if _frozen:
		return {"ok": false, "error": &"result_frozen"}
	_cards.append(result.duplicate(true))
	return {"ok": true}


func freeze() -> void:
	_frozen = true


func is_frozen() -> bool:
	return _frozen


func snapshot() -> Dictionary:
	if not _frozen:
		return {}
	return {"cards": _cards.duplicate(true)}
