@tool
extends VBoxContainer
## A small, realistic picture of what the player shows for a node, built from
## the same pieces as TramaPlayer: the node's real atmosphere (the procedural
## background, worked out along the graph the way the runner does it) and, on
## top, the text box, the choices, the ending screen or the title screen, laid
## out with the player's proportions and scaled down.
##
## Scenes are paged line by line (‹ ›): atmosphere commands (@mood, @tweak),
## @set and @chapter cards are applied as the player would apply them. The
## background animates while the mouse is over the node or the node is
## selected, and stays still otherwise (cheap with many nodes on screen).

## The screen the layout is copied from (the player's 16:9 layout, slightly
## zoomed so the text stays readable at the node's size).
const REF := Vector2(960.0, 540.0)
const WIDTH := 400.0
const TEXT_SIZE := 24.0
const BOX_COLOR := Color(0, 0, 0, 0.55)
const EPILOGUE_CHARS := 260

static var _speaker_re := RegEx.create_from_string("^([^:\\[\\]{}]{1,40}):\\s+(.+)$")
## page shown for each node ("story uid:node id"), kept when nodes are rebuilt
static var _page_of := {}
static var _theme: Theme

var ed  # trama_editor.gd
var d: Dictionary
var k := WIDTH / REF.x
var view: Control
var bg: TramaBackground
var _ui: Control
var _prev: Button
var _next: Button
var _page_label: Label
var _stats: Label
var _pages: Array = []
var _live := false


func _init(editor = null, data: Dictionary = {}) -> void:
	ed = editor
	d = data
	name = "Preview"
	mouse_filter = MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 2)
	view = Control.new()
	view.custom_minimum_size = Vector2(WIDTH, roundf(WIDTH * REF.y / REF.x))
	view.clip_contents = true
	view.mouse_filter = MOUSE_FILTER_PASS
	view.tooltip_text = "What the player sees here: the real atmosphere and text box.\n‹ › flip through the lines. The background moves while the mouse is over the node.\nSelect the node to edit it in the Node tab, or double-click to open the script."
	add_child(view)
	bg = TramaBackground.new()
	bg.set_anchors_preset(PRESET_FULL_RECT)
	view.add_child(bg)
	_ui = Control.new()
	_ui.set_anchors_preset(PRESET_FULL_RECT)
	_ui.mouse_filter = MOUSE_FILTER_IGNORE
	_ui.theme = _player_theme()
	view.add_child(_ui)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 2)
	add_child(foot)
	_prev = _arrow("‹", -1, "Previous line")
	foot.add_child(_prev)
	_page_label = Label.new()
	_page_label.add_theme_font_size_override("font_size", 12)
	_page_label.modulate.a = 0.75
	foot.add_child(_page_label)
	_next = _arrow("›", 1, "Next line")
	foot.add_child(_next)
	_stats = Label.new()
	_stats.size_flags_horizontal = SIZE_EXPAND_FILL
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stats.clip_text = true
	_stats.add_theme_font_size_override("font_size", 12)
	_stats.modulate.a = 0.6
	foot.add_child(_stats)


func _ready() -> void:
	refresh()


## Rebuilds the pages from the node and the atmosphere it is reached with.
func refresh() -> void:
	if ed == null or not is_instance_valid(ed) or d.is_empty():
		return
	var map: Dictionary = ed.screen_map()
	var entry: Dictionary = map.get(d.get("id", ""), {})
	if entry.is_empty():
		entry = initial_state(ed.story)
	_build_pages(entry, map)
	_show_page()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var gn := get_parent() as GraphNode
	var live := view.get_global_rect().has_point(view.get_global_mouse_position()) or (gn != null and gn.selected)
	if live != _live:
		_live = live
		bg.force_redraw = live


# --- atmosphere along the graph ------------------------------------------------------

## What the runner holds when a new story starts.
static func initial_state(story: TramaStory) -> Dictionary:
	var vars := {}
	for v in story.variables:
		vars[v["name"]] = v.get("default")
	return {"mood": "calm", "ov": {}, "vars": vars, "last": ""}


## For every node reachable from the start, the state it is first reached
## with (breadth first, like a first play-through): mood, overrides,
## variables and the last line shown (a choice without a prompt keeps it on
## screen). "_endings" lists the endings in reading order.
static func resolve(story: TramaStory) -> Dictionary:
	var out := {}
	var start := story.get_start_id()
	if start == "":
		return out
	out[start] = initial_state(story)
	var queue := [start]
	var endings := []
	while not queue.is_empty():
		var id: String = queue.pop_front()
		var nd: Dictionary = story.nodes[id]
		if nd["type"] == "end":
			endings.append(id)
		var leave := exit_state(nd, out[id])
		var targets := []
		for p in TramaStory.out_count(nd):
			targets.append(TramaStory.get_out(nd, p))
		if nd["type"] in ["jump", "call"] and str(nd.get("story", "")) == "":
			targets.append(str(nd.get("target", "")))
		for t in targets:
			if t != "" and story.nodes.has(t) and not out.has(t):
				out[t] = leave
				queue.append(t)
	for id in story.nodes:
		if story.nodes[id]["type"] == "end" and not endings.has(id):
			endings.append(id)
	out["_endings"] = endings
	return out


## The state after the player leaves a node.
static func exit_state(nd: Dictionary, entry: Dictionary) -> Dictionary:
	var st := {"mood": entry["mood"], "ov": entry["ov"].duplicate(), "vars": entry["vars"].duplicate(true), "last": entry.get("last", "")}
	match nd["type"]:
		"scene":
			node_atmosphere(nd, st)
			for l in nd.get("lines", []):
				var tx := str(l["text"]).strip_edges()
				if tx.begins_with("@"):
					command(tx, st)
				elif TramaStory.is_text_line(tx):
					st["last"] = tx
		"set":
			TramaScript.run(str(nd.get("code", "")), st["vars"])
	return st


## A scene's or ending's own atmosphere, as TramaRunner._node_atmosphere.
static func node_atmosphere(nd: Dictionary, st: Dictionary) -> void:
	var m: String = nd.get("mood", "")
	var ov: Dictionary = nd.get("mood_override", {})
	if m == "":
		st["ov"].merge(ov, true)
	else:
		st["mood"] = m
		st["ov"] = ov.duplicate()


## The commands that change what is seen. Returns the @chapter title, if any.
static func command(line: String, st: Dictionary) -> String:
	var parts := line.substr(1).strip_edges().split(" ", false, 1)
	if parts.is_empty():
		return ""
	var arg := TramaScript.interpolate(parts[1] if parts.size() > 1 else "", st["vars"])
	var a := arg.split(" ", false)
	match parts[0]:
		"mood":
			if not a.is_empty() and TramaMoods.names().has(a[0]):
				st["mood"] = a[0]
				st["ov"] = {}
		"tweak":
			if a.size() >= 2 and TramaMoods.check_value(a[0], a[1]) == "":
				st["ov"][a[0]] = TramaMoods.to_json_value(TramaMoods.coerce(a[0], a[1]))
		"set":
			TramaScript.run(arg, st["vars"])
		"chapter":
			return arg if arg != "" else " "
	return ""


# --- pages -----------------------------------------------------------------------------

func _build_pages(entry: Dictionary, map: Dictionary) -> void:
	_pages = []
	var st := {"mood": entry["mood"], "ov": entry["ov"].duplicate(), "vars": entry["vars"].duplicate(true), "last": entry.get("last", "")}
	var stats := ""
	match d["type"]:
		"start":
			var m: String = d.get("mood", "")
			st["mood"] = m if m != "" else "calm"
			st["ov"] = d.get("mood_override", {}).duplicate()
			_pages.append(_page("title", st))
		"scene":
			node_atmosphere(d, st)
			var lines := 0
			var words := 0
			var cues := 0
			for l in d.get("lines", []):
				var tx := str(l["text"]).strip_edges()
				if tx.begins_with("@"):
					cues += 1
					var chapter := command(tx, st)
					if chapter != "":
						var pg := _page("chapter", st)
						pg["text"] = chapter.strip_edges()
						_pages.append(pg)
					continue
				if not TramaStory.is_text_line(tx):
					continue
				lines += 1
				words += tx.split(" ", false).size()
				_pages.append(_line_page(tx, st))
			if lines == 0:
				_pages.append(_page("empty", st))
			stats = "%d line%s · %d words" % [lines, "" if lines == 1 else "s", words]
			if cues > 0:
				stats += " · %d cue%s" % [cues, "" if cues == 1 else "s"]
		"choice":
			var pg := _page("choice", st)
			if str(st["last"]) != "":
				pg["last"] = _line_page(st["last"], st)
			_pages.append(pg)
			var n: int = d.get("options", []).size()
			stats = "%d option%s" % [n, "" if n == 1 else "s"]
			if float(d.get("timeout", 0.0)) > 0.0:
				stats += " · %ss timer" % str(d["timeout"])
		"end":
			node_atmosphere(d, st)
			var pg := _page("end", st)
			var endings: Array = map.get("_endings", [])
			pg["index"] = endings.find(d.get("id", "")) + 1
			pg["total"] = endings.size()
			_pages.append(pg)
			if not bool(d.get("credits", true)):
				stats = "no credits"
	_stats.text = stats


func _page(kind: String, st: Dictionary) -> Dictionary:
	return {"kind": kind, "mood": st["mood"], "ov": st["ov"].duplicate(), "vars": st["vars"].duplicate(true)}


## A dialogue or narration line, split like TramaRunner._emit_line.
func _line_page(raw: String, st: Dictionary) -> Dictionary:
	var speaker := ""
	var text := raw
	if raw.begins_with(">"):
		text = raw.substr(1).strip_edges()
	else:
		var m := _speaker_re.search(raw)
		if m and TramaRunner.is_speaker_name(m.get_string(1).strip_edges(), ed.story):
			speaker = m.get_string(1).strip_edges()
			text = m.get_string(2)
	var pg := _page("line", st)
	pg["speaker"] = TramaScript.interpolate(speaker, st["vars"])
	pg["text"] = TramaScript.interpolate(text, st["vars"])
	return pg


func _key() -> String:
	return "%s:%s" % [ed.story.uid if ed and ed.story else "", d.get("id", "")]


func _turn(step: int) -> void:
	_page_of[_key()] = int(_page_of.get(_key(), 0)) + step
	_show_page()


func _show_page() -> void:
	if _pages.is_empty():
		return
	var n := _pages.size()
	var p := clampi(int(_page_of.get(_key(), 0)), 0, n - 1)
	_page_of[_key()] = p
	var pg: Dictionary = _pages[p]
	bg.apply(TramaMoods.get_preset(pg["mood"], pg["ov"]).get("bg", {}), true)
	for c in _ui.get_children():
		_ui.remove_child(c)
		c.queue_free()
	match pg["kind"]:
		"line":
			if p == 0 or (p == 1 and _pages[0]["kind"] == "chapter"):
				_scene_title()
			_text_box(pg)
			_quick_menu()
		"empty":
			_scene_title()
			var box := _text_box({})
			var body: RichTextLabel = box.find_child("Body", true, false)
			body.text = "[i][color=#9a9a9a]empty scene: select the node and write[/color][/i]"
			_quick_menu()
		"chapter":
			var l := _label(pg["text"], 52, HORIZONTAL_ALIGNMENT_CENTER)
			l.set_anchors_preset(PRESET_FULL_RECT)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_ui.add_child(l)
		"choice":
			_choice_screen(pg)
		"end":
			_end_screen(pg)
		"title":
			_title_screen()
	var multi := n > 1
	_prev.visible = multi
	_next.visible = multi
	_page_label.visible = multi
	_prev.disabled = p == 0
	_next.disabled = p == n - 1
	_page_label.text = "%d / %d" % [p + 1, n]


# --- the player's screens, scaled ----------------------------------------------------------

func _scene_title() -> void:
	var t := str(d.get("title", ""))
	if t == "":
		return
	var l := _label(t, 20)
	l.position = Vector2(48, 36) * k
	_ui.add_child(l)


## The text box at the bottom (TramaPlayer._box). Returns it.
func _text_box(pg: Dictionary, italic_text := "") -> PanelContainer:
	var box := PanelContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.anchor_left = 0.0
	box.anchor_right = 1.0
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 64 * k
	box.offset_right = -64 * k
	box.offset_top = -214 * k
	box.offset_bottom = -44 * k
	var sb := StyleBoxFlat.new()
	sb.bg_color = BOX_COLOR
	sb.set_corner_radius_all(int(14 * k))
	sb.set_content_margin_all(24 * k)
	sb.content_margin_left = 32 * k
	sb.content_margin_right = 32 * k
	box.add_theme_stylebox_override("panel", sb)
	_ui.add_child(box)
	var bv := VBoxContainer.new()
	bv.mouse_filter = MOUSE_FILTER_IGNORE
	bv.add_theme_constant_override("separation", int(4 * k))
	box.add_child(bv)
	var who := str(pg.get("speaker", ""))
	if who != "" and italic_text == "":
		var ch := _character(who)
		var sp := _label(str(ch.get("name", who)), TEXT_SIZE - 2)
		var col := Color(str(ch["color"])) if str(ch.get("color", "")) != "" else _speaker_color(who)
		sp.add_theme_color_override("font_color", col)
		bv.add_child(sp)
	var body := RichTextLabel.new()
	body.name = "Body"
	body.bbcode_enabled = true
	body.scroll_active = false
	body.clip_contents = true
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for f in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]:
		body.add_theme_font_size_override(f, _fs(TEXT_SIZE))
	body.add_theme_color_override("default_color", Color.WHITE)
	body.text = "[i]%s[/i]" % italic_text if italic_text != "" else str(pg.get("text", ""))
	bv.add_child(body)
	if italic_text == "":
		var hint := _label("▼", 16, HORIZONTAL_ALIGNMENT_RIGHT)
		hint.modulate.a = 0.8
		bv.add_child(hint)
	return box


func _quick_menu() -> void:
	var q := HBoxContainer.new()
	q.mouse_filter = MOUSE_FILTER_IGNORE
	q.anchor_left = 1.0
	q.anchor_right = 1.0
	q.anchor_top = 1.0
	q.anchor_bottom = 1.0
	q.offset_left = -470 * k
	q.offset_right = -64 * k
	q.offset_top = -40 * k
	q.offset_bottom = -8 * k
	q.alignment = BoxContainer.ALIGNMENT_END
	q.add_theme_constant_override("separation", int(22 * k))
	_ui.add_child(q)
	for t in ["Back", "History", "Auto", "Skip", "Save", "Menu"]:
		var l := _label(_t(t), 15)
		l.modulate.a = 0.75
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		q.add_child(l)


func _choice_screen(pg: Dictionary) -> void:
	var prompt := TramaScript.interpolate(str(d.get("prompt", "")), pg["vars"])
	if prompt != "":
		_text_box(pg, prompt)
	elif pg.has("last"):
		# no question: the last line stays on screen, without the ▼
		var box := _text_box(pg["last"])
		box.get_child(0).get_child(-1).modulate.a = 0.0
	# a fixed-width column centred above the text box (TramaPlayer._choices_center);
	# fixed so wrapped option texts can't widen it
	var cv := VBoxContainer.new()
	cv.mouse_filter = MOUSE_FILTER_IGNORE
	cv.anchor_left = 0.5
	cv.anchor_right = 0.5
	cv.anchor_top = 0.0
	cv.anchor_bottom = 1.0
	cv.offset_left = -260 * k
	cv.offset_right = 260 * k
	cv.offset_top = 12 * k
	cv.offset_bottom = -226 * k
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.clip_contents = true  # the player scrolls long lists; here they are cut
	cv.add_theme_constant_override("separation", int(12 * k))
	_ui.add_child(cv)
	var opts: Array = d.get("options", [])
	for i in opts.size():
		var o: Dictionary = opts[i]
		var cond := str(o.get("cond", "")).strip_edges()
		var text := TramaScript.interpolate(str(o.get("text", "")), pg["vars"])
		var b := _button(text, Vector2(520, 42 if opts.size() > 4 else 52), i == 0)
		if cond != "":
			# hidden in the game while the condition is false
			b.modulate.a = 0.5 if not TramaScript.check(cond, pg["vars"]) else 0.85
			var tag := _label("if " + cond, 13, HORIZONTAL_ALIGNMENT_RIGHT)
			tag.add_theme_color_override("font_color", Color(0.78, 0.65, 1.0))
			tag.size_flags_vertical = SIZE_SHRINK_END
			b.add_child(tag)
		cv.add_child(b)
	if float(d.get("timeout", 0.0)) > 0.0:
		var bar := Panel.new()
		bar.custom_minimum_size = Vector2(520, 6) * k
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.7)
		sb.set_corner_radius_all(int(3 * k))
		bar.add_theme_stylebox_override("panel", sb)
		cv.add_child(bar)


func _end_screen(pg: Dictionary) -> void:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(PRESET_FULL_RECT)
	cc.mouse_filter = MOUSE_FILTER_IGNORE
	_ui.add_child(cc)
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", int(16 * k))
	cc.add_child(ev)
	var kicker := _label(_t("ENDING  ·  %d / %d discovered") % [pg["index"], pg["total"]], 16, HORIZONTAL_ALIGNMENT_CENTER)
	kicker.modulate.a = 0.7
	ev.add_child(kicker)
	var title := str(d.get("title", ""))
	var tl := _label(_t(title) if title == "The End" else title, 56, HORIZONTAL_ALIGNMENT_CENTER)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ev.add_child(tl)
	var text := TramaScript.interpolate(str(d.get("text", "")), pg["vars"])
	if text.length() > EPILOGUE_CHARS:
		text = text.left(EPILOGUE_CHARS).strip_edges() + "…"
	var et := _label(text, 22, HORIZONTAL_ALIGNMENT_CENTER)
	et.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	et.custom_minimum_size.x = 720 * k
	ev.add_child(et)
	var sp := Control.new()
	sp.custom_minimum_size.y = 24 * k
	ev.add_child(sp)
	var credits: bool = ed.story.credits.strip_edges() != "" and bool(d.get("credits", true))
	if credits:
		ev.add_child(_center(_button(_t("Credits"), Vector2(300, 50), true)))
	ev.add_child(_center(_button(_t("Back to title"), Vector2(300, 50), not credits)))


func _title_screen() -> void:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(PRESET_FULL_RECT)
	cc.mouse_filter = MOUSE_FILTER_IGNORE
	_ui.add_child(cc)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", int(14 * k))
	cc.add_child(tv)
	var title := str(d.get("title", ""))
	var tl := _label(title if title != "" else ed.story.get_title(), 64, HORIZONTAL_ALIGNMENT_CENTER)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.custom_minimum_size.x = 600 * k
	tv.add_child(tl)
	var total: int = ed.screen_map().get("_endings", []).size()
	if total > 0:
		var el := _label(_t("Endings discovered: %d / %d") % [0, total], 18, HORIZONTAL_ALIGNMENT_CENTER)
		el.modulate.a = 0.7
		tv.add_child(el)
	var sp := Control.new()
	sp.custom_minimum_size.y = 30 * k
	tv.add_child(sp)
	var items := ["New Game", "Load", "Settings"]
	if ed.story.credits.strip_edges() != "":
		items.append("Credits")
	for i in items.size():
		tv.add_child(_center(_button(_t(items[i]), Vector2(300, 50), i == 0)))


# --- small helpers ---------------------------------------------------------------------------

func _fs(px: float) -> int:
	return maxi(5, int(roundf(px * k)))


func _label(text: String, size_px: float, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", _fs(size_px))
	return l


## A player button (TramaPlayer._make_theme), drawn as a panel: never clickable.
func _button(text: String, min_size: Vector2, focused: bool) -> PanelContainer:
	var b := PanelContainer.new()
	b.mouse_filter = MOUSE_FILTER_IGNORE
	b.custom_minimum_size = min_size * k
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.08)
	sb.set_corner_radius_all(int(10 * k))
	sb.set_border_width_all(1)
	sb.border_color = Color(1, 1, 1, 0.6 if focused else 0.22)
	sb.set_content_margin_all(12 * k)
	b.add_theme_stylebox_override("panel", sb)
	var l := _label(text, 20, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = (min_size.x - 24) * k
	b.add_child(l)
	return b


func _center(c: Control) -> Control:
	c.size_flags_horizontal = SIZE_SHRINK_CENTER
	return c


func _arrow(text: String, step: int, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size.x = 22
	b.pressed.connect(_turn.bind(step))
	return b


func _character(who: String) -> Dictionary:
	for ch in ed.story.characters:
		if ch.get("id", "") == who or ch.get("name", "") == who:
			return ch
	return {}


## Same colour the player gives undeclared speakers.
static func _speaker_color(speaker: String) -> Color:
	var h := float(abs(speaker.hash()) % 360) / 360.0
	return Color.from_hsv(h, 0.35, 1.0)


## The player's interface strings, in the story's language.
func _t(text: String) -> String:
	var loc: String = ed.story.locale.left(2) if ed and ed.story else "en"
	return TramaPlayer.UI.get(loc, {}).get(text, text)


## The game's default font, white text: what TramaPlayer draws with when the
## project has no custom theme (the editor's own font and colours would not).
static func _player_theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = ThemeDB.fallback_font
		_theme.set_color("font_color", "Label", Color.WHITE)
		_theme.set_color("font_outline_color", "Label", Color.TRANSPARENT)
		_theme.set_constant("outline_size", "Label", 0)
		_theme.set_color("default_color", "RichTextLabel", Color.WHITE)
	return _theme
