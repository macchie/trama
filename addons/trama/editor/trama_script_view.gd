@tool
extends VBoxContainer
## "Script" view beside the graph: the whole story as text, in the Trama
## text format (docs/TEXT_FORMAT.md), kept in sync both ways.
##   - Typing updates the graph after a short pause (an undoable step).
##   - Changes made on the graph rewrite the text (when you aren't typing).
##   - Moving the caret into a node selects it on the canvas.
## Problems in the text are listed under it and their lines are tinted.

const Highlighter := preload("res://addons/trama/editor/trama_highlighter.gd")
const ERROR_BG := Color(0.8, 0.2, 0.2, 0.18)

var ed
var code: CodeEdit
var _status: Label
var _apply_timer: Timer
var _regen_timer: Timer
var _applying := false
var _caret_node := ""
var _error_lines: Array = []


func setup(editor) -> void:
	ed = editor
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	custom_minimum_size.x = 320
	var bar := HBoxContainer.new()
	add_child(bar)
	var title := Label.new()
	title.text = "SCRIPT"
	title.modulate.a = 0.6
	bar.add_child(title)
	var hint := Label.new()
	hint.text = "the whole story as text · the graph follows as you type"
	hint.modulate.a = 0.45
	hint.clip_text = true
	hint.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(hint)
	var close := Button.new()
	close.flat = true
	close.tooltip_text = "Close the script (the Script button in the toolbar opens it again)"
	close.text = "✕"
	close.pressed.connect(func(): ed.show_script(false))
	bar.add_child(close)

	code = CodeEdit.new()
	code.size_flags_vertical = SIZE_EXPAND_FILL
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code.gutters_draw_line_numbers = true
	code.syntax_highlighter = Highlighter.new()
	code.code_completion_enabled = true
	code.code_completion_prefixes = ["{", "@", " ", ":"]
	code.highlight_current_line = true
	code.text_changed.connect(func():
		if not _applying:
			_apply_timer.start())
	code.caret_changed.connect(_on_caret)
	code.code_completion_requested.connect(_on_completion)
	add_child(code)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.modulate.a = 0.75
	add_child(_status)

	_apply_timer = Timer.new()
	_apply_timer.one_shot = true
	_apply_timer.wait_time = 0.7
	_apply_timer.timeout.connect(_apply)
	add_child(_apply_timer)
	_regen_timer = Timer.new()
	_regen_timer.one_shot = true
	_regen_timer.wait_time = 0.25
	_regen_timer.timeout.connect(regenerate)
	add_child(_regen_timer)
	ed.story_changed.connect(func():
		if not _applying and is_visible_in_tree() and not _apply_timer.time_left > 0.0:
			_regen_timer.start())


## Another story was opened: drop pending edits and show its text.
func reset_for_new_story() -> void:
	_apply_timer.stop()
	_regen_timer.stop()
	_caret_node = ""
	_applying = true
	code.text = ""
	code.clear_undo_history()
	_applying = false
	regenerate()
	code.clear_undo_history()


## Shows the view (if hidden) and puts the caret on node `id`.
func open_at(id: String) -> void:
	if _apply_timer.is_stopped():
		regenerate()
	goto_node(id)
	code.grab_focus()


func goto_node(id: String) -> void:
	if id == "":
		return
	for i in code.get_line_count():
		var l := code.get_line(i)
		if l.begins_with("=== ") and l.substr(4).split("|")[0].strip_edges() == id:
			_caret_node = id
			code.set_caret_line(i)
			code.set_caret_column(0)
			code.set_line_as_first_visible(maxi(0, i - 2))
			return


## Rewrites the text from the story, keeping the caret in the same node.
func regenerate() -> void:
	if ed.story == null:
		return
	var node := _node_at(code.get_caret_line()) if code.text != "" else ""
	var offset := code.get_caret_line() - _header_line(node) if node != "" else 0
	var col := code.get_caret_column()
	var scroll := code.scroll_vertical
	var t := TramaTextFormat.export_text(ed.story, false, false)
	if t == code.text:
		return
	_applying = true
	code.text = t
	_applying = false
	_clear_errors()
	_status.text = ""
	if node != "":
		var h := _header_line(node)
		if h >= 0:
			code.set_caret_line(mini(h + offset, code.get_line_count() - 1))
			code.set_caret_column(col)
			code.scroll_vertical = scroll


func _apply() -> void:
	var res := TramaTextFormat.import_text(code.text, ed.story)
	var s: TramaStory = res["story"]
	if s:
		restore_ids(s, ed.story)
	_clear_errors()
	var errors: Array = res["errors"]
	if s == null or s.nodes.is_empty() or s.get_start_id() == "":
		_status.text = "⚠ The text has no start node yet: the graph is unchanged."
		_status.modulate = Color(1, 0.6, 0.6)
		return
	_applying = true
	ed.apply_script_story(s)
	_applying = false
	if errors.is_empty():
		_status.text = "✓ In sync with the graph (%d nodes)." % s.nodes.size()
		_status.modulate = Color(1, 1, 1, 0.6)
	else:
		_status.text = "⚠ %d warning%s: %s" % [errors.size(), "" if errors.size() == 1 else "s", str(errors[0])]
		_status.modulate = Color(1, 0.75, 0.5)
		var re := RegEx.create_from_string("line (\\d+)")
		for e in errors:
			var m := re.search(str(e))
			if m:
				var ln := m.get_string(1).to_int() - 1
				if ln >= 0 and ln < code.get_line_count():
					code.set_line_background_color(ln, ERROR_BG)
					_error_lines.append(ln)


## The script hides line and option ids (they key translations): give each
## line back the id it had. Unchanged lines find theirs by text, edited ones
## take the id of the line that was at the same place.
static func restore_ids(s: TramaStory, base: TramaStory) -> void:
	for id in s.nodes:
		if not base.nodes.has(id):
			continue
		for key in ["lines", "options"]:
			var new_items: Array = s.nodes[id].get(key, [])
			var old_items: Array = base.nodes[id].get(key, [])
			if new_items.is_empty() or old_items.is_empty():
				continue
			var used := {}
			var matched := {}
			for i in new_items.size():
				var t := str(new_items[i].get("text", ""))
				for j in old_items.size():
					if not used.has(j) and str(old_items[j].get("text", "")) == t:
						new_items[i]["id"] = old_items[j]["id"]
						used[j] = true
						matched[i] = true
						break
			for i in new_items.size():
				if not matched.has(i) and i < old_items.size() and not used.has(i):
					new_items[i]["id"] = old_items[i]["id"]
					used[i] = true


func _clear_errors() -> void:
	for ln in _error_lines:
		if ln < code.get_line_count():
			code.set_line_background_color(ln, Color(0, 0, 0, 0))
	_error_lines = []


func _on_caret() -> void:
	if _applying or not code.has_focus():
		return
	var id := _node_at(code.get_caret_line())
	if id != _caret_node:
		_caret_node = id
		if id != "" and ed.story.nodes.has(id):
			ed.reveal_node(id)


func _node_at(line: int) -> String:
	for i in range(mini(line, code.get_line_count() - 1), -1, -1):
		var l := code.get_line(i)
		if l.begins_with("=== "):
			var id := l.substr(4).split("|")[0].strip_edges()
			return "" if id == "credits" else id
	return ""


func _header_line(id: String) -> int:
	for i in code.get_line_count():
		var l := code.get_line(i)
		if l.begins_with("=== ") and l.substr(4).split("|")[0].strip_edges() == id:
			return i
	return -1


## Node headers get types and moods; everything else is completed like the
## Node tab (commands, variables, characters, sounds).
func _on_completion() -> void:
	var line := code.get_line(code.get_caret_line()).substr(0, code.get_caret_column())
	if line.begins_with("=== "):
		var parts := line.split("|")
		var last := parts[parts.size() - 1].strip_edges(true, false)
		if parts.size() == 2:
			for t in ["scene", "choice", "branch: ", "set", "jump", "call", "return", "end"]:
				code.add_code_completion_option(CodeEdit.KIND_CLASS, t.trim_suffix(": "), t)
		elif last.begins_with("mood:"):
			for m in TramaMoods.names():
				code.add_code_completion_option(CodeEdit.KIND_CONSTANT, m, m)
		elif parts.size() >= 3:
			for f in ["mood: ", "transition: ", "tweak: {}", "credits: off"]:
				code.add_code_completion_option(CodeEdit.KIND_MEMBER, f.strip_edges(), f)
		code.update_code_completion_options(false)
		return
	ed.side._on_completion(code)
