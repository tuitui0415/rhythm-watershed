@tool
class_name FishPresentationPreviewBuilder
extends EditorScript

const Factory = preload(
	"res://scripts/editor/fish_presentation_preview_tree_factory.gd")


func _run() -> void:
	var editor := EditorInterface
	if not editor.get_unsaved_scenes().is_empty():
		push_error(
			"FishPresentationPreviewBuilder: discard every unsaved scene before generation.")
		return
	if editor.get_edited_scene_root() != null:
		push_error(
			"FishPresentationPreviewBuilder: choose Scene > New Scene, then run again.")
		return
	var built: Dictionary = Factory.build()
	if not built.get("ok", false):
		push_error("FishPresentationPreviewBuilder: %s" % built.get(
			"error", &"build_failed"))
		return
	editor.add_root_node(built.get("root"))
	editor.mark_scene_as_unsaved()
	editor.edit_node(built.get("root"))
	print("FishPresentationPreviewBuilder: generated an in-memory preview.")
