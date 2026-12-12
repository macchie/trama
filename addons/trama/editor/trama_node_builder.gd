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
const PREVIEW_LINES := 6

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
	var col_in := Color(0.9, 0.9, 0.9)
	var col_out: Color = TYPE_COLORS.get(type, Color.WHITE).lightened(0.3)

	match type:
		"start":
			gn.add_child(row("Title", line_edit(d, "title", "Story title")))
			gn.add_child(row("Menu mood", mood_picker(d, "(calm)")))
			var n: int = ed.story.variables.size()
			gn.add_child(hint("%d variable%s  ·  edit in the Variables tab" % [n, "" if n == 1 else "s"]))
			gn.set_slot(0, false, 0, col_in, true, 0, col_out)
		"scene":
			gn.add_child(line_edit(d, "title", "Scene title (optional, shown on screen)"))
			gn.add_child(row("Mood", mood_picker(d)))
			var atmo := hint("")
			atmo.name = "Atmosphere"
			atmo.add_theme_font_size_override("font_size", 12)
			update_atmosphere(atmo, d)
			gn.add_child(atmo)
			gn.add_child(preview(d))
			gn.set_slot(0, true, 0, col_in, true, 0, col_out)
		"choice":
			gn.add_child(line_edit(d, "prompt", "Question shown to the player (optional)"))
			gn.set_slot(0, true, 0, col_in, false, 0, col_out)
			var opts: Array = d["options"]
			for i in opts.size():
				var r := HBoxContainer.new()
				var txt := line_edit(opts[i], "text", "Option %d text" % (i + 1), id + ".opt%d.text" % i)
				txt.custom_minimum_size.x = 200
				r.add_child(txt)
				var cond := line_edit(opts[i], "cond", "only if… (condition)", id + ".opt%d.cond" % i)
				cond.custom_minimum_size.x = 140
				cond.tooltip_text = "Optional condition, e.g.  gold >= 5 and not met_anna"
				r.add_child(cond)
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
				gn.set_slot(i + 1, false, 0, col_in, true, 0, col_out)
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
			gn.add_child(preview(d))
			gn.set_slot(0, true, 0, col_in, false, 0, col_out)
	return gn


## Read-only text preview, refreshed when the side panel edits the text.
func preview(d: Dictionary) -> Label:
	var l := Label.new()
	l.name = "Preview"
	l.custom_minimum_size = Vector2(340, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.8)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.tooltip_text = "Select the node to edit its text in the side panel"
	update_preview(l, d)
	return l


static func preview_text(d: Dictionary) -> String:
	if d["type"] == "end":
		var t: String = d.get("text", "")
		return t if t != "" else "(no epilogue text)"
	var shown := PackedStringArray()
	var total := 0
	for l in d.get("lines", []):
		var tx: String = l["text"].strip_edges()
		if tx == "":
			continue
		total += 1
		if shown.size() < PREVIEW_LINES:
			shown.append(tx.left(70) + ("…" if tx.length() > 70 else ""))
	if total == 0:
		return "(empty: select to write)"
	if total > PREVIEW_LINES:
		shown.append("… +%d more" % (total - PREVIEW_LINES))
	return "\n".join(shown)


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
	var cmds := 0
	for line in d.get("lines", []):
		var t: String = str(line["text"]).strip_edges()
		for c in ["@sfx", "@track", "@music", "@fx", "@ambience", "@tweak"]:
			if t.begins_with(c + " "):
				cmds += 1
				break
	if cmds > 0:
		parts.append("%d audio cue%s" % [cmds, "" if cmds == 1 else "s"])
	l.text = ("Atmosphere: " + "  ·  ".join(parts)) if not parts.is_empty() else ""
	l.visible = not parts.is_empty()


func update_preview(l: Label, d: Dictionary) -> void:
	l.text = preview_text(d)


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


func mood_picker(d: Dictionary, empty_label := "(keep current)") -> OptionButton:
	var ob := OptionButton.new()
	var names := TramaMoods.names()
	ob.add_item(empty_label)
	for n in names:
		ob.add_item(n)
	var idx := names.find(d.get("mood", ""))
	ob.select(idx + 1 if idx >= 0 else 0)
	ob.item_selected.connect(func(i):
		d["mood"] = "" if i == 0 else names[i - 1]
		ed.commit("Change mood")
		if ed.side and ed.side.has_method("show_node") and ed.side._shown == d.get("id", ""):
			ed.side.show_node.call_deferred(d["id"]))
	return ob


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
