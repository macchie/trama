@tool
extends VBoxContainer
## Trama main-screen editor: toolbar, story graph and side panel.
## Every change is recorded as a story snapshot in Godot's undo history.

const NodeBuilder := preload("res://addons/trama/editor/trama_node_builder.gd")
const SidePanel := preload("res://addons/trama/editor/trama_side_panel.gd")
const PreviewPanel := preload("res://addons/trama/editor/trama_preview_panel.gd")
const RoutesPanel := preload("res://addons/trama/editor/trama_routes_panel.gd")
const MoodsPanel := preload("res://addons/trama/editor/trama_moods_panel.gd")
const MoodControls := preload("res://addons/trama/editor/trama_mood_controls.gd")
const AtmoPreview := preload("res://addons/trama/editor/trama_atmosphere_preview.gd")
const CharactersPanel := preload("res://addons/trama/editor/trama_characters_panel.gd")
const SoundsPanel := preload("res://addons/trama/editor/trama_sounds_panel.gd")

const PLAYER_SCENE := "res://addons/trama/runtime/trama_player.tscn"
const DEBUG_PATH := "res://.godot/trama_debug.json"
const ADD_TYPES := ["scene", "choice", "branch", "set", "jump", "call", "return", "end"]
const MENU_FRAME := 100
const MENU_DETACH := 101

signal story_changed
signal selection_changed(id: String)

var undo_redo: EditorUndoRedoManager
var story: TramaStory
var builder
var side

var _snapshot: Dictionary = {}
var _dirty := false
var _restoring := false
var _graph: GraphEdit
var _path_label: Label
var _status: Label
var _find: LineEdit
var _find_hits: Array = []
var _find_i := -1
var _add_menu: PopupMenu
var _open_dialog: EditorFileDialog
var _save_dialog: EditorFileDialog
var _confirm: ConfirmationDialog
var _text_open: EditorFileDialog
var _text_save: EditorFileDialog
var _info: AcceptDialog
var _input_dialog: ConfirmationDialog
var _input_label: Label
var _input_edit: LineEdit
var _input_action: Callable
var _export_thread: Thread
var _confirm_action: Callable
var _validate_timer: Timer
var _problems_by_node: Dictionary = {}
var _menu_pos := Vector2.ZERO
var _pending_from := []
var _play_after_save := false
var _play_from_after_save := ""
var _story_cache: Dictionary = {}
var _selected := ""
var _coverage := {}  # node id -> true while the preview runs
var _coverage_current := ""
var preview
var routes
var moods
var characters
var sounds

static var _clipboard: Array = []


func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	builder = NodeBuilder.new(self)
	_build_toolbar()
	var split := HSplitContainer.new()
	split.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(split)
	_build_graph(split)
	side = SidePanel.new()
	side.setup(self)
	split.add_child(side)
	preview = PreviewPanel.new()
	preview.setup(self)
	side.add_panel(preview, "Preview")
	routes = RoutesPanel.new()
	routes.setup(self)
	side.add_panel(routes, "Routes")
	moods = MoodsPanel.new()
	moods.setup(self)
	side.add_panel(moods, "Moods")
	characters = CharactersPanel.new()
	characters.setup(self)
	side.add_panel(characters, "Characters")
	sounds = SoundsPanel.new()
	sounds.setup(self)
	side.add_panel(sounds, "Sounds")
	split.split_offset = -40
	_status = Label.new()
	_status.modulate.a = 0.75
	add_child(_status)
	_build_dialogs()
	_validate_timer = Timer.new()
	_validate_timer.one_shot = true
	_validate_timer.wait_time = 0.35
	_validate_timer.timeout.connect(_run_validation)
	add_child(_validate_timer)
	_set_story(TramaStory.create_default())


func _shortcut_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and event.ctrl_pressed and event.keycode == KEY_F:
		_find.grab_focus()
		_find.select_all()
		get_viewport().set_input_as_handled()


# --- public API --------------------------------------------------------------------

func save_if_possible() -> void:
	if _dirty and story and story.path != "":
		_save()


func open_story(path: String) -> void:
	var s := TramaStory.load_file(path)
	if s:
		_set_story(s)
	else:
		_set_status("Could not open %s (is it a Trama story?)" % path)


## Records the current story state as one undoable action. Consecutive
## commits with merge=true and the same name collapse into one step.
func commit(action: String, merge := false) -> void:
	if _restoring:
		return
	var before := _snapshot
	var after := story.to_dict().duplicate(true)
	_snapshot = after
	if undo_redo:
		undo_redo.create_action("Trama: " + action, UndoRedo.MERGE_ENDS if merge else UndoRedo.MERGE_DISABLE, self)
		undo_redo.add_do_method(self, "_restore", after)
		undo_redo.add_undo_method(self, "_restore", before)
		undo_redo.commit_action(false)
	_mark_dirty()
	_validate_timer.start()
	story_changed.emit()


func _restore(snap: Dictionary) -> void:
	_restoring = true
	var path := story.path
	story = TramaStory.from_dict(snap.duplicate(true))
	story.path = path
	_snapshot = snap
	_rebuild_all()
	_restoring = false
	_mark_dirty()
	story_changed.emit()


func rebuild_node(id: String) -> void:
	if not story.nodes.has(id):
		return
	var old := _graph.get_node_or_null(NodePath(id))
	var was_selected: bool = old != null and old.selected
	if old:
		_graph.remove_child(old)
		old.queue_free()
	var gn := _create_graph_node(story.nodes[id])
	gn.selected = was_selected
	for f in story.frames:
		if f["nodes"].has(id):
			_graph.attach_graph_element_to_frame(id, f["id"])
	_refresh_connections()
	_apply_badges()


func refresh_preview(id: String) -> void:
	var gn := _graph.get_node_or_null(NodePath(id))
	if gn and gn.has_node("Preview"):
		builder.update_preview(gn.get_node("Preview"), story.nodes[id])
	if gn and gn.has_node("Atmosphere"):
		builder.update_atmosphere(gn.get_node("Atmosphere"), story.nodes[id])


func variables_changed() -> void:
	var sid := story.get_start_id()
	if sid != "":
		rebuild_node.call_deferred(sid)
	_validate_timer.start()


func focus_node(id: String) -> void:
	var gn := _graph.get_node_or_null(NodePath(id))
	if gn == null:
		return
	for c in _graph.get_children():
		if c is GraphElement:
			c.selected = false
	gn.selected = true
	_graph.scroll_offset = gn.position_offset * _graph.zoom - (_graph.size - gn.size * _graph.zoom) * 0.5
	_select(id)


func selected_ids() -> Array:
	var out := []
	for c in _graph.get_children():
		if c is GraphNode and c.selected:
			out.append(String(c.name))
	return out


func find_stories(dir := "res://", out: Array = []) -> Array:
	var da := DirAccess.open(dir)
	if da == null:
		return out
	for f in da.get_files():
		var p := dir.path_join(f)
		if TramaStory.is_story_file(p):
			out.append(p)
	for sub in da.get_directories():
		if not sub.begins_with("."):
			find_stories(dir.path_join(sub), out)
	return out


func resolve_story(p: String) -> TramaStory:
	if p == "" or p == story.path:
		return story
	if not FileAccess.file_exists(p):
		return null
	var mt := FileAccess.get_modified_time(p)
	var c = _story_cache.get(p)
	if c == null or c[0] != mt:
		c = [mt, TramaStory.load_file(p)]
		_story_cache[p] = c
	return c[1]


## Side panel hook: timed choices.
func build_choice_extras(d: Dictionary, box: VBoxContainer) -> void:
	var g := GridContainer.new()
	g.columns = 2
	box.add_child(g)
	var l := Label.new()
	l.text = "Time limit (s)"
	g.add_child(l)
	var sb := SpinBox.new()
	sb.min_value = 0
	sb.max_value = 120
	sb.step = 0.5
	sb.value = d.get("timeout", 0.0)
	sb.tooltip_text = "0 = no time limit"
	g.add_child(sb)
	var l2 := Label.new()
	l2.text = "When time runs out"
	g.add_child(l2)
	var ob := OptionButton.new()
	for i in d["options"].size():
		ob.add_item("%d. %s" % [i + 1, str(d["options"][i].get("text", "")).left(30)])
	ob.select(clampi(int(d.get("timeout_option", 0)), 0, max(0, d["options"].size() - 1)))
	ob.disabled = d.get("timeout", 0.0) <= 0.0
	g.add_child(ob)
	sb.value_changed.connect(func(x):
		d["timeout"] = x
		ob.disabled = x <= 0.0
		commit("Set choice time limit", true))
	ob.item_selected.connect(func(i):
		d["timeout_option"] = i
		commit("Set timeout option"))


## Mood presets were edited in the Moods tab: refresh pickers and checks.
func moods_changed() -> void:
	for d in story.nodes.values():
		if d["type"] == "scene":
			rebuild_node(d["id"])
	_validate_timer.start()


## Side panel hook: the scene's Atmosphere editor. Start from a mood (or
## keep the previous scene's atmosphere), then override any setting; changed
## settings are marked and resettable; live preview; save as a new mood.
func build_scene_extras(d: Dictionary, box: VBoxContainer) -> void:
	if not d.has("mood_override"):
		d["mood_override"] = {}
	var ov: Dictionary = d["mood_override"]
	var kind: String = d.get("type", "scene")
	var head := Label.new()
	head.text = {"start": "TITLE SCREEN ATMOSPHERE", "end": "ENDING & CREDITS ATMOSPHERE"}.get(kind, "ATMOSPHERE")
	head.modulate.a = 0.6
	box.add_child(head)

	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	var ml := Label.new()
	ml.text = "Mood"
	grid.add_child(ml)
	var mood_pick := OptionButton.new()
	mood_pick.size_flags_horizontal = SIZE_EXPAND_FILL
	mood_pick.add_item({"start": "(default: calm)", "end": "(keep the last scene's)"}.get(kind, "(keep current: add to the previous scene)"))
	var names := TramaMoods.names()
	for n in names:
		mood_pick.add_item(n)
	mood_pick.select(names.find(d.get("mood", "")) + 1)
	grid.add_child(mood_pick)
	var tl := Label.new()
	tl.text = "Transition"
	grid.add_child(tl)
	var trans := SpinBox.new()
	trans.min_value = -1.0
	trans.max_value = 20.0
	trans.step = 0.1
	trans.value = float(d.get("transition", -1.0))
	trans.suffix = "s"
	trans.tooltip_text = "Seconds for the background, music and effects to change into this scene's atmosphere. -1 = default (about 1.5 s); 0 = cut."
	trans.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_child(trans)

	var summary := Label.new()
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.modulate.a = 0.75
	box.add_child(summary)
	var bar := HBoxContainer.new()
	box.add_child(bar)
	var reset_all := Button.new()
	reset_all.text = "Reset all"
	reset_all.tooltip_text = "Remove every scene override: back to the mood as it is"
	bar.add_child(reset_all)
	var save_as := Button.new()
	save_as.text = "Save as new mood…"
	save_as.tooltip_text = "Turn the mood + these overrides into a reusable project mood"
	bar.add_child(save_as)
	var preview = AtmoPreview.new(110.0)
	box.add_child(preview)
	var controls := VBoxContainer.new()
	box.add_child(controls)

	var base_mood := func() -> String:
		return d.get("mood", "") if d.get("mood", "") != "" else "calm"
	var effective := func() -> Dictionary:
		return TramaMoods.get_preset(base_mood.call(), ov)
	var refresh := func():
		var n := ov.size()
		var what: String = {"start": "the title screen", "end": "this ending"}.get(kind, "this scene")
		if d.get("mood", "") == "" and kind == "start":
			summary.text = "Calm" + (", with %d setting%s changed." % [n, "" if n == 1 else "s"] if n > 0 else ".")
		elif d.get("mood", "") == "":
			summary.text = ("Keeps the %s atmosphere" % ("last scene's" if kind == "end" else "previous scene's")
				+ (", changing %d setting%s." % [n, "" if n == 1 else "s"] if n > 0 else " unchanged.")
				+ " Preview shown on top of 'calm'.")
		else:
			summary.text = "Mood '%s'%s." % [d["mood"], " with %d setting%s changed for %s" % [n, "" if n == 1 else "s", what] if n > 0 else ", unchanged"]
		reset_all.disabled = n == 0
		preview.show_preset(effective.call())
		refresh_preview(d["id"])
	var build_controls := func():
		for c in controls.get_children():
			c.queue_free()
		var base := TramaMoods.get_preset(base_mood.call())
		MoodControls.build(controls,
			func(k): return TramaMoods.get_dotted(effective.call(), k),
			func(k, v):
				if MoodsPanel._same(v, TramaMoods.get_dotted(base, k)) and d.get("mood", "") != "":
					ov.erase(k)
				else:
					ov[k] = TramaMoods.to_json_value(v)
				if k in ["bg.overlay", "bg.overlay2"] and v != "none" and float(TramaMoods.get_dotted(effective.call(), k + "_amount")) < 0.05:
					ov[k + "_amount"] = 0.5  # an overlay at 0 would be invisible
					side.show_node.call_deferred(d["id"])
				commit("Scene atmosphere " + k, true)
				refresh.call(),
			func(k): return ov.has(k),
			func(k):
				ov.erase(k)
				commit("Reset " + k)
				refresh.call())
	mood_pick.item_selected.connect(func(i):
		d["mood"] = "" if i == 0 else names[i - 1]
		commit("Change mood")
		rebuild_node(d["id"])
		build_controls.call()
		refresh.call())
	trans.value_changed.connect(func(x):
		d["transition"] = x
		commit("Scene transition", true))
	reset_all.pressed.connect(func():
		ov.clear()
		commit("Reset scene atmosphere")
		build_controls.call()
		refresh.call())
	save_as.pressed.connect(func():
		_ask("Save this scene's atmosphere as a new mood. Name:", "", func(name):
			var n: String = moods._create_mood(name, base_mood.call(), ov)
			if n == "":
				_show_info("That name is empty or already used.")
				return
			d["mood"] = n
			ov.clear()
			commit("Save atmosphere as mood")
			rebuild_node(d["id"])
			side.show_node.call_deferred(d["id"])))
	build_controls.call()
	refresh.call()


## Called by the preview: dims nodes that haven't been visited yet.
func set_coverage(visited: Dictionary, current: String) -> void:
	_coverage = visited
	_coverage_current = current
	_apply_badges()


func clear_coverage() -> void:
	_coverage = {}
	_coverage_current = ""
	_apply_badges()


func find_frame(id: String) -> Dictionary:
	for f in story.frames:
		if f["id"] == id:
			return f
	return {}


func refresh_frame(id: String) -> void:
	var gf := _graph.get_node_or_null(NodePath(id))
	var f := find_frame(id)
	if gf and f != {}:
		gf.title = f.get("title", "")
		gf.tint_color = Color(f.get("color", "#3a4a5a"))


# --- UI ----------------------------------------------------------------------------

func _build_toolbar() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(_tool_button("New", "New", _on_new))
	bar.add_child(_tool_button("Open…", "Load", func(): _open_dialog.popup_centered_ratio(0.6)))
	bar.add_child(_tool_button("Save", "Save", _save))
	bar.add_child(_tool_button("Save As…", "Save", func(): _save_dialog.popup_centered_ratio(0.6)))
	var story_menu := MenuButton.new()
	story_menu.text = "Story"
	story_menu.flat = false
	var sm := story_menu.get_popup()
	sm.add_item("Import From Text…", 0)
	sm.add_item("Export As Text…", 1)
	sm.add_separator()
	sm.add_item("Export Translations (CSV)…", 2)
	sm.add_item("Story Language…", 3)
	sm.add_item("Library Description…", 5)
	sm.add_item("Library Cover Image…", 6)
	sm.add_item("Credits…", 7)
	sm.add_separator()
	sm.add_item("Export Web Build", 4)
	sm.id_pressed.connect(_on_story_menu)
	bar.add_child(story_menu)
	bar.add_child(VSeparator.new())
	var add := MenuButton.new()
	add.text = "Add Node"
	add.flat = false
	_fill_add_menu(add.get_popup())
	add.get_popup().id_pressed.connect(func(i):
		_pending_from = []
		_menu_pos = _center_offset()
		_on_add_menu(i))
	bar.add_child(add)
	bar.add_child(VSeparator.new())
	_find = LineEdit.new()
	_find.placeholder_text = "Find node or text (Ctrl+F)"
	_find.custom_minimum_size.x = 220
	_find.clear_button_enabled = true
	_find.text_changed.connect(func(_t): _find_hits = [])
	_find.text_submitted.connect(func(_t): _find_next())
	bar.add_child(_find)
	bar.add_child(VSeparator.new())
	bar.add_child(_tool_button("Check", "StatusSuccess", _on_check))
	bar.add_child(_tool_button("Play", "Play", _on_play.bind(false)))
	bar.add_child(_tool_button("Play From Selected", "PlayStart", _on_play.bind(true)))
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_path_label = Label.new()
	bar.add_child(_path_label)


func _fill_add_menu(pm: PopupMenu) -> void:
	pm.clear()
	for i in ADD_TYPES.size():
		pm.add_item(NodeBuilder.TYPE_LABELS[ADD_TYPES[i]].capitalize(), i)
	pm.add_separator()
	pm.add_item("Comment Frame", MENU_FRAME)
	pm.add_item("Detach Selected From Frame", MENU_DETACH)


func _tool_button(text: String, icon: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	if has_theme_icon(icon, "EditorIcons"):
		b.icon = get_theme_icon(icon, "EditorIcons")
	b.pressed.connect(func(): cb.call())
	return b


func _build_graph(parent: Control) -> void:
	_graph = GraphEdit.new()
	_graph.size_flags_vertical = SIZE_EXPAND_FILL
	_graph.size_flags_horizontal = SIZE_EXPAND_FILL
	_graph.right_disconnects = true
	_graph.minimap_enabled = true
	_graph.connection_request.connect(_on_connect)
	_graph.disconnection_request.connect(_on_disconnect)
	_graph.delete_nodes_request.connect(_on_delete)
	_graph.popup_request.connect(_on_popup_request)
	_graph.connection_to_empty.connect(_on_connection_to_empty)
	_graph.copy_nodes_request.connect(_on_copy)
	_graph.cut_nodes_request.connect(_on_cut)
	_graph.paste_nodes_request.connect(_on_paste)
	_graph.duplicate_nodes_request.connect(_on_duplicate)
	_graph.end_node_move.connect(_on_end_move)
	_graph.node_selected.connect(func(n): _select(String(n.name)))
	_graph.node_deselected.connect(func(_n): _check_deselect.call_deferred())
	_graph.graph_elements_linked_to_frame_request.connect(_on_link_to_frame)
	parent.add_child(_graph)

	_add_menu = PopupMenu.new()
	_fill_add_menu(_add_menu)
	_add_menu.id_pressed.connect(_on_add_menu)
	_add_menu.popup_hide.connect(func(): _clear_pending.call_deferred())
	add_child(_add_menu)


func _build_dialogs() -> void:
	_open_dialog = EditorFileDialog.new()
	_open_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_open_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_open_dialog.add_filter("*.json", "Trama Story")
	_open_dialog.file_selected.connect(func(p): _ask_discard(open_story.bind(p)))
	add_child(_open_dialog)
	_save_dialog = EditorFileDialog.new()
	_save_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_save_dialog.add_filter("*.json", "Trama Story")
	_save_dialog.file_selected.connect(_on_save_as)
	add_child(_save_dialog)
	_text_open = EditorFileDialog.new()
	_text_open.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_text_open.access = EditorFileDialog.ACCESS_RESOURCES
	_text_open.add_filter("*.txt", "Trama text story")
	_text_open.file_selected.connect(_import_text)
	add_child(_text_open)
	_text_save = EditorFileDialog.new()
	_text_save.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_text_save.access = EditorFileDialog.ACCESS_RESOURCES
	_text_save.add_filter("*.txt", "Trama text story")
	_text_save.file_selected.connect(_export_text)
	add_child(_text_save)
	_info = AcceptDialog.new()
	_info.title = "Trama"
	add_child(_info)
	_input_dialog = ConfirmationDialog.new()
	var iv := VBoxContainer.new()
	_input_label = Label.new()
	_input_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_input_label.custom_minimum_size.x = 420
	iv.add_child(_input_label)
	_input_edit = LineEdit.new()
	iv.add_child(_input_edit)
	_input_dialog.add_child(iv)
	_input_dialog.confirmed.connect(func(): _input_action.call(_input_edit.text))
	add_child(_input_dialog)
	_confirm = ConfirmationDialog.new()
	_confirm.dialog_text = "Discard unsaved changes?"
	_confirm.confirmed.connect(func(): _confirm_action.call())
	add_child(_confirm)


# --- story <-> graph ---------------------------------------------------------------

func _set_story(s: TramaStory) -> void:
	story = s
	_coverage = {}
	_coverage_current = ""
	if preview:
		preview.reset()
	_snapshot = story.to_dict().duplicate(true)
	_selected = ""
	_rebuild_all()
	_dirty = false
	_update_path_label()
	story_changed.emit()


func _rebuild_all() -> void:
	for c in _graph.get_children():
		if c is GraphElement:
			_graph.remove_child(c)
			c.queue_free()
	for f in story.frames:
		_create_frame(f)
	for d in story.nodes.values():
		_create_graph_node(d)
	for f in story.frames:
		for nid in f["nodes"]:
			if story.nodes.has(nid):
				_graph.attach_graph_element_to_frame(nid, f["id"])
	_refresh_connections()
	if _selected != "" and not story.nodes.has(_selected) and find_frame(_selected) == {}:
		_selected = ""
	side.refresh_all()
	_run_validation()


func _create_graph_node(d: Dictionary) -> GraphNode:
	var gn: GraphNode = builder.build(d)
	_graph.add_child(gn)
	return gn


func _create_frame(f: Dictionary) -> GraphFrame:
	var gf := GraphFrame.new()
	gf.name = f["id"]
	gf.title = f.get("title", "")
	gf.position_offset = TramaStory.get_pos(f)
	gf.tint_color_enabled = true
	gf.tint_color = Color(f.get("color", "#3a4a5a"))
	gf.autoshrink_enabled = true
	gf.custom_minimum_size = Vector2(240, 120)
	_graph.add_child(gf)
	return gf


func _refresh_connections() -> void:
	_graph.clear_connections()
	for d in story.nodes.values():
		for p in TramaStory.out_count(d):
			var target := TramaStory.get_out(d, p)
			if target != "" and story.nodes.has(target):
				_graph.connect_node(d["id"], p, target, 0)


func _add_node(type: String, offset: Vector2) -> Dictionary:
	var d := story.add_node(type, offset.snapped(Vector2(20, 20)))
	var gn := _create_graph_node(d)
	for c in _graph.get_children():
		if c is GraphElement:
			c.selected = false
	gn.selected = true
	_select(d["id"])
	return d


func _select(id: String) -> void:
	_selected = id
	side.show_node(id)
	selection_changed.emit(id)


func _check_deselect() -> void:
	for c in _graph.get_children():
		if c is GraphElement and c.selected:
			return
	_select("")


# --- validation --------------------------------------------------------------------

func _run_validation() -> void:
	var problems := story.validate(resolve_story)
	_problems_by_node = {}
	for p in problems:
		if p["node"] != "":
			if not _problems_by_node.has(p["node"]):
				_problems_by_node[p["node"]] = []
			_problems_by_node[p["node"]].append(p["msg"])
	_apply_badges()
	side.set_problems(problems)
	var words := 0
	for d in story.nodes.values():
		words += SidePanel._words_in_node(d)
	_set_status("%d nodes  ·  %d words  ·  %s" % [story.nodes.size(), words,
		"no problems" if problems.is_empty() else "%d problem(s), see the Problems tab" % problems.size()])


func _apply_badges() -> void:
	for c in _graph.get_children():
		if not (c is GraphNode) or not story.nodes.has(String(c.name)):
			continue
		var id := String(c.name)
		var d: Dictionary = story.nodes[id]
		var msgs: Array = _problems_by_node.get(id, [])
		var mark := ""
		if id == _coverage_current:
			mark = "current"
		elif _coverage.has(id):
			mark = "visited"
		builder.style(c, NodeBuilder.TYPE_COLORS.get(d["type"], Color.GRAY), not msgs.is_empty(), mark)
		var base := "%s   %s" % [NodeBuilder.TYPE_LABELS.get(d["type"], d["type"]), id]
		if not msgs.is_empty():
			base = "⚠ " + base
		elif mark != "":
			base = ("▶ " if mark == "current" else "✓ ") + base
		c.title = base
		c.tooltip_text = "\n".join(PackedStringArray(msgs))
		c.modulate = Color.WHITE


# --- graph signals -----------------------------------------------------------------

func _on_connect(from: StringName, from_port: int, to: StringName, _to_port: int) -> void:
	if from == to or not story.nodes.has(String(from)):
		return
	TramaStory.set_out(story.nodes[String(from)], from_port, String(to))
	_refresh_connections()
	commit("Connect")


func _on_disconnect(from: StringName, from_port: int, _to: StringName, _to_port: int) -> void:
	if story.nodes.has(String(from)):
		TramaStory.set_out(story.nodes[String(from)], from_port, "")
	_refresh_connections()
	commit("Disconnect")


func _on_delete(names: Array) -> void:
	var skipped := false
	for n in names:
		var id := String(n)
		var f := find_frame(id)
		if f != {}:
			story.frames.erase(f)
		elif story.nodes.has(id):
			if story.nodes[id]["type"] == "start":
				skipped = true
				continue
			story.remove_node(id)
		else:
			continue
		var el := _graph.get_node_or_null(NodePath(id))
		if el:
			_graph.remove_child(el)
			el.queue_free()
	_refresh_connections()
	commit("Delete")
	_check_deselect()
	if skipped:
		_set_status("The start node can't be deleted.")


func _on_end_move() -> void:
	var changed := false
	for c in _graph.get_children():
		if not (c is GraphElement):
			continue
		var id := String(c.name)
		var data: Dictionary = story.nodes.get(id, find_frame(id))
		if data.is_empty():
			continue
		var p := [c.position_offset.x, c.position_offset.y]
		if data.get("pos") != p:
			data["pos"] = p
			changed = true
	if changed:
		commit("Move")


func _on_popup_request(at: Vector2) -> void:
	_pending_from = []
	_open_add_menu(at)


func _on_connection_to_empty(from: StringName, from_port: int, release: Vector2) -> void:
	_open_add_menu(release)
	_pending_from = [String(from), from_port]


func _open_add_menu(at: Vector2) -> void:
	_menu_pos = (at + _graph.scroll_offset) / _graph.zoom
	_add_menu.popup(Rect2i(Vector2i(_graph.get_screen_position() + at), Vector2i.ZERO))


func _on_add_menu(i: int) -> void:
	if i == MENU_FRAME:
		_add_frame(_menu_pos)
		return
	if i == MENU_DETACH:
		_detach_selected()
		return
	var d := _add_node(ADD_TYPES[i], _menu_pos)
	if _pending_from.size() == 2 and story.nodes.has(_pending_from[0]):
		TramaStory.set_out(story.nodes[_pending_from[0]], _pending_from[1], d["id"])
		_refresh_connections()
	_pending_from = []
	commit("Add " + ADD_TYPES[i])


func _clear_pending() -> void:
	_pending_from = []


func _center_offset() -> Vector2:
	return (_graph.scroll_offset + _graph.size * 0.5) / _graph.zoom - Vector2(150, 80)


# --- frames ------------------------------------------------------------------------

func _add_frame(at: Vector2) -> void:
	var i := 1
	while find_frame("frame_%d" % i) != {}:
		i += 1
	var sel := selected_ids()
	var f := {"id": "frame_%d" % i, "title": "Chapter", "color": "#3a4a5a", "pos": [at.x, at.y], "nodes": []}
	story.frames.append(f)
	_create_frame(f)
	for id in sel:
		_attach(id, f["id"])
	commit("Add frame")
	_select(f["id"])


func _attach(node_id: String, frame_id: String) -> void:
	for f in story.frames:
		f["nodes"].erase(node_id)
	find_frame(frame_id)["nodes"].append(node_id)
	_graph.attach_graph_element_to_frame(node_id, frame_id)


func _on_link_to_frame(elements: Array, frame: StringName) -> void:
	for e in elements:
		if story.nodes.has(String(e)):
			_attach(String(e), String(frame))
	commit("Group into frame")


func _detach_selected() -> void:
	for id in selected_ids():
		for f in story.frames:
			if f["nodes"].has(id):
				f["nodes"].erase(id)
				_graph.detach_graph_element_from_frame(id)
	commit("Detach from frame")


# --- clipboard ---------------------------------------------------------------------

func _on_copy() -> void:
	_clipboard = []
	for id in selected_ids():
		if story.nodes[id]["type"] != "start":
			_clipboard.append(story.nodes[id].duplicate(true))
	_set_status("Copied %d node(s)." % _clipboard.size())


func _on_cut() -> void:
	_on_copy()
	_on_delete(selected_ids())


func _on_paste() -> void:
	var at := (_graph.get_local_mouse_position() + _graph.scroll_offset) / _graph.zoom
	_paste_at(at)


func _on_duplicate() -> void:
	_on_copy()
	if _clipboard.is_empty():
		return
	var origin := TramaStory.get_pos(_clipboard[0])
	_paste_at(origin + Vector2(40, 40))


func _paste_at(at: Vector2) -> void:
	if _clipboard.is_empty():
		return
	var origin := TramaStory.get_pos(_clipboard[0])
	for d in _clipboard:
		origin = origin.min(TramaStory.get_pos(d))
	var id_map := {}
	var created := []
	for src in _clipboard:
		var d: Dictionary = src.duplicate(true)
		var new_id := story._new_id(d["type"])
		id_map[src["id"]] = new_id
		d["id"] = new_id
		var p := TramaStory.get_pos(src) - origin + at
		d["pos"] = [p.x, p.y]
		for l in d.get("lines", []):
			l["id"] = story._unique_sub_id()
		for o in d.get("options", []):
			o["id"] = story._unique_sub_id()
		story.nodes[new_id] = d
		created.append(d)
	for d in created:
		for port in TramaStory.out_count(d):
			var t := TramaStory.get_out(d, port)
			TramaStory.set_out(d, port, id_map.get(t, ""))
		if d["type"] in ["jump", "call"] and d.get("story", "") == "" and id_map.has(d.get("target", "")):
			d["target"] = id_map[d["target"]]
	for c in _graph.get_children():
		if c is GraphElement:
			c.selected = false
	for d in created:
		_create_graph_node(d).selected = true
	_refresh_connections()
	commit("Paste")


# --- search ------------------------------------------------------------------------

func _find_next() -> void:
	var q := _find.text.strip_edges().to_lower()
	if q == "":
		return
	if _find_hits.is_empty():
		var ids := story.nodes.keys()
		ids.sort()
		for id in ids:
			if _node_text(story.nodes[id]).to_lower().find(q) != -1:
				_find_hits.append(id)
		_find_i = -1
	if _find_hits.is_empty():
		_set_status("No match for \"%s\"." % _find.text)
		return
	_find_i = (_find_i + 1) % _find_hits.size()
	focus_node(_find_hits[_find_i])
	_set_status("Match %d of %d  (Enter for next)" % [_find_i + 1, _find_hits.size()])


static func _node_text(d: Dictionary) -> String:
	var parts := PackedStringArray([d["id"], str(d.get("title", "")), str(d.get("prompt", "")),
		str(d.get("cond", "")), str(d.get("code", "")), str(d.get("text", "")), str(d.get("target", ""))])
	for l in d.get("lines", []):
		parts.append(l["text"])
	for o in d.get("options", []):
		parts.append(str(o.get("text", "")) + " " + str(o.get("cond", "")))
	return "\n".join(parts)


# --- toolbar actions ---------------------------------------------------------------

func _on_new() -> void:
	_ask_discard(func(): _set_story(TramaStory.create_default()))


func _ask_discard(action: Callable) -> void:
	if not _dirty:
		action.call()
		return
	_confirm_action = action
	_confirm.popup_centered()


func _save() -> void:
	if story.path == "":
		_save_dialog.current_file = story.get_title().to_snake_case() + ".json"
		_save_dialog.popup_centered_ratio(0.6)
		return
	var err := story.save_file()
	if err != OK:
		_set_status("Save failed: %s" % error_string(err))
		return
	_dirty = false
	_update_path_label()
	_set_status("Saved " + story.path)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().update_file(story.path)
	if _play_after_save:
		_play_after_save = false
		_launch(_play_from_after_save)


func _on_save_as(path: String) -> void:
	story.path = path
	_save()
	EditorInterface.get_resource_filesystem().scan()


func _on_check() -> void:
	_run_validation()
	side.focus_problems()


func _on_play(from_selected: bool) -> void:
	var start := ""
	if from_selected:
		var sel := selected_ids()
		if sel.is_empty():
			_set_status("Select a node first.")
			return
		start = sel[0]
	if story.path == "":
		_play_after_save = true
		_play_from_after_save = start
		_save()
		return
	if _dirty:
		_save()
	_launch(start)


## Extra launch options (e.g. variable overrides) can be merged in by panels.
var launch_options: Dictionary = {}


func _launch(start: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot"))
	var f := FileAccess.open(DEBUG_PATH, FileAccess.WRITE)
	var data := {"story": story.path, "start": start}
	data.merge(launch_options)
	f.store_string(JSON.stringify(data))
	f.close()
	EditorInterface.play_custom_scene(PLAYER_SCENE)


# --- story menu: text, translations, web ------------------------------------------------

func _on_story_menu(id: int) -> void:
	match id:
		0:
			_text_open.popup_centered_ratio(0.6)
		1:
			_text_save.current_path = (story.path.get_basename() if story.path != "" else "res://story") + ".txt"
			_text_save.popup_centered_ratio(0.6)
		2:
			if story.path == "":
				_show_info("Save the story first.")
				return
			_ask("Export every visible string (this story and the chapters it reaches) to a translation CSV next to the story. Existing translations are kept.\n\nTarget languages (locale codes, comma separated):", "it, fr, de", _export_translations)
		3:
			_ask("Language this story is written in (locale code). Players using this language see the original text; others see translations when available.", story.locale, func(t):
				story.locale = t.strip_edges() if t.strip_edges() != "" else "en"
				commit("Set story language"))
		4:
			_export_web()
		5:
			_ask("A short description shown on this story's card in a story library (TramaLibrary). One or two sentences.", story.description, func(t):
				story.description = t.strip_edges()
				commit("Set library description"))
		7:
			# the credits are edited on the Start node, with the title screen's mood
			var sid := story.get_start_id()
			_select(sid)
			side.current_tab = 0
		6:
			_ask("Cover image for this story's card in a story library (a res:// path to a PNG, JPG or WebP; about 3:2). Leave empty for a generated cover.", story.cover, func(t):
				var p: String = str(t).strip_edges()
				if p != "" and not ResourceLoader.exists(p):
					_show_info("No image at %s." % p)
					return
				story.cover = p
				commit("Set library cover"))


func _import_text(path: String) -> void:
	var res := TramaTextFormat.import_text(FileAccess.get_file_as_string(path), story)
	var s: TramaStory = res["story"]
	s.path = story.path
	story = s
	_rebuild_all()
	commit("Import text")
	var msg := "Imported %d nodes from %s." % [s.nodes.size(), path.get_file()]
	if not res["errors"].is_empty():
		msg += "\n\n%d warning(s):\n• %s" % [res["errors"].size(), "\n• ".join(PackedStringArray(res["errors"]))]
	_show_info(msg + "\n\nCtrl+Z undoes the import.")


func _export_text(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_show_info("Can't write " + path)
		return
	f.store_string(TramaTextFormat.export_text(story))
	f.close()
	_set_status("Exported text to " + path)


func _export_translations(locales_text: String) -> void:
	if _dirty:
		_save()
	var stories := [story]
	var seen := {story.path: true}
	var queue := [story]
	while not queue.is_empty():
		var s: TramaStory = queue.pop_back()
		for d in s.nodes.values():
			var p := str(d.get("story", ""))
			if d["type"] in ["jump", "call"] and p != "" and not seen.has(p):
				seen[p] = true
				var sub := resolve_story(p)
				if sub:
					stories.append(sub)
					queue.append(sub)
	var csv := story.path.get_basename() + "_translations.csv"
	var locales := PackedStringArray()
	for l in locales_text.split(","):
		if l.strip_edges() != "":
			locales.append(l.strip_edges())
	var res := TramaI18n.export_csv(stories, csv, locales)
	if res.has("error"):
		_show_info(res["error"])
		return
	TramaI18n.register(csv, res["locales"], story.locale)
	EditorInterface.get_resource_filesystem().scan()
	_show_info("Wrote %d strings to %s (%d new, %d changed since last export).\n\nFill in the language columns (any spreadsheet app works), save, and Godot imports them automatically. Rows marked \"changed\" in _status need a new translation.\n\nThe translations are registered in Project Settings, and players can pick a language in the game's Settings." % [res["rows"], csv, res["new"], res["changed"]])


func _export_web() -> void:
	if story.path == "":
		_show_info("Save the story first.")
		return
	if _export_thread and _export_thread.is_alive():
		_show_info("An export is already running.")
		return
	if _dirty:
		_save()
	_ensure_web_preset()
	var out := ProjectSettings.globalize_path("res://build/web/index.html")
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	_set_status("Exporting web build… (this can take a minute)")
	_export_thread = Thread.new()
	_export_thread.start(func():
		var output := []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--export-release", "Web", out], output, true)
		_web_done.call_deferred(code, "\n".join(PackedStringArray(output)), out))


func _web_done(code: int, output: String, out: String) -> void:
	_export_thread.wait_to_finish()
	if code == 0 and FileAccess.file_exists(out):
		_set_status("Web build ready: " + out.get_base_dir())
		_show_info("Web build ready in res://build/web/.\n\nUpload the folder's contents as a zip to itch.io (\"HTML\" project), or test it locally with a web server (Godot's Remote Debug ▸ Run in Browser also works).")
		OS.shell_show_in_file_manager(out.get_base_dir())
	else:
		var hint := "\n\nIf the log mentions missing export templates, install them from Editor ▸ Manage Export Templates." if output.find("emplate") != -1 else ""
		_show_info("The web export failed (exit code %d).%s\n\n%s" % [code, hint, output.right(1500)])
		_set_status("Web export failed.")


## Adds a "Web" preset to export_presets.cfg if the project has none.
func _ensure_web_preset() -> void:
	var path := "res://export_presets.cfg"
	var cfg := ConfigFile.new()
	cfg.load(path)
	var n := 0
	while cfg.has_section("preset.%d" % n):
		if cfg.get_value("preset.%d" % n, "platform", "") == "Web":
			return
		n += 1
	var sec := "preset.%d" % n
	cfg.set_value(sec, "name", "Web")
	cfg.set_value(sec, "platform", "Web")
	cfg.set_value(sec, "runnable", true)
	cfg.set_value(sec, "export_filter", "all_resources")
	cfg.set_value(sec, "include_filter", "*.json,*.txt")
	cfg.set_value(sec, "exclude_filter", "tests/*,build/*")
	cfg.set_value(sec, "export_path", "build/web/index.html")
	cfg.set_value(sec + ".options", "variant/thread_support", false)
	cfg.set_value(sec + ".options", "html/canvas_resize_policy", 2)
	cfg.set_value(sec + ".options", "html/focus_canvas_on_start", true)
	cfg.save(path)


func _ask(text: String, value: String, action: Callable) -> void:
	_input_label.text = text
	_input_edit.text = value
	_input_action = action
	_input_dialog.popup_centered()
	_input_edit.grab_focus()


func _show_info(text: String) -> void:
	_info.dialog_text = text
	_info.popup_centered(Vector2i(560, 0))


# --- misc --------------------------------------------------------------------------

func _mark_dirty() -> void:
	if not _dirty:
		_dirty = true
		_update_path_label()


func _update_path_label() -> void:
	var p := story.path if story.path != "" else "(unsaved story)"
	_path_label.text = p + (" *" if _dirty else "")


func _set_status(t: String) -> void:
	_status.text = t
