@tool
extends EditorPlugin

const TramaEditorScript := preload("res://addons/trama/editor/trama_editor.gd")

var _editor: Control


func _enter_tree() -> void:
	_editor = TramaEditorScript.new()
	_editor.name = "TramaEditor"
	_editor.undo_redo = get_undo_redo()
	EditorInterface.get_editor_main_screen().add_child(_editor)
	_make_visible(false)


func _exit_tree() -> void:
	if _editor:
		_editor.queue_free()
		_editor = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if _editor:
		_editor.visible = visible


func _get_plugin_name() -> String:
	return "Trama"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("GraphEdit", "EditorIcons")


func _handles(object: Object) -> bool:
	return object is JSON and object.data is Dictionary and object.data.get("format", "") == TramaStory.FORMAT


func _edit(object: Object) -> void:
	if object is JSON and _editor and object.resource_path != "":
		_editor.open_story(object.resource_path)


func _save_external_data() -> void:
	if _editor:
		_editor.save_if_possible()
