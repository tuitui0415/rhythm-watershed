class_name WorldStrategyInfoFormatter
extends RefCounted


static func format_map_entry(entry: Dictionary) -> Dictionary:
	if not _has_id(entry, "environment_id") or not _has_id(entry, "fish_id") \
			or not entry.has("discovered") or not entry.discovered is bool:
		return {"ok": false, "error": &"invalid_map_entry"}
	if not entry.discovered:
		return _record(&"", "Unknown Fish", "", "", [], false)
	return _record(entry.fish_id, _display_name(entry.fish_id), "", "", [], true)


static func format_warehouse_entry(entry: Dictionary) -> Dictionary:
	if not _has_id(entry, "fish_id") or not entry.has("count") \
			or int(entry.count) < 0 or not entry.get("preferred_cards", null) is Array:
		return {"ok": false, "error": &"invalid_warehouse_entry"}
	return _record(entry.fish_id, _display_name(entry.fish_id),
		"×%d" % int(entry.count), "", entry.preferred_cards, true)


static func format_shop_fish_entry(entry: Dictionary) -> Dictionary:
	if not _has_id(entry, "fish_id") or not entry.has("catch_uid") \
			or int(entry.catch_uid) <= 0 or not entry.has("weight") \
			or not is_finite(float(entry.weight)) or float(entry.weight) <= 0.0 \
			or not entry.has("sale_price") or int(entry.sale_price) < 0:
		return {"ok": false, "error": &"invalid_shop_fish_entry"}
	return _record(entry.fish_id, _display_name(entry.fish_id),
		"%.2f kg" % float(entry.weight),
		"%d coin" % int(entry.sale_price), [], true)


static func format_rod_entry(entry: Dictionary) -> Dictionary:
	if not _has_id(entry, "rod_id") \
			or not entry.get("specialist_cards", null) is Array \
			or not entry.has("damage_multiplier") \
			or not is_finite(float(entry.damage_multiplier)) \
			or float(entry.damage_multiplier) <= 0.0 \
			or not entry.has("price") or int(entry.price) < 0 \
			or not entry.has("owned") or not entry.owned is bool:
		return {"ok": false, "error": &"invalid_rod_entry"}
	var secondary := "Owned" if entry.owned else "%d coin" % int(entry.price)
	return _record(entry.rod_id, _display_name(entry.rod_id),
		"×%.2f" % float(entry.damage_multiplier), secondary,
		entry.specialist_cards, true)


static func _record(identity: StringName, title: String, primary: String,
		secondary: String, cards: Array, revealed: bool) -> Dictionary:
	return {"ok": true, "value": {
		"identity": identity,
		"title": title,
		"primary": primary,
		"secondary": secondary,
		"cards": cards.duplicate(true),
		"revealed": revealed,
	}}


static func _has_id(source: Dictionary, key: String) -> bool:
	return source.get(key, &"") is StringName and source.get(key, &"") != &""


static func _display_name(value: StringName) -> String:
	return String(value).replace("_", " ").capitalize()
