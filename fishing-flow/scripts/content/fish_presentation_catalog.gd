@tool
class_name FishPresentationCatalog
extends Resource

const DEMO_FISH_IDS := [
	&"catfish", &"crucian_carp", &"snakehead", &"stream_trout",
]
const VALID_SHAPES := [&"carp", &"catfish", &"trout", &"snakehead"]
const COLOR_KEYS := [
	"primary_color", "secondary_color", "accent_color", "eye_color",
	"silhouette_color",
]

@export var fish_records: Array = []


func validate() -> Dictionary:
	var ids: Array[StringName] = []
	for record_value in fish_records:
		if not record_value is Dictionary:
			return {"ok": false, "error": &"invalid_profile"}
		var record: Dictionary = record_value
		var fish_id: StringName = record.get("fish_id", &"")
		if fish_id == &"":
			return {"ok": false, "error": &"empty_fish_id"}
		if fish_id in ids:
			return {"ok": false, "error": &"duplicate_fish_id"}
		ids.append(fish_id)
		if record.get("shape", &"") not in VALID_SHAPES:
			return {"ok": false, "error": &"unsupported_shape"}
		var model_scale := float(record.get("model_scale", 0.0))
		if not is_finite(model_scale) or model_scale <= 0.0:
			return {"ok": false, "error": &"invalid_model_scale"}
		var display_scale := float(record.get("display_scale", 0.0))
		if not is_finite(display_scale) or display_scale <= 0.0:
			return {"ok": false, "error": &"invalid_display_scale"}
		if not record.get("icon_offset", null) is Vector3:
			return {"ok": false, "error": &"invalid_icon_offset"}
		for color_key in COLOR_KEYS:
			if not record.get(color_key, null) is Color:
				return {"ok": false, "error": &"invalid_color"}
		var replacement: Variant = record.get("replacement_scene", null)
		if replacement != null and not replacement is PackedScene:
			return {"ok": false, "error": &"invalid_replacement_scene"}
	ids.sort_custom(func(left: StringName, right: StringName) -> bool:
		return String(left) < String(right))
	if ids != DEMO_FISH_IDS:
		return {"ok": false, "error": &"incomplete_demo_coverage"}
	return {"ok": true}


func fish_ids() -> Array[StringName]:
	if not validate().ok:
		return []
	var result: Array[StringName] = []
	for record in fish_records:
		result.append(record.fish_id)
	result.sort_custom(func(left: StringName, right: StringName) -> bool:
		return String(left) < String(right))
	return result


func profile(fish_id: StringName) -> Dictionary:
	if not validate().ok:
		return {"ok": false, "error": &"invalid_catalog"}
	for record in fish_records:
		if record.fish_id == fish_id:
			return {"ok": true, "value": record.duplicate(true)}
	return {"ok": false, "error": &"unknown_fish_id"}
