class_name RhythmCardRail3D
extends Node3D

const RhythmCardLayoutScript = preload("res://scripts/presentation/rhythm_card_layout.gd")

@export var card_scene: PackedScene
@export_node_path("Node3D") var cursor_path: NodePath
@export var available_width := 8.0
@export var card_width := 1.0
@export var preferred_gap := 0.35
@export var min_scale := 0.45
@export var cursor_motion_seconds := 0.10

var _cards: Array[RhythmCardView3D] = []
var _cursor_tween: Tween
var _row_tween: Tween
var _base_position := Vector3.ZERO
var last_transition: StringName = &""


func _ready() -> void:
	_base_position = position


func show_cards(cards: Array, clear_existing := true) -> bool:
	if cards.is_empty():
		if clear_existing:
			clear_cards()
		return true
	var prepared := _build_cards(cards)
	if not prepared.ok:
		push_warning("RhythmCardRail3D: %s" % prepared.error)
		return false
	var new_cards: Array[RhythmCardView3D] = prepared.cards
	if clear_existing:
		clear_cards()
	else:
		_cards.clear()
	for view in new_cards:
		add_child(view)
		_cards.append(view)
	return true


func clear_cards() -> void:
	for child in get_children():
		if child is RhythmCardView3D:
			child.queue_free()
	_cards.clear()


func card_count() -> int:
	return _cards.size()


func card_at(index: int) -> RhythmCardView3D:
	if index < 0 or index >= _cards.size():
		return null
	return _cards[index]


func apply_commands(commands: Array) -> void:
	for command_value in commands:
		if not command_value is Dictionary:
			continue
		var command: Dictionary = command_value
		var type_value: Variant = command.get("type", &"")
		if not type_value is StringName:
			continue
		var command_type: StringName = type_value
		match command_type:
			&"cards_changed":
				var cards_value: Variant = command.get("cards", [])
				if cards_value is Array:
					_replace_cards(cards_value)
			&"card_revealed":
				var index: int = int(command.get("card_index", -1))
				var card: Variant = command.get("card", null)
				if index >= 0 and index < _cards.size() and card is StringName:
					var visible_cards := _current_card_types()
					visible_cards[index] = card
					_replace_changed_cards(visible_cards)
			&"anticipate":
				var anticipated := _card_for(command)
				if anticipated != null:
					anticipated.play_anticipation()
			&"beat":
				var beat_card := _card_for(command)
				if beat_card != null:
					beat_card.play_beat()
					_move_cursor_to(beat_card)
			&"cursor_to":
				var cursor_card := _card_for(command)
				if cursor_card != null:
					_move_cursor_to(cursor_card)
			&"subdivision":
				var subdivision_card := _card_for(command)
				var subdivision_index_value: Variant = command.get("subdivision_index", -1)
				var subdivision_count_value: Variant = command.get("subdivision_count", 0)
				if subdivision_card != null and subdivision_index_value is int and subdivision_count_value is int:
					subdivision_card.play_subdivision(subdivision_index_value, subdivision_count_value)
			&"hit":
				var hit_card := _card_for(command)
				var is_valid_value: Variant = command.get("is_valid", false)
				if hit_card != null and is_valid_value is bool:
					hit_card.play_hit(is_valid_value)
			&"confirm":
				var confirmed := _card_for(command)
				var grade_value: Variant = command.get("grade", &"")
				if confirmed != null and grade_value is StringName:
					confirmed.play_confirm(grade_value)
			&"hold_progress":
				var held := _card_for(command)
				var ratio_value: Variant = command.get("ratio", 0.0)
				if held != null and (ratio_value is float or ratio_value is int):
					held.set_hold_progress(float(ratio_value))
			&"row_shake":
				_play_row_shake()
			&"change_preview":
				_play_change_preview(command)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if card_scene == null:
		warnings.append("Assign card_scene to a PackedScene rooted in RhythmCardView3D.")
	if cursor_path.is_empty() or not get_node_or_null(cursor_path) is Node3D:
		warnings.append("Assign cursor_path to a Node3D cursor.")
	if available_width <= 0.0 or card_width <= 0.0 or preferred_gap < 0.0 or min_scale <= 0.0 or min_scale > 1.0 or cursor_motion_seconds <= 0.0:
		warnings.append("Use positive width values, a non-negative gap, and min_scale in (0, 1].")
	return warnings


func _build_cards(cards: Array) -> Dictionary:
	if card_scene == null:
		return {"ok": false, "error": "assign card_scene in the Inspector"}
	var layout := RhythmCardLayoutScript.calculate(cards.size(), available_width, card_width, preferred_gap, min_scale)
	if not layout.ok:
		return {"ok": false, "error": "invalid layout: %s" % layout.error}
	var built: Array[RhythmCardView3D] = []
	for index in cards.size():
		var created := _build_card(cards[index], index, layout.items[index])
		if not created.ok:
			_release_unattached_cards(built)
			return created
		built.append(created.view)
	return {"ok": true, "cards": built}


func _build_card(card_value: Variant, index: int, layout_item: Dictionary) -> Dictionary:
	var instance: Node = card_scene.instantiate()
	if not instance is RhythmCardView3D:
		instance.free()
		return {"ok": false, "error": "card_scene root must use RhythmCardView3D"}
	var view: RhythmCardView3D = instance
	view.position.x = layout_item.position_x
	view.scale = Vector3.ONE * layout_item.scale
	if not card_value is StringName or not view.configure(card_value, index):
		view.free()
		return {"ok": false, "error": "card scene configuration failed"}
	return {"ok": true, "view": view}


func _release_unattached_cards(cards: Array[RhythmCardView3D]) -> void:
	for card in cards:
		if is_instance_valid(card):
			card.free()


func _card_for(command: Dictionary) -> RhythmCardView3D:
	var index_value: Variant = command.get("card_index", -1)
	if not index_value is int:
		return null
	return card_at(index_value)


func _replace_cards(cards: Array) -> void:
	if cards.is_empty():
		clear_cards()
		last_transition = &"clear"
		return
	if cards.size() == _cards.size():
		_replace_changed_cards(cards)
		return
	var old_cards := _cards.duplicate()
	if not show_cards(cards, false):
		return
	last_transition = &"replace"
	for old_card in old_cards:
		_dispose_after_exit(old_card)
	for new_card in _cards:
		new_card.play_entrance()


func _current_card_types() -> Array:
	var card_types: Array = []
	for card in _cards:
		card_types.append(card.card_type)
	return card_types


func _replace_changed_cards(cards: Array) -> bool:
	var layout := RhythmCardLayoutScript.calculate(cards.size(), available_width, card_width,
		preferred_gap, min_scale)
	if not layout.ok:
		push_warning("RhythmCardRail3D: invalid layout: %s" % layout.error)
		return false
	var changed_indices: Array[int] = []
	for index in cards.size():
		if not cards[index] is StringName:
			push_warning("RhythmCardRail3D: card scene configuration failed")
			return false
		if _cards[index].card_type != cards[index]:
			changed_indices.append(index)
	var replacements: Dictionary = {}
	for index in changed_indices:
		var created := _build_card(cards[index], index, layout.items[index])
		if not created.ok:
			for replacement in replacements.values():
				(replacement as RhythmCardView3D).free()
			push_warning("RhythmCardRail3D: %s" % created.error)
			return false
		replacements[index] = created.view
	for index in _cards.size():
		_cards[index].position.x = layout.items[index].position_x
		_cards[index].scale = Vector3.ONE * layout.items[index].scale
	for index in changed_indices:
		var old_card := _cards[index]
		var replacement: RhythmCardView3D = replacements[index]
		add_child(replacement)
		_cards[index] = replacement
		_dispose_after_exit(old_card)
		replacement.play_entrance()
	if not changed_indices.is_empty():
		last_transition = &"replace"
	return true


func _dispose_after_exit(card: RhythmCardView3D) -> void:
	if not is_instance_valid(card):
		return
	var exit_tween := card.play_exit()
	if exit_tween == null:
		card.queue_free()
		return
	exit_tween.finished.connect(_queue_free_card.bind(card), CONNECT_ONE_SHOT)


func _queue_free_card(card: RhythmCardView3D) -> void:
	if is_instance_valid(card):
		card.queue_free()


func _move_cursor_to(card: RhythmCardView3D) -> void:
	var cursor := get_node_or_null(cursor_path) as Node3D
	if cursor == null:
		push_warning("RhythmCardRail3D: assign cursor_path in the Inspector")
		return
	if _cursor_tween != null:
		_cursor_tween.kill()
	var target_position := cursor.position
	target_position.x = card.position.x
	if not is_inside_tree():
		cursor.position = target_position
		return
	_cursor_tween = create_tween()
	_cursor_tween.set_parallel(true)
	_cursor_tween.tween_property(cursor, "position", target_position, cursor_motion_seconds)
	_cursor_tween.tween_property(cursor, "scale", Vector3.ONE * 1.08, cursor_motion_seconds * 0.4)
	_cursor_tween.chain().tween_property(cursor, "scale", Vector3.ONE, cursor_motion_seconds * 0.6)


func _play_row_shake() -> void:
	if _row_tween != null:
		_row_tween.kill()
	if not is_inside_tree():
		position = _base_position + Vector3.RIGHT * 0.08
		return
	_row_tween = create_tween()
	_row_tween.tween_property(self, "position", _base_position + Vector3.RIGHT * 0.08, 0.04)
	_row_tween.tween_property(self, "position", _base_position - Vector3.RIGHT * 0.06, 0.04)
	_row_tween.tween_property(self, "position", _base_position, 0.05)


func _play_change_preview(command: Dictionary) -> void:
	var indices_value: Variant = command.get("indices", [])
	if not indices_value is Array:
		return
	var duration_value: Variant = command.get("duration_seconds", -1.0)
	var duration_seconds := (
		float(duration_value)
		if duration_value is float or duration_value is int
		else -1.0
	)
	for index in indices_value:
		if index is int:
			var card := card_at(index)
			if card != null:
				card.play_change_preview(duration_seconds)
