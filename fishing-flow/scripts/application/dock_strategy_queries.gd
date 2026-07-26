class_name DockStrategyQueries
extends RefCounted


static func common_fish(environment: RefCounted, discovered_ids: Array) -> Dictionary:
	var ids: Array = environment.fish_weights.keys()
	if ids.is_empty():
		return {"ok": false, "error": &"empty_fish_pool"}
	ids.sort_custom(func(left: Variant, right: Variant) -> bool:
		return String(left) < String(right))
	var maximum := -INF
	var winners: Array = []
	for fish_id in ids:
		var weight: float = float(environment.fish_weights[fish_id])
		if weight > maximum and not is_equal_approx(weight, maximum):
			maximum = weight
			winners = [fish_id]
		elif is_equal_approx(weight, maximum):
			winners.append(fish_id)
	if winners.size() != 1:
		return {"ok": false, "error": &"ambiguous_common_fish"}
	return {"ok": true, "environment_id": environment.id, "fish_id": winners[0],
		"discovered": winners[0] in discovered_ids}


static func warehouse_entries(session: Dictionary, fish_catalog: Dictionary) -> Dictionary:
	var counts := {}
	for fish in session.get("inventory_fish", []):
		var fish_id: StringName = fish.get("fish_id", &"")
		counts[fish_id] = int(counts.get(fish_id, 0)) + 1
	var ids: Array = session.get("discovered_fish_ids", []).duplicate()
	ids.sort_custom(func(left: Variant, right: Variant) -> bool:
		return String(left) < String(right))
	var entries: Array[Dictionary] = []
	for fish_id in ids:
		if not fish_catalog.has(fish_id):
			return {"ok": false, "error": &"unknown_discovered_fish"}
		var definition: RefCounted = fish_catalog[fish_id]
		var source: Array = definition.aggressive_cards \
			if definition.temperament >= 0.5 else definition.gentle_cards
		var preferred: Array = []
		for card in source:
			if card not in preferred:
				preferred.append(card)
			if preferred.size() == 2:
				break
		entries.append({"fish_id": fish_id, "count": int(counts.get(fish_id, 0)),
			"preferred_cards": preferred})
	return {"ok": true, "entries": entries}


static func shop_fish_entries(session: Dictionary) -> Dictionary:
	var entries: Array[Dictionary] = []
	for fish in session.get("inventory_fish", []):
		entries.append({"catch_uid": int(fish.catch_uid), "fish_id": fish.fish_id,
			"weight": float(fish.weight), "sale_price": int(fish.sale_price)})
	entries.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return left.catch_uid < right.catch_uid)
	return {"ok": true, "entries": entries}


static func rod_entries(session: Dictionary, rods: Dictionary,
		rod_prices: Dictionary) -> Dictionary:
	var ids: Array = rods.keys()
	ids.sort_custom(func(left: Variant, right: Variant) -> bool:
		return String(left) < String(right))
	var entries: Array[Dictionary] = []
	for rod_id in ids:
		if not rod_prices.has(rod_id):
			return {"ok": false, "error": &"missing_rod_price"}
		var rod: RefCounted = rods[rod_id]
		entries.append({"rod_id": rod_id,
			"specialist_cards": rod.specialist_cards.duplicate(),
			"damage_multiplier": rod.damage_multiplier,
			"price": int(rod_prices[rod_id]),
			"owned": rod_id in session.get("owned_rod_ids", [])})
	return {"ok": true, "entries": entries}
