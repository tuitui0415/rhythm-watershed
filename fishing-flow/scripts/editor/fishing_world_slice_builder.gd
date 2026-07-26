@tool
class_name FishingWorldSliceBuilder
extends EditorScript

const Factory = preload("res://scripts/editor/fishing_world_slice_tree_factory.gd")
const Defaults = preload("res://scripts/editor/fishing_input_map_defaults.gd")


func _run() -> void:
	var editor := get_editor_interface()
	if not editor.get_unsaved_scenes().is_empty():
		push_error("FishingWorldSliceBuilder: save or discard every unsaved scene before generation.")
		return
	if editor.get_edited_scene_root() != null:
		push_error("FishingWorldSliceBuilder: choose Scene > New Scene so the editor is empty, then run again.")
		return
	var built: Dictionary = Factory.build()
	if not built.get("ok", false):
		push_error("FishingWorldSliceBuilder: %s" % built.get("error", &"build_failed"))
		return
	var actions: Dictionary = Defaults.ensure_defaults(true)
	if not actions.get("ok", false):
		built.root.free()
		push_error("FishingWorldSliceBuilder: %s" % actions.get("error", &"input_map_failed"))
		return
	editor.add_root_node(built.root)
	editor.mark_scene_as_unsaved()
	editor.edit_node(built.root)
	print("FishingWorldSliceBuilder: generated an unsaved scene. Inspect it, then save it yourself; suggested path: res://scenes/fishing_world_slice.tscn")
