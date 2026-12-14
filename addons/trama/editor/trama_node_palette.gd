@tool
extends PopupPanel
## "Add" palette of the story graph: a search box over every kind of node,
## each with an icon and a line on what it does. Opens with Tab, a right
## click, or by dropping a connection on empty canvas (the new node comes
## already connected). Type to filter, arrows to move, Enter to add.

signal picked(key: String)

const ENTRIES := [
	["scene", "Scene", "Script", "Text and dialogue the player reads, with its own mood"],
	["choice", "Choice", "Tools", "The player picks one of several options"],
	["branch", "Branch", "AnimationTree", "Goes one way or the other, depending on a condition"],
	["set", "Set variables", "Edit", "Changes variables without showing anything"],
	["end", "Ending", "Favorites", "An ending: epilogue text, then the credits"],
	["jump", "Jump", "ArrowRight", "Goes to another node, or to another story file"],
	["call", "Call", "AnimationTrackList", "Plays another part of the story, then comes back here"],
	["return", "Return", "Back", "Goes back to the node after the last Call"],
	["chapter", "Chapter", "Groups", "A named frame around the selected nodes, to fold and find them"],
	["detach", "Take out of chapter", "Ungroup", "Removes the selected nodes from their chapter"],
]

var _search: LineEdit
var _list: ItemList
var _keys: Array = []
## Keys hidden for this opening (e.g. Return when connecting from a port).
var _exclude: Array = []
var _hint: Label


func _init() -> void:
	var v := VBoxContainer.new()
	add_child(v)
	_hint = Label.new()
	_hint.modulate.a = 0.6
	v.add_child(_hint)
	_search = LineEdit.new()
	_search.placeholder_text = "Add… (type to search)"
	_search.custom_minimum_size.x = 380
	_search.text_changed.connect(func(_t): _fill())
	_search.gui_input.connect(_on_search_key)
	_search.text_submitted.connect(func(_t): _accept())
	v.add_child(_search)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(380, 300)
	_list.item_activated.connect(func(_i): _accept())
	_list.fixed_icon_size = Vector2i(16, 16)
	v.add_child(_list)


## `hint` is a line above the search box ("" for none).
func open_at(screen_pos: Vector2i, hint: String, exclude: Array = []) -> void:
	_exclude = exclude
	_hint.text = hint
	_hint.visible = hint != ""
	_search.text = ""
	_fill()
	reset_size()
	var sz := Vector2i(get_contents_minimum_size()) + Vector2i(12, 12)
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var pos := screen_pos
	pos.x = clampi(pos.x, screen.position.x, screen.end.x - sz.x)
	pos.y = clampi(pos.y, screen.position.y, screen.end.y - sz.y)
	popup(Rect2i(pos, sz))
	_search.grab_focus()


func _fill() -> void:
	_list.clear()
	_keys = []
	var q := _search.text.strip_edges().to_lower()
	var base: Control = get_parent() as Control
	for e in ENTRIES:
		if _exclude.has(e[0]):
			continue
		if q != "" and (e[1] + " " + e[3] + " " + e[0]).to_lower().find(q) == -1:
			continue
		var icon: Texture2D = null
		if base and base.has_theme_icon(e[2], "EditorIcons"):
			icon = base.get_theme_icon(e[2], "EditorIcons")
		var i := _list.add_item("%s  —  %s" % [e[1], e[3]], icon)
		_list.set_item_tooltip(i, e[3])
		_keys.append(e[0])
	if not _keys.is_empty():
		_list.select(0)


func _on_search_key(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed):
		return
	var sel := _list.get_selected_items()
	var i: int = sel[0] if not sel.is_empty() else -1
	if e.keycode == KEY_DOWN or e.keycode == KEY_UP:
		if _keys.is_empty():
			return
		i = wrapi(i + (1 if e.keycode == KEY_DOWN else -1), 0, _keys.size())
		_list.select(i)
		_list.ensure_current_is_visible()
		_search.accept_event()


func _accept() -> void:
	var sel := _list.get_selected_items()
	if sel.is_empty() or sel[0] >= _keys.size():
		return
	var k: String = _keys[sel[0]]
	hide()
	picked.emit(k)
