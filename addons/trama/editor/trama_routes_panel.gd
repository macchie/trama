@tool
extends VBoxContainer
## "Routes" tab: runs TramaExplorer over the story and shows reachable
## endings (with the shortest route to each), unreachable endings, options
## that can never appear, nodes never visited and softlocks.

var ed
var _summary: Label
var _tree: Tree


func setup(editor) -> void:
	ed = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	add_child(bar)
	var run := Button.new()
	run.text = "Explore All Routes"
	if has_theme_icon("Search", "EditorIcons"):
		run.icon = get_theme_icon("Search", "EditorIcons")
	run.pressed.connect(explore)
	bar.add_child(run)
	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.text = "Tries every choice in every reachable state, including chapters reached by Jump/Call. Uses the current, unsaved story."
	_summary.modulate.a = 0.8
	add_child(_summary)
	_tree = Tree.new()
	_tree.hide_root = true
	_tree.size_flags_vertical = SIZE_EXPAND_FILL
	_tree.item_activated.connect(_on_activate)
	_tree.item_selected.connect(_on_activate)
	add_child(_tree)


func explore() -> void:
	var t0 := Time.get_ticks_msec()
	var ex := TramaExplorer.new()
	var overrides: Dictionary = ed.launch_options.get("vars", {})
	var rep := ex.explore(ed.story, overrides)
	var ms := Time.get_ticks_msec() - t0
	_tree.clear()
	var root := _tree.create_item()

	var reached: Dictionary = rep["endings"]
	var sec := _section(root, "Endings reached (%d)" % reached.size(), Color(0.55, 0.9, 0.55))
	var keys := reached.keys()
	keys.sort_custom(func(a, b): return reached[a]["choices"] < reached[b]["choices"])
	for k in keys:
		var e: Dictionary = reached[k]
		var parts := String(k).split(":")
		var it := _item(sec, "%s   ·  %d choices, %d words (~%s)" % [e["title"], e["choices"], e["words"], _dur(e["words"])], parts[0], parts[1] if parts.size() > 1 else "")
		var n := 1
		for step in e["path"]:
			_item(it, "%d. %s" % [n, step], "", "").set_custom_color(0, Color(1, 0.75, 0.45))
			n += 1
		it.collapsed = true

	if not rep["unreachable"].is_empty():
		sec = _section(root, "Endings never reached (%d)" % rep["unreachable"].size(), Color(1, 0.45, 0.45))
		for k in rep["unreachable"]:
			var parts := String(k).split(":")
			_item(sec, _label(parts[0], parts[1]), parts[0], parts[1])
	if not rep["softlocks"].is_empty():
		sec = _section(root, "Softlocks: no ending reachable (%d)" % rep["softlocks"].size(), Color(1, 0.45, 0.45))
		for s in rep["softlocks"]:
			var it := _item(sec, _label(s["file"], s["node"]) + "   (%d state%s)" % [s["count"], "" if s["count"] == 1 else "s"], s["file"], s["node"])
			var n := 1
			for step in s["path"]:
				_item(it, "%d. %s" % [n, step], "", "").set_custom_color(0, Color(1, 0.75, 0.45))
				n += 1
			it.collapsed = true
	if not rep["never_shown"].is_empty():
		sec = _section(root, "Options that never appear (%d)" % rep["never_shown"].size(), Color(1, 0.75, 0.4))
		for o in rep["never_shown"]:
			_item(sec, "%s: \"%s\"" % [_label(o["file"], o["node"]), o["text"]], o["file"], o["node"])
	if not rep["unvisited"].is_empty():
		sec = _section(root, "Nodes never visited (%d)" % rep["unvisited"].size(), Color(1, 0.75, 0.4))
		for u in rep["unvisited"]:
			_item(sec, _label(u["file"], u["node"]), u["file"], u["node"])
	if not rep["failures"].is_empty():
		sec = _section(root, "Runtime errors (%d)" % rep["failures"].size(), Color(1, 0.45, 0.45))
		for f in rep["failures"]:
			_item(sec, f["msg"] + "   after: " + " ▸ ".join(PackedStringArray(f["path"])), "", "")

	var issues: int = rep["unreachable"].size() + rep["softlocks"].size() + rep["never_shown"].size() + rep["unvisited"].size() + rep["failures"].size()
	_summary.text = "%d states explored in %d ms%s.  Route length: %d–%d words.  %s" % [
		rep["states"], ms, " (stopped at the limit: results are partial)" if rep["truncated"] else "",
		rep["min_words"], rep["max_words"], "No issues found." if issues == 0 else "%d issue(s)." % issues]
	if not overrides.is_empty():
		_summary.text += "\nUsing the Preview start values: %s" % JSON.stringify(overrides)


func _section(root: TreeItem, text: String, color: Color) -> TreeItem:
	var it := _tree.create_item(root)
	it.set_text(0, text)
	it.set_custom_color(0, color)
	it.set_selectable(0, false)
	return it


func _item(parent: TreeItem, text: String, file: String, node: String) -> TreeItem:
	var it := _tree.create_item(parent)
	it.set_text(0, text)
	it.set_metadata(0, [file, node])
	return it


func _label(file: String, node: String) -> String:
	return node if file == ed.story.path else "%s  (%s)" % [node, file.get_file()]


func _on_activate() -> void:
	var it := _tree.get_selected()
	if it == null or it.get_metadata(0) == null:
		return
	var m: Array = it.get_metadata(0)
	if m[1] != "" and m[0] == ed.story.path:
		ed.focus_node(m[1])


static func _dur(words: int) -> String:
	var secs := int(words / 200.0 * 60.0)
	return "%d s" % secs if secs < 60 else "%d min" % int(round(secs / 60.0))
