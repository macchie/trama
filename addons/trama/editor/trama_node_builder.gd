@tool
extends RefCounted
## Builds the GraphNode for a story node. Short fields are edited inline;
## long text (scene lines, epilogues) is previewed here and edited in the
## side panel. Every change goes through editor.commit() for undo/redo.

const TYPE_LABELS := {"start": "START", "scene": "SCENE", "choice": "CHOICE",
	"branch": "BRANCH", "set": "SET VARIABLES", "jump": "JUMP", "call": "CALL",
	"return": "RETURN", "end": "ENDING"}
const TYPE_COLORS := {
	"start": Color(0.30, 0.62, 0.38), "scene": Color(0.27, 0.45, 0.70),
	"choice": Color(0.80, 0.55, 0.20), "branch": Color(0.55, 0.38, 0.72),
	"set": Color(0.42, 0.45, 0.50), "jump": Color(0.20, 0.55, 0.60),
	"call": Color(0.20, 0.55, 0.60), "return": Color(0.20, 0.55, 0.60),
	"end": Color(0.72, 0.27, 0.30)}
const PREVIEW_LINES := 3
const TYPE_ICONS := {"start": "Play", "scene": "Script", "choice": "Tools", "branch": "AnimationTree",
	"set": "Edit", "jump": "ArrowRight", "call": "AnimationTrackList", "return": "Back", "end": "Favorites"}
const PLAYABLE := ["start", "scene", "choice", "end"]
const Gallery := preload("res://addons/trama/editor/trama_mood_gallery.gd")
const Screen := preload("res://addons/trama/editor/trama_screen_preview.gd")
static var _speaker_re := RegEx.create_from_string("^\\s*([^:\\[\\]{}>@#]{1,40}):\\s+(.*)$")

var ed  # trama_editor.gd


func _init(editor) -> void:
	ed = editor


func build(d: Dictionary) -> GraphNode:
	var type: String = d["type"]
	var id: String = d["id"]
	var gn := GraphNode.new()
	gn.name = id
	gn.title = "%s   %s" % [TYPE_LABELS.get(type, type), id]
	gn.position_offset = TramaStory.get_pos(d)
	gn.set_meta("type", type)
	style(gn, TYPE_COLORS.get(type, Color.GRAY), false)
	_titlebar(gn, d)
	gn.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.double_click and e.button_index == MOUSE_BUTTON_LEFT and ed.has_method("open_script"):
			ed.open_script.call_deferred(id))
	var screens: bool = ed != null and "screens_enabled" in ed and ed.screens_enabled
	# with screens, the picture of the game screen is the node's first row
	# (no slot), in place of the colour strip
	if screens and type in ["start", "scene", "end", "choice"]:
		gn.add_child(Screen.new(ed, d))
	elif type in ["start", "scene", "end"]:
		var strip := TextureRect.new()
		strip.name = "Strip"
		strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		strip.stretch_mode = TextureRect.STRETCH_SCALE
		strip.custom_minimum_size.y = 22
		strip.mouse_filter = Control.MOUSE_FILTER_PASS
		gn.add_child(strip)
		update_strip(strip, d)
	var col_in := Color(0.9, 0.9, 0.9)
	var col_out: Color = TYPE_COLORS.get(type, Color.WHITE).lightened(0.3)

	match type:
		"start":
			gn.add_child(row("Title", line_edit(d, "title", "Story title")))
			gn.add_child(row("Menu mood", mood_picker(d, "(calm)")))
			var n: int = ed.story.variables.size()
			gn.add_child(hint("%d variable%s  ·  edit them in the Story tab" % [n, "" if n == 1 else "s"]))
			gn.set_slot(1, false, 0, col_in, true, 0, col_out)
		"scene":
			gn.add_child(line_edit(d, "title", "Scene title (optional, shown on screen)"))
			gn.add_child(row("Mood", mood_picker(d)))
			var atmo := hint("")
			atmo.name = "Atmosphere"
			atmo.add_theme_font_size_override("font_size", 12)
			update_atmosphere(atmo, d)
			gn.add_child(atmo)
			if not screens:
				gn.add_child(preview(d))
			gn.set_slot(1, true, 0, col_in, true, 0, col_out)
		"choice":
			var base := 1 if screens else 0
			gn.add_child(line_edit(d, "prompt", "Question shown to the player (optional)"))
			gn.set_slot(base, true, 0, col_in, false, 0, col_out)
			var opts: Array = d["options"]
			for i in opts.size():
				var r := HBoxContainer.new()
				var num := Label.new()
				num.text = "%d" % (i + 1)
				num.modulate.a = 0.5
				r.add_child(num)
				var txt := line_edit(opts[i], "text", "Option %d text" % (i + 1), id + ".opt%d.text" % i)
				txt.custom_minimum_size.x = 230
				txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				r.add_child(txt)
				r.add_child(cond_chip(opts[i], id + ".opt%d.cond" % i))
				r.add_child(once_toggle(opts[i], id))
				var del := Button.new()
				del.text = "✕"
				del.flat = true
				del.tooltip_text = "Remove option"
				del.disabled = opts.size() <= 1
				del.pressed.connect(func():
					opts.remove_at(i)
					ed.commit("Remove option")
					ed.rebuild_node.call_deferred(id))
				r.add_child(del)
				gn.add_child(r)
				gn.set_slot(base + i + 1, false, 0, col_in, true, 0, col_out)
			var add := Button.new()
			add.text = "+ Option"
			add.pressed.connect(func():
				opts.append(ed.story.new_option())
				ed.commit("Add option")
				ed.rebuild_node.call_deferred(id))
			gn.add_child(add)
		"branch":
			var c := line_edit(d, "cond", "condition, e.g. gold >= 10")
			c.custom_minimum_size.x = 240
			gn.add_child(c)
			gn.set_slot(0, true, 0, col_in, false, 0, col_out)
			var t := hint("true  ➜")
			t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			gn.add_child(t)
			gn.set_slot(1, false, 0, col_in, true, 0, Color(0.5, 0.85, 0.5))
			var f := hint("false  ➜")
			f.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			gn.add_child(f)
			gn.set_slot(2, false, 0, col_in, true, 0, Color(0.9, 0.5, 0.5))
		"set":
			var te := TextEdit.new()
			te.text = d.get("code", "")
			te.placeholder_text = "gold += 5\nmet_anna = true"
			te.custom_minimum_size = Vector2(240, 70)
			te.text_changed.connect(func():
				d["code"] = te.text
				ed.commit("Edit " + id + ".code", true))
			gn.add_child(te)
			gn.set_slot(0, true, 0, col_in, true, 0, col_out)
		"jump", "call":
			gn.add_child(row("Story", story_picker(d)))
			gn.add_child(row("Node", target_picker(d)))
			gn.set_slot(0, true, 0, col_in, type == "call", 0, col_out)
			if type == "call":
				gn.add_child(hint("continues here after a Return  ➜"))
		"return":
			gn.add_child(hint("Back to the node after the last Call"))
			gn.set_slot(0, true, 0, col_in, false, 0, col_out)
		"end":
			gn.add_child(line_edit(d, "title", "Ending title"))
			gn.add_child(row("Mood", mood_picker(d, "(keep the scene's)")))
			if not bool(d.get("credits", true)):
				gn.add_child(hint("no credits for this ending"))
			if not screens:
				gn.add_child(preview(d))
			gn.set_slot(1, true, 0, col_in, false, 0, col_out)
	var prob := Label.new()
	prob.name = "Problem"
	prob.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prob.custom_minimum_size.x = 240
	prob.add_theme_color_override("font_color", Color(1, 0.45, 0.45))
	prob.add_theme_font_size_override("font_size", 12)
	prob.visible = false
	gn.add_child(prob)
	return gn


## Shows the node's first problem inside it (or hides the line).
func set_problems(gn: GraphNode, msgs: Array) -> void:
	var l: Label = gn.get_node_or_null("Problem")
	if l == null:
		return
	l.visible = not msgs.is_empty()
	if not msgs.is_empty():
		l.text = "⚠ " + str(msgs[0]) + ("  (+%d more)" % (msgs.size() - 1) if msgs.size() > 1 else "")


## Type icon on the left of the title bar, ▶ "play from here" on the right.
func _titlebar(gn: GraphNode, d: Dictionary) -> void:
	var hb := gn.get_titlebar_hbox()
	var ic: String = TYPE_ICONS.get(d["type"], "")
	if ed.has_theme_icon(ic, "EditorIcons"):
		var tr := TextureRect.new()
		tr.texture = ed.get_theme_icon(ic, "EditorIcons")
		tr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(tr, false, Node.INTERNAL_MODE_FRONT)
	if d["type"] in PLAYABLE and ed.has_method("play_here"):
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		if ed.has_theme_icon("PlayStart", "EditorIcons"):
			b.icon = ed.get_theme_icon("PlayStart", "EditorIcons")
		else:
			b.text = "▶"
		b.tooltip_text = "Play from here, in the Test tab (unsaved changes included)"
		var id: String = d["id"]
		b.pressed.connect(func(): ed.play_here(id))
		hb.add_child(b)


## Optional condition of a choice option: a small "if" button until there
## is one, then a tinted field.
func cond_chip(o: Dictionary, action: String) -> Control:
	var box := HBoxContainer.new()
	var le := line_edit(o, "cond", "condition", action)
	le.custom_minimum_size.x = 130
	le.tooltip_text = "Show this option only if… e.g.  gold >= 5 and not met_anna"
	le.add_theme_color_override("font_color", Color(0.75, 0.6, 1.0))
	var b := Button.new()
	b.text = "if…"
	b.flat = true
	b.tooltip_text = "Add a condition: the option is hidden when it's false"
	var has := str(o.get("cond", "")).strip_edges() != ""
	le.visible = has
	b.visible = not has
	b.pressed.connect(func():
		b.visible = false
		le.visible = true
		le.grab_focus())
	le.focus_exited.connect(func():
		if le.text.strip_edges() == "":
			le.visible = false
			b.visible = true)
	box.add_child(b)
	box.add_child(le)
	return box


## "1×": the option disappears once the player has picked it (hubs).
func once_toggle(o: Dictionary, id: String) -> Button:
	var b := Button.new()
	b.text = "1×"
	b.flat = true
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.button_pressed = o.get("once", false)
	b.modulate.a = 1.0 if b.button_pressed else 0.45
	b.tooltip_text = "Once: the option is hidden after the player has picked it\n(handy in hubs: \"visit the bar\" only the first time). [once] in the text format."
	b.toggled.connect(func(on):
		if on:
			o["once"] = true
		else:
			o.erase("once")
		b.modulate.a = 1.0 if on else 0.45
		ed.commit("Toggle once on " + id))
	return b


## Colours of the node's atmosphere (mood + scene overrides) as a thin bar.
func update_strip(strip: TextureRect, d: Dictionary) -> void:
	var m: String = d.get("mood", "")
	var ov: Dictionary = d.get("mood_override", {})
	if m == "" and d["type"] == "start":
		m = "calm"
	strip.visible = m != "" or not ov.is_empty()
	if strip.visible:
		var preset := TramaMoods.get_preset(m if m != "" else "calm", ov)
		# a real frame of the mood's 3D scene (cached); gradient until it renders
		strip.texture = Gallery.thumb(preset, func(t):
			if is_instance_valid(strip):
				strip.texture = t)
		strip.tooltip_text = ("Mood: " + m if m != "" else "Keeps the previous atmosphere") + (" (+%d changes)" % ov.size() if not ov.is_empty() else "")


## Read-only text preview, refreshed when the text is edited elsewhere.
## Shows what the player reads: dialogue and narration, no commands.
func preview(d: Dictionary) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.name = "Preview"
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.custom_minimum_size = Vector2(340, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.tooltip_text = "Select the node to edit its text in the Node tab, or double-click it to open the script"
	update_preview(l, d)
	return l


static func preview_text(d: Dictionary, colors: Dictionary = {}) -> String:
	if d["type"] == "end":
		var t: String = d.get("text", "")
		return _esc(t.left(220) + ("…" if t.length() > 220 else "")) if t != "" else "[i][color=#888]no epilogue text[/color][/i]"
	var shown := PackedStringArray()
	var total := 0
	var words := 0
	var cues := 0
	for l in d.get("lines", []):
		var tx: String = str(l["text"]).strip_edges()
		if tx.begins_with("@"):
			cues += 1
			continue
		if not TramaStory.is_text_line(tx):
			continue
		total += 1
		words += tx.split(" ", false).size()
		if shown.size() >= PREVIEW_LINES:
			continue
		var m := _speaker_re.search(tx) if not tx.begins_with(">") else null
		if m and m.get_string(1).strip_edges().split(" ", false).size() <= 3:
			var who := m.get_string(1).strip_edges()
			var col: Color = colors.get(who, Color(0.48, 0.78, 1.0))
			shown.append("[color=#%s][b]%s[/b][/color]  %s" % [col.to_html(false), _esc(who), _esc(_cut(m.get_string(2)))])
		else:
			shown.append("[color=#d8d8d8]%s[/color]" % _esc(_cut(tx.trim_prefix(">").strip_edges())))
	if total == 0:
		return "[i][color=#888]empty: select the node and write[/color][/i]" + ("\n[color=#888]%d cue%s[/color]" % [cues, "" if cues == 1 else "s"] if cues > 0 else "")
	var foot := PackedStringArray()
	if total > PREVIEW_LINES:
		foot.append("+%d more" % (total - PREVIEW_LINES))
	foot.append("%d line%s · %d words" % [total, "" if total == 1 else "s", words])
	if cues > 0:
		foot.append("%d cue%s" % [cues, "" if cues == 1 else "s"])
	return "\n".join(shown) + "\n[color=#808080][font_size=12]%s[/font_size][/color]" % "  ·  ".join(foot)


static func _cut(t: String) -> String:
	return t.left(52) + ("…" if t.length() > 52 else "")


static func _esc(t: String) -> String:
	return t.replace("[", "[lb]")


## One-line summary of a scene's atmosphere overrides and audio commands.
func update_atmosphere(l: Label, d: Dictionary) -> void:
	var ov: Dictionary = d.get("mood_override", {})
	var parts := PackedStringArray()
	if str(ov.get("track.file", "")) != "":
		parts.append("♪ " + str(ov["track.file"]).get_file())
	var fx := ov.keys().filter(func(k): return k.begins_with("fx."))
	if not fx.is_empty():
		parts.append("fx")
	var other := ov.size() - fx.size() - (1 if ov.has("track.file") else 0)
	if other > 0:
		parts.append("+%d tweak%s" % [other, "" if other == 1 else "s"])
	l.text = "  ·  ".join(parts)
	l.visible = not parts.is_empty()


func update_preview(l: Control, d: Dictionary) -> void:
	if l.has_method("refresh"):
		l.set("d", d)
		l.call("refresh")
		return
	var colors := {}
	for ch in ed.story.characters:
		if str(ch.get("color", "")) != "":
			colors[str(ch.get("id", ""))] = Color(str(ch["color"]))
			if str(ch.get("name", "")) != "":
				colors[str(ch["name"])] = Color(str(ch["color"]))
	(l as RichTextLabel).text = preview_text(d, colors)


## mark: "" normal, "visited" (green border), "current" (yellow border),
## used by the Preview tab. Problems (red) take priority.
func style(gn: GraphNode, color: Color, has_problem: bool, mark := "") -> void:
	var border := Color.TRANSPARENT
	if has_problem:
		border = Color(1, 0.3, 0.3)
	elif mark == "current":
		border = Color(1, 0.85, 0.3)
	elif mark == "visited":
		border = Color(0.45, 0.9, 0.5)
	for key in ["titlebar", "titlebar_selected"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color if key == "titlebar" else color.lightened(0.15)
		sb.corner_radius_top_left = 6
		sb.corner_radius_top_right = 6
		sb.set_content_margin_all(6)
		sb.content_margin_left = 10
		if border.a > 0.0:
			sb.border_color = border
			sb.set_border_width_all(3 if mark == "current" and not has_problem else 2)
		gn.add_theme_stylebox_override(key, sb)


func row(label: String, field: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 48
	h.add_child(l)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(field)
	return h


func hint(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate.a = 0.7
	return l


func line_edit(data: Dictionary, key: String, placeholder: String, action := "") -> LineEdit:
	var le := LineEdit.new()
	le.text = str(data.get(key, ""))
	le.placeholder_text = placeholder
	le.custom_minimum_size.x = 220
	var act := action if action != "" else "Edit %s.%s" % [data.get("id", "?"), key]
	le.text_changed.connect(func(t):
		data[key] = t
		ed.commit(act, true))
	return le


func mood_picker(d: Dictionary, empty_label := "(keep current)") -> Button:
	return mood_button(ed, d.get("mood", ""), d.get("mood_override", {}), empty_label, func(m):
		d["mood"] = m
		ed.commit("Change mood")
		ed.rebuild_node.call_deferred(d["id"])
		if ed.side and ed.side.has_method("show_node") and ed.side._shown == d.get("id", ""):
			ed.side.show_node.call_deferred(d["id"]))


## A button showing a mood (colour swatch + name) that opens the mood gallery.
static func mood_button(editor, mood: String, overrides: Dictionary, empty_label: String, on_pick: Callable) -> Button:
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text = (mood if mood != "" else empty_label) + "  ▾"
	b.tooltip_text = (mood + ": " + TramaMoods.describe(mood) if mood != "" else empty_label) + "\nClick to pick a mood from the gallery"
	b.add_theme_constant_override("icon_max_width", 32)
	b.icon = Gallery.thumb(TramaMoods.get_preset(mood if mood != "" else "calm", overrides), func(t):
		if is_instance_valid(b):
			b.icon = t)
	if mood == "":
		b.modulate.a = 0.75
	b.pressed.connect(func():
		var r := Rect2(b.get_screen_position(), b.size * b.get_global_transform_with_canvas().get_scale())
		editor.mood_gallery().open_for(r, mood, empty_label, on_pick))
	return b


func story_picker(d: Dictionary) -> OptionButton:
	var ob := OptionButton.new()
	var fill := func():
		ob.clear()
		ob.add_item("(this story)")
		ob.set_item_metadata(0, "")
		var sel := 0
		for p in ed.find_stories():
			if p == ed.story.path:
				continue
			ob.add_item(p)
			ob.set_item_metadata(ob.item_count - 1, p)
			if p == d.get("story", ""):
				sel = ob.item_count - 1
		if d.get("story", "") != "" and sel == 0:
			ob.add_item(d["story"] + "  (missing)")
			ob.set_item_metadata(ob.item_count - 1, d["story"])
			sel = ob.item_count - 1
		ob.select(sel)
	fill.call()
	ob.get_popup().about_to_popup.connect(fill)
	ob.item_selected.connect(func(i):
		d["story"] = ob.get_item_metadata(i)
		d["target"] = ""
		ed.commit("Change target story")
		ed.rebuild_node.call_deferred(d["id"]))
	return ob


func target_picker(d: Dictionary) -> OptionButton:
	var ob := OptionButton.new()
	var fill := func():
		ob.clear()
		ob.add_item("(start)")
		ob.set_item_metadata(0, "")
		var sel := 0
		var s: TramaStory = ed.resolve_story(d.get("story", ""))
		if s:
			var ids := s.nodes.keys()
			ids.sort()
			for nid in ids:
				var n: Dictionary = s.nodes[nid]
				if n["type"] == "start":
					continue
				var label: String = nid
				if str(n.get("title", "")) != "":
					label += "  ·  " + str(n["title"])
				ob.add_item(label)
				ob.set_item_metadata(ob.item_count - 1, nid)
				if nid == d.get("target", ""):
					sel = ob.item_count - 1
		ob.select(sel)
	fill.call()
	ob.get_popup().about_to_popup.connect(fill)
	ob.item_selected.connect(func(i):
		d["target"] = ob.get_item_metadata(i)
		ed.commit("Change target node"))
	return ob
