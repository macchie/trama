@tool
extends TabContainer
## Right-hand panel of the Trama editor, in four areas:
##   Node        the selected node (or chapter, or an overview of the story)
##   Story       details (title, language, library card), variables, characters
##   Atmosphere  the project's moods and sounds
##   Test        in-editor preview, problems (live validation) and routes
## Selecting a node on the canvas brings the Node area forward (unless a
## test is running). The editor adds its panels with add_panel().

const Highlighter := preload("res://addons/trama/editor/trama_highlighter.gd")
const COMMANDS := TramaStory.COMMANDS
const WPM := 200.0

var ed  # trama_editor.gd
const AREA_NODE := 0
const AREA_STORY := 1
const AREA_ATMO := 2
const AREA_TEST := 3

var _node_box: VBoxContainer
var _story_box: VBoxContainer
var _details_box: VBoxContainer
var _vars_box: VBoxContainer
var _chars_fold: FoldableContainer
var _atmo_tabs: TabContainer
var _test_tabs: TabContainer
var _problems_list: ItemList
var _problem_nodes: Array = []
var _shown := ""


func setup(editor) -> void:
	ed = editor
	custom_minimum_size.x = 380
	_node_box = _scroll_tab("Node")
	_story_box = _scroll_tab("Story")
	_details_box = _fold(_story_box, "Details", false)
	_vars_box = _fold(_story_box, "Variables", false)
	_chars_fold = FoldableContainer.new()
	_chars_fold.title = "Characters"
	_story_box.add_child(_chars_fold)
	_atmo_tabs = TabContainer.new()
	_atmo_tabs.name = "Atmosphere"
	add_child(_atmo_tabs)
	_test_tabs = TabContainer.new()
	_test_tabs.name = "Test"
	add_child(_test_tabs)
	_problems_list = ItemList.new()
	_problems_list.name = "Problems"
	_problems_list.size_flags_vertical = SIZE_EXPAND_FILL
	_problems_list.item_activated.connect(_on_problem)
	_problems_list.item_selected.connect(_on_problem)
	_test_tabs.add_child(_problems_list)
	for i in get_tab_count():
		set_tab_tooltip(i, ["The selected node, chapter, or an overview of the story",
			"Title, language, library card, variables and characters",
			"The project's moods and sounds",
			"Play the story here, see problems and explore every route"][i])


## The editor's panels go to their area: Preview/Routes to Test,
## Moods/Sounds to Atmosphere, Characters to Story.
func add_panel(c: Control, title: String) -> void:
	c.name = title
	match title:
		"Preview":
			_test_tabs.add_child(c)
			_test_tabs.move_child(c, 0)
			_test_tabs.current_tab = 0
		"Routes":
			_test_tabs.add_child(c)
		"Moods", "Sounds":
			_atmo_tabs.add_child(c)
		"Characters":
			c.size_flags_vertical = SIZE_FILL
			for sc in c.get_children():
				if sc is ScrollContainer:
					sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
					sc.size_flags_vertical = SIZE_FILL
			_chars_fold.add_child(c)
		_:
			add_child(c)


## A node was clicked on the canvas: show the Node area (a running test stays).
func node_selected(id: String) -> void:
	show_node(id)
	if id != "" and current_tab != AREA_TEST:
		current_tab = AREA_NODE


func show_story() -> void:
	refresh_details()
	current_tab = AREA_STORY


func show_test(panel := "Preview") -> void:
	current_tab = AREA_TEST
	for i in _test_tabs.get_tab_count():
		if _test_tabs.get_tab_control(i).name == panel:
			_test_tabs.current_tab = i


func _fold(parent: Control, title: String, folded: bool) -> VBoxContainer:
	var f := FoldableContainer.new()
	f.title = title
	f.folded = folded
	parent.add_child(f)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = SIZE_EXPAND_FILL
	f.add_child(vb)
	return vb


func _scroll_tab(title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = title
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = SIZE_EXPAND_FILL
	vb.size_flags_vertical = SIZE_EXPAND_FILL
	sc.add_child(vb)
	add_child(sc)
	return vb


func refresh_all() -> void:
	show_node(_shown)
	refresh_variables()
	refresh_details()


# --- Node tab ---------------------------------------------------------------------

func show_node(id: String) -> void:
	_shown = id
	for c in _node_box.get_children():
		c.queue_free()
	if id != "" and ed.story.nodes.has(id):
		_show_story_node(ed.story.nodes[id])
	elif id != "" and ed.find_frame(id) != {}:
		_show_frame(ed.find_frame(id))
	else:
		_shown = ""
		_show_overview()


func _show_overview() -> void:
	var s: TramaStory = ed.story
	_node_box.add_child(_header(s.get_title(), "STORY"))
	var words := 0
	var counts := {}
	for d in s.nodes.values():
		counts[d["type"]] = counts.get(d["type"], 0) + 1
		words += _words_in_node(d)
	var info := PackedStringArray([
		"%d nodes  ·  %d scenes  ·  %d choices  ·  %d endings" % [s.nodes.size(), counts.get("scene", 0), counts.get("choice", 0), counts.get("end", 0)],
		"%d words  ·  about %s to read everything" % [words, _duration(words)],
		])
	_node_box.add_child(_wrap_label("\n".join(info)))
	if not s.frames.is_empty():
		_node_box.add_child(_header("", "CHAPTERS"))
		for f in s.frames:
			var b := Button.new()
			b.text = "%s   (%d nodes)%s" % [f.get("title", ""), f.get("nodes", []).size(), "  · folded" if f.get("folded", false) else ""]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.flat = true
			b.icon = _swatch_icon(Color(f.get("color", "#3a4a5a")))
			var fid: String = f["id"]
			b.pressed.connect(func(): ed.focus_frame(fid))
			_node_box.add_child(b)
	_node_box.add_child(_header("", "HOW TO"))
	_node_box.add_child(_wrap_label("\n".join(PackedStringArray([
		"Tab or right click on the canvas: add a node. Drop a connection on empty space: the new node comes connected.",
		"Click a node to edit it here. Double-click it to write in the Script view, beside the graph.",
		"▶ on a node plays the story from there, in the Test tab.",
		"Select nodes, then Add ▸ Chapter to group them; chapters fold and appear in the Chapters list.",
		"Ctrl+C / Ctrl+V / Ctrl+D copy, paste, duplicate · Ctrl+Z / Ctrl+Y undo, redo · Ctrl+F search."])), 0.7))


func _show_story_node(d: Dictionary) -> void:
	var type: String = d["type"]
	_node_box.add_child(_header(d["id"], type.to_upper()))
	match type:
		"scene":
			var stats := _wrap_label("")
			var code := _code_edit(TramaStory.lines_text(d), true)
			code.placeholder_text = "Name: a character speaks\nNarration without a name\n> Forced narration: with a colon\n# comment\n@mood tense\n@set gold += 1\nYou have {gold} coins."
			code.text_changed.connect(func():
				ed.story.set_lines_text(d, code.text)
				ed.refresh_preview(d["id"])
				ed.commit("Edit %s lines" % d["id"], true)
				stats.text = _scene_stats(d))
			code.code_completion_requested.connect(_on_completion.bind(code))
			_node_box.add_child(code)
			stats.text = _scene_stats(d)
			_node_box.add_child(stats)
			_node_box.add_child(_wrap_label("Syntax: Name: line · > narration · # comment · {expr} · [b]BBCode[/b]. Commands: @set · @mood · @sfx · @track · @music · @ambience · @fx · @tweak · @wait · @shake · @flash · @fade · @chapter · @clear. Type @ for suggestions.", 0.6))
			if ed.has_method("build_scene_extras"):
				ed.build_scene_extras(d, _node_box)
		"end":
			_node_box.add_child(_wrap_label("Epilogue text shown on the ending screen:", 0.7))
			var code := _code_edit(d.get("text", ""), false)
			code.custom_minimum_size.y = 200
			code.text_changed.connect(func():
				d["text"] = code.text
				ed.refresh_preview(d["id"])
				ed.commit("Edit %s text" % d["id"], true))
			_node_box.add_child(code)
			var cr := CheckBox.new()
			cr.text = "Roll the credits after this ending"
			cr.button_pressed = bool(d.get("credits", true))
			cr.tooltip_text = "The credits are written once, on the Start node. Each ending picks its own atmosphere for them below."
			cr.toggled.connect(func(on):
				d["credits"] = on
				ed.commit("Toggle credits"))
			_node_box.add_child(cr)
			if ed.story.credits.strip_edges() == "":
				_node_box.add_child(_wrap_label("This story has no credits yet: write them on the Start node.", 0.55))
			if ed.has_method("build_scene_extras"):
				ed.build_scene_extras(d, _node_box)
		"start":
			_node_box.add_child(_wrap_label("Credits, written once for the whole story and rolled after the endings (each ending picks their atmosphere). One entry per line: # Big title · ## Section · Role: Name · plain text · empty line for space.", 0.7))
			var credits := _code_edit(ed.story.credits, false)
			credits.custom_minimum_size.y = 220
			credits.placeholder_text = "# My Story\n\n## Written by\nStory: Ada Rossi\nMusic: generated by Trama\n\nThanks for playing."
			credits.text_changed.connect(func():
				ed.story.credits = credits.text
				ed.commit("Edit credits", true))
			_node_box.add_child(credits)
			if ed.has_method("build_scene_extras"):
				ed.build_scene_extras(d, _node_box)
		"choice":
			_node_box.add_child(_wrap_label("Edit the options directly on the canvas. Options whose condition is false are hidden from the player.", 0.7))
			if ed.has_method("build_choice_extras"):
				ed.build_choice_extras(d, _node_box)
		_:
			_node_box.add_child(_wrap_label("This node is edited directly on the canvas.", 0.7))


func _show_frame(f: Dictionary) -> void:
	_node_box.add_child(_header(f.get("title", ""), "CHAPTER"))
	var le := LineEdit.new()
	le.text = f.get("title", "")
	le.placeholder_text = "Frame title"
	le.text_changed.connect(func(t):
		f["title"] = t
		ed.refresh_frame(f["id"])
		ed.commit("Edit frame title", true))
	_node_box.add_child(le)
	var cp := ColorPickerButton.new()
	cp.color = Color(f.get("color", "#3a4a5a"))
	cp.custom_minimum_size.y = 28
	cp.color_changed.connect(func(c):
		f["color"] = "#" + c.to_html(false)
		ed.refresh_frame(f["id"])
		ed.commit("Edit frame color", true))
	_node_box.add_child(cp)
	var fold := CheckBox.new()
	fold.text = "Folded (show only the chapter's title)"
	fold.button_pressed = f.get("folded", false)
	fold.toggled.connect(func(on): ed.set_frame_folded(f["id"], on))
	_node_box.add_child(fold)
	_node_box.add_child(_wrap_label("Drag nodes onto the chapter to add them. Select nodes and use Add ▸ Take out of chapter to remove them. %d node(s) inside." % f.get("nodes", []).size(), 0.7))


func _code_edit(text: String, highlight: bool) -> CodeEdit:
	var code := CodeEdit.new()
	code.text = text
	code.custom_minimum_size = Vector2(0, 360)
	code.size_flags_vertical = SIZE_EXPAND_FILL
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code.gutters_draw_line_numbers = true
	code.scroll_fit_content_height = false
	if highlight:
		code.syntax_highlighter = Highlighter.new()
		code.code_completion_enabled = true
		code.code_completion_prefixes = ["{", "@", " "]
	return code


func _on_completion(code: CodeEdit) -> void:
	var line := code.get_line(code.get_caret_line()).substr(0, code.get_caret_column())
	var t := line.strip_edges(true, false)
	var words := t.split(" ", false)
	var add := func(kind, items: Array, suffix := " "):
		for it in items:
			code.add_code_completion_option(kind, str(it), str(it) + suffix)
	var open := line.rfind("{")
	var fn := line.rfind("(\"")
	var cond_open := t.begins_with("[if ") or t.begins_with("[elif ")
	if fn != -1 and line.rfind("\")") < fn and (line.substr(0, fn).ends_with("seen") or line.substr(0, fn).ends_with("visits")):
		# seen("…") / visits("…"): the story's nodes
		var ids: Array = ed.story.nodes.keys()
		ids.sort()
		add.call(CodeEdit.KIND_CONSTANT, ids, "\")")
	elif open != -1 and line.rfind("}") < open:
		add.call(CodeEdit.KIND_VARIABLE, ed.story.var_names(), "}")
		add.call(CodeEdit.KIND_FUNCTION, ["seen(\"", "visits(\"", "pick("], "")
	elif cond_open and line.rfind("]") < line.find("["):
		add.call(CodeEdit.KIND_VARIABLE, ed.story.var_names())
		add.call(CodeEdit.KIND_FUNCTION, ["seen(\"", "visits(\"", "not ", "and ", "or "], "")
	elif t == "[" or (t.begins_with("[") and t.find(" ") == -1 and t.find("]") == -1):
		add.call(CodeEdit.KIND_FUNCTION, ["[if ", "[elif ", "[else] "], "")
	elif t.begins_with("@") and t.find(" ") == -1:
		add.call(CodeEdit.KIND_FUNCTION, COMMANDS.map(func(c): return "@" + c))
	elif t.begins_with("@") and (words.size() == 1 or (words.size() == 2 and not t.ends_with(" "))):
		var sounds: Array = TramaMoods.get_sounds().keys()
		match words[0]:
			"@mood":
				add.call(CodeEdit.KIND_CONSTANT, TramaMoods.names())
			"@set":
				add.call(CodeEdit.KIND_VARIABLE, ed.story.var_names())
			"@sfx":
				add.call(CodeEdit.KIND_CONSTANT, sounds + TramaSoundLibrary.names())
			"@track":
				add.call(CodeEdit.KIND_CONSTANT, ["stop", "volume"] + sounds + _audio_files())
			"@music":
				add.call(CodeEdit.KIND_CONSTANT, ["on", "off"] + _schema_params("music"))
			"@ambience", "@ambience2":
				add.call(CodeEdit.KIND_CONSTANT, ["stop", "volume"] + TramaMoods.AMBIENCES.slice(1))
			"@fx":
				add.call(CodeEdit.KIND_CONSTANT, ["reset"] + TramaMoods.FX_PRESETS.keys() + _schema_params("fx"))
			"@tweak":
				add.call(CodeEdit.KIND_MEMBER, TramaMoods.SCHEMA.keys())
			"@fade":
				add.call(CodeEdit.KIND_CONSTANT, ["out", "in"])
			"@bg":
				add.call(CodeEdit.KIND_CONSTANT, ["none"] + _image_files())
			"@show", "@hide":
				var ids: Array = ed.story.characters.map(func(c): return c.get("id", ""))
				add.call(CodeEdit.KIND_CLASS, (["all"] if words[0] == "@hide" else []) + ids)
	elif t.begins_with("@show ") and words.size() >= 2 and ed.story.character_id(words[1]) != "":
		var ch: Dictionary = ed.story.get_character(ed.story.character_id(words[1]))
		add.call(CodeEdit.KIND_CONSTANT, ch.get("portraits", {}).keys() + TramaStory.STAGE_SPOTS)
	elif t.begins_with("@tweak ") and words.size() >= 2 and TramaMoods.SCHEMA.has(words[1]) and TramaMoods.SCHEMA[words[1]].get("type") == "enum":
		add.call(CodeEdit.KIND_CONSTANT, TramaMoods.SCHEMA[words[1]]["options"])
	elif line.find(":") == -1 and line.find(" ") == -1:
		for ch in ed.story.characters:
			var nm: String = ch.get("id", "")
			if nm != "":
				code.add_code_completion_option(CodeEdit.KIND_CLASS, nm, nm + ": ")
	code.update_code_completion_options(false)


static func _schema_params(section: String) -> Array:
	return TramaMoods.SCHEMA.keys().filter(func(k): return k.begins_with(section + ".")).map(func(k): return k.substr(section.length() + 1))


static var _audio_cache: Array = []
static var _audio_cache_time := 0


## Audio files in the project (cached for a few seconds).
static var _image_cache: Array = []
static var _image_cache_time := -100000


static func _image_files() -> Array:
	if Time.get_ticks_msec() - _image_cache_time > 5000:
		_image_cache = []
		_scan_files("res://", TramaMoods.IMAGE_EXTENSIONS, _image_cache)
		_image_cache_time = Time.get_ticks_msec()
	return _image_cache


static func _scan_files(dir: String, exts: Array, out: Array) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f in da.get_files():
		if f.get_extension().to_lower() in exts:
			out.append(dir.path_join(f))
	for sub in da.get_directories():
		if not sub.begins_with(".") and sub != "addons":
			_scan_files(dir.path_join(sub), exts, out)


static func _audio_files() -> Array:
	if Time.get_ticks_msec() - _audio_cache_time > 5000:
		_audio_cache = []
		_scan_audio("res://", _audio_cache)
		_audio_cache_time = Time.get_ticks_msec()
	return _audio_cache


static func _scan_audio(dir: String, out: Array) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f in da.get_files():
		if f.get_extension().to_lower() in TramaMoods.AUDIO_EXTENSIONS:
			out.append(dir.path_join(f))
	for sub in da.get_directories():
		if not sub.begins_with(".") and sub != "addons":
			_scan_audio(dir.path_join(sub), out)


func _scene_stats(d: Dictionary) -> String:
	var lines := 0
	for l in d["lines"]:
		if TramaStory.is_text_line(l["text"]):
			lines += 1
	var words := _words_in_node(d)
	return "%d lines  ·  %d words  ·  ~%s" % [lines, words, _duration(words)]


static func _words_in_node(d: Dictionary) -> int:
	var w := 0
	match d["type"]:
		"scene":
			for l in d["lines"]:
				if TramaStory.is_text_line(l["text"]):
					w += l["text"].split(" ", false).size()
		"choice":
			w += str(d.get("prompt", "")).split(" ", false).size()
			for o in d["options"]:
				w += str(o.get("text", "")).split(" ", false).size()
		"end":
			w += str(d.get("text", "")).split(" ", false).size()
	return w


static func _duration(words: int) -> String:
	var secs := int(words / WPM * 60.0)
	return "%d s" % secs if secs < 60 else "%d min" % int(round(secs / 60.0))


# --- Variables tab ----------------------------------------------------------------

func refresh_variables() -> void:
	for c in _vars_box.get_children():
		c.queue_free()
	_vars_box.add_child(_wrap_label("Shared by every scene (and by story files reached with Jump/Call). Use them in conditions, @set and {interpolation}.", 0.7))
	var usage := _usage_counts()
	for v in ed.story.variables:
		_vars_box.add_child(_var_row(v, usage.get(v["name"], 0)))
	var add := Button.new()
	add.text = "+ Add variable"
	add.pressed.connect(func():
		var n := "var_%d" % (ed.story.variables.size() + 1)
		while ed.story.var_names().has(n):
			n += "_"
		ed.story.variables.append({"name": n, "type": "int", "default": 0})
		ed.commit("Add variable")
		ed.variables_changed()
		refresh_variables())
	_vars_box.add_child(add)


func _var_row(v: Dictionary, uses: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	var name := LineEdit.new()
	name.text = v["name"]
	name.size_flags_horizontal = SIZE_EXPAND_FILL
	name.tooltip_text = "Used %d time(s)" % uses
	name.text_changed.connect(func(t):
		v["name"] = t.strip_edges().replace(" ", "_")
		ed.commit("Rename variable", true)
		ed.variables_changed())
	h.add_child(name)
	var type := OptionButton.new()
	type.custom_minimum_size.x = 80
	for t in TramaStory.VAR_TYPES:
		type.add_item(t)
	type.select(TramaStory.VAR_TYPES.find(v.get("type", "int")))
	type.item_selected.connect(func(i):
		v["type"] = TramaStory.VAR_TYPES[i]
		v["default"] = TramaStory.coerce(v["default"], v["type"])
		ed.commit("Change variable type")
		refresh_variables.call_deferred())
	h.add_child(type)
	var def := _default_editor(v)
	var cell := HBoxContainer.new()
	cell.custom_minimum_size.x = 96
	cell.add_child(def)
	h.add_child(cell)
	var used := Label.new()
	used.text = "%d×" % uses
	used.modulate.a = 0.6 if uses > 0 else 0.35
	used.tooltip_text = "Times this variable appears in the story"
	h.add_child(used)
	var del := Button.new()
	del.text = "✕"
	del.flat = true
	del.pressed.connect(func():
		ed.story.variables.erase(v)
		ed.commit("Delete variable")
		ed.variables_changed()
		refresh_variables.call_deferred())
	h.add_child(del)
	return h


func _default_editor(v: Dictionary) -> Control:
	match v.get("type", "int"):
		"bool":
			var cb := CheckBox.new()
			cb.button_pressed = v["default"]
			cb.toggled.connect(func(on):
				v["default"] = on
				ed.commit("Change default"))
			return cb
		"int", "float":
			var sb := SpinBox.new()
			sb.allow_greater = true
			sb.allow_lesser = true
			sb.step = 1.0 if v["type"] == "int" else 0.01
			sb.value = v["default"]
			sb.custom_minimum_size.x = 90
			sb.value_changed.connect(func(x):
				v["default"] = TramaStory.coerce(x, v["type"])
				ed.commit("Change default", true))
			return sb
	var le := LineEdit.new()
	le.text = str(v["default"])
	le.custom_minimum_size.x = 90
	le.text_changed.connect(func(t):
		v["default"] = t
		ed.commit("Change default", true))
	return le


func _usage_counts() -> Dictionary:
	var blob := PackedStringArray()
	for d in ed.story.nodes.values():
		blob.append(str(d.get("cond", "")))
		blob.append(str(d.get("code", "")))
		blob.append(str(d.get("prompt", "")))
		for l in d.get("lines", []):
			blob.append(l["text"])
		for o in d.get("options", []):
			blob.append(str(o.get("text", "")) + " " + str(o.get("cond", "")))
	var all := "\n".join(blob)
	var out := {}
	for n in ed.story.var_names():
		var re := RegEx.create_from_string("\\b%s\\b" % n)
		out[n] = re.search_all(all).size() if re.is_valid() else 0
	return out


# --- Problems tab -----------------------------------------------------------------

func set_problems(problems: Array) -> void:
	_problems_list.clear()
	_problem_nodes.clear()
	for p in problems:
		var label: String = (p["node"] + ":  " if p["node"] != "" else "") + p["msg"]
		_problems_list.add_item(label)
		_problem_nodes.append(p["node"])
	if problems.is_empty():
		_problems_list.add_item("No problems. Every path leads somewhere.")
		_problem_nodes.append("")
	var idx := _test_tabs.get_tab_idx_from_control(_problems_list)
	_test_tabs.set_tab_title(idx, "Problems (%d)" % problems.size() if problems.size() > 0 else "Problems")
	set_tab_title(AREA_TEST, "Test  ⚠ %d" % problems.size() if problems.size() > 0 else "Test")


func focus_problems() -> void:
	show_test("Problems")


func _on_problem(i: int) -> void:
	if i < _problem_nodes.size() and _problem_nodes[i] != "":
		ed.focus_node(_problem_nodes[i])


# --- Story area: details ------------------------------------------------------------

func refresh_details() -> void:
	for c in _details_box.get_children():
		c.queue_free()
	var s: TramaStory = ed.story
	var g := GridContainer.new()
	g.columns = 2
	_details_box.add_child(g)
	var title := _field(g, "Title", s.get_title(), "Shown on the title screen and in the library")
	title.text_changed.connect(func(t):
		var sid := s.get_start_id()
		if sid != "":
			s.nodes[sid]["title"] = t
			ed.commit("Edit title", true)
			ed.rebuild_node(sid))
	var loc := _field(g, "Language", s.locale, "Locale code of the text as written (en, it…). Players in other languages see translations when available.")
	loc.text_changed.connect(func(t):
		s.locale = t.strip_edges() if t.strip_edges() != "" else "en"
		ed.commit("Set story language", true))
	var cover := _field(g, "Cover", s.cover, "Library card image: a res:// path to a PNG, JPG or WebP (about 3:2). Empty = a generated cover.")
	cover.placeholder_text = "(generated)"
	cover.text_changed.connect(func(t):
		var p: String = t.strip_edges()
		cover.modulate = Color.WHITE if p == "" or ResourceLoader.exists(p) else Color(1, 0.6, 0.6)
		if p == "" or ResourceLoader.exists(p):
			s.cover = p
			ed.commit("Set library cover", true))
	var dl := Label.new()
	dl.text = "Library description"
	dl.modulate.a = 0.7
	_details_box.add_child(dl)
	var desc := TextEdit.new()
	desc.text = s.description
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.custom_minimum_size.y = 64
	desc.placeholder_text = "One or two sentences for the story's card in the library."
	desc.text_changed.connect(func():
		s.description = desc.text.strip_edges()
		ed.commit("Set library description", true))
	_details_box.add_child(desc)
	var cr := Button.new()
	cr.text = "Edit the credits…"
	cr.tooltip_text = "The credits are written once, on the Start node, with the title screen's atmosphere"
	cr.pressed.connect(func():
		var sid := s.get_start_id()
		if sid != "":
			ed.focus_node(sid)
			current_tab = AREA_NODE)
	_details_box.add_child(cr)


func _field(g: GridContainer, label: String, value: String, tip: String) -> LineEdit:
	var l := Label.new()
	l.text = label
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	g.add_child(l)
	var le := LineEdit.new()
	le.text = value
	le.tooltip_text = tip
	le.size_flags_horizontal = SIZE_EXPAND_FILL
	g.add_child(le)
	return le


# --- helpers ----------------------------------------------------------------------

func _swatch_icon(c: Color) -> ImageTexture:
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(c.lightened(0.2))
	return ImageTexture.create_from_image(img)


func _header(title: String, kicker: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	var k := Label.new()
	k.text = kicker
	k.modulate.a = 0.6
	v.add_child(k)
	if title != "":
		var t := Label.new()
		t.text = title
		t.add_theme_font_size_override("font_size", 18)
		v.add_child(t)
	return v


func _wrap_label(text: String, alpha := 1.0) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate.a = alpha
	l.custom_minimum_size.x = 300
	return l
