@tool
class_name TramaTextFormat
extends RefCounted
## A screenplay-like plain-text form of a story, for writing in any text
## editor and round-tripping with the graph. Example:
##
##   title: The Last Light
##   locale: en
##   description: A lighthouse, a storm, one night.   (optional, for libraries)
##   cover: res://covers/lighthouse.png                (optional, for libraries)
##   var oil: int = 2
##   char K = "Old Keeper" #ffcc66 blip 60
##
##   === start_1 | start
##   -> arrival
##
##   === arrival | scene | mood: mystery | "Gull Rock, dusk"
##   The ferry leaves you on the rocks.        #id:tyohww
##   K: You're the replacement?
##   -> what_now
##
##   === what_now | choice | "What do you do?" | timeout: 5 -> 2
##   * Ask about the cellar [if not has_key] -> ask
##   * Climb to the lamp -> climb
##
##   === check_oil | branch: oil >= 4
##   true -> light
##   false -> dim
##
##   === give | set
##   trust += 1
##   -> next_scene
##
##   === letters | call: res://stories/chapter_two.json @ scene_letters
##   -> what_now
##
##   === elsewhere | jump: res://chapter2.json
##   === back | return
##
##   === good_end | end | "The Light Holds" | mood: joyful
##   Epilogue text, any number of lines.
##
## Optional per-node fields: "at: x,y" (canvas position), "chapter: \"Name\""
## (the chapter frame it belongs to), "tweak: {json}"
## (atmosphere overrides, dotted keys), "transition: 3" (seconds); "mood:",
## "tweak:" and "transition:" also work on start (the title screen) and end
## (the ending screen and its credits) nodes; "credits: off" on an end skips
## the credits for that ending.
##
## The credits are written once, in a block at the end of the file:
##   === credits
##   # The Last Light
##   ## Story
##   Writing: Ada
##   Thanks for playing.
## Trailing "#id:xxxx" tags keep line/option ids stable; lines without one
## get a new id. Nodes without "at:" are laid out automatically.

const ID_TAG := "  #id:"

## Colours given to chapters that are new in the text.
const CHAPTER_COLORS := ["#3a4a5a", "#4a3a5a", "#3a5a4a", "#5a4a3a", "#3a5a5a", "#5a3a4a"]
static var _id_re := RegEx.create_from_string("\\s+#id:([a-z0-9]+)\\s*$")
static var _once_re := RegEx.create_from_string("\\s*\\[once\\]")
static var _opt_re := RegEx.create_from_string("^\\*\\s*(.*?)\\s*(?:\\[if\\s+(.*)\\])?\\s*->\\s*(\\S*)\\s*$")


static func export_text(s: TramaStory, include_ids := true, include_pos := true) -> String:
	var out := PackedStringArray()
	out.append("title: " + s.get_title())
	out.append("locale: " + s.locale)
	if s.description != "":
		out.append("description: " + s.description)
	if s.cover != "":
		out.append("cover: " + s.cover)
	for v in s.variables:
		out.append("var %s: %s = %s" % [v["name"], v["type"], TramaScript.literal(v["default"])])
	for ch in s.characters:
		out.append("char %s = %s %s blip %d" % [ch.get("id", ""), JSON.stringify(ch.get("name", "")), ch.get("color", "#ffffff"), int(ch.get("blip", 64))])
	for ch in s.characters:
		var portraits: Dictionary = ch.get("portraits", {})
		var exprs := portraits.keys()
		exprs.sort_custom(func(x, y): return x == "default" or (y != "default" and x < y))
		for expr in exprs:
			out.append("portrait %s%s = %s" % [ch.get("id", ""), "" if expr == "default" else " " + expr, portraits[expr]])
	var chapter_of := {}
	for f in s.frames:
		for n in f.get("nodes", []):
			chapter_of[n] = str(f.get("title", ""))
	var ids := _ordered_ids(s)
	for id in ids:
		var d: Dictionary = s.nodes[id]
		out.append("")
		var head := PackedStringArray(["=== " + id])
		match d["type"]:
			"branch": head.append("branch: " + str(d.get("cond", "")))
			"jump", "call":
				var target := str(d.get("story", ""))
				if str(d.get("target", "")) != "":
					target += (" @ " if target != "" else "@ ") + str(d["target"])
				head.append(d["type"] + (": " + target if target != "" else ""))
			_: head.append(d["type"])
		var atmo: bool = d["type"] in ["scene", "start", "end"]
		if atmo and str(d.get("mood", "")) != "":
			head.append("mood: " + d["mood"])
		var title := str(d.get("prompt", "")) if d["type"] == "choice" else str(d.get("title", ""))
		if title != "" and d["type"] in ["scene", "choice", "end", "start"]:
			head.append(JSON.stringify(title))
		if d["type"] == "choice" and float(d.get("timeout", 0.0)) > 0.0:
			head.append("timeout: %s -> %d" % [str(d["timeout"]), int(d.get("timeout_option", 0)) + 1])
		if atmo and float(d.get("transition", -1.0)) >= 0.0:
			head.append("transition: " + str(d["transition"]))
		if atmo and not d.get("mood_override", {}).is_empty():
			head.append("tweak: " + JSON.stringify(d["mood_override"]))
		if d["type"] == "end" and not bool(d.get("credits", true)):
			head.append("credits: off")
		if chapter_of.has(id):
			head.append("chapter: " + JSON.stringify(chapter_of[id]))
		if include_pos:
			var p := TramaStory.get_pos(d)
			head.append("at: %d,%d" % [int(p.x), int(p.y)])
		out.append(" | ".join(head))
		match d["type"]:
			"start":
				out.append("-> " + d.get("next", ""))
			"scene":
				for l in d["lines"]:
					var t: String = l["text"]
					out.append(t + (ID_TAG + l["id"] if include_ids and TramaStory.is_text_line(t) else ""))
				out.append("-> " + d.get("next", ""))
			"choice":
				for o in d["options"]:
					var line := "* " + str(o.get("text", ""))
					if str(o.get("cond", "")) != "":
						line += " [if " + o["cond"] + "]"
					if o.get("once", false):
						line += " [once]"
					line += " -> " + str(o.get("next", ""))
					if include_ids:
						line += ID_TAG + str(o.get("id", ""))
					out.append(line)
			"branch":
				out.append("true -> " + d.get("next_true", ""))
				out.append("false -> " + d.get("next_false", ""))
			"set":
				for l in str(d.get("code", "")).split("\n"):
					if l.strip_edges() != "":
						out.append(l.strip_edges())
				out.append("-> " + d.get("next", ""))
			"call":
				out.append("-> " + d.get("next", ""))
			"end":
				if str(d.get("text", "")) != "":
					out.append(d["text"])
	if s.credits.strip_edges() != "":
		out.append("")
		out.append("=== credits")
		out.append(s.credits.strip_edges())
	return "\n".join(out) + "\n"


## Parses text into a story. `base` (optional) donates uid, path, frames and
## the positions of nodes that keep their id. Returns {story, errors}.
static func import_text(text: String, base: TramaStory = null) -> Dictionary:
	var s := TramaStory.new()
	var errors := []
	if base:
		s.uid = base.uid
		s.path = base.path
		s.frames = base.frames.duplicate(true)
		s.locale = base.locale
	var title := ""
	var cur: Dictionary = {}
	var body := PackedStringArray()
	var lines := text.replace("\r", "").split("\n")
	var placed := {}
	var chapters: Array = []  # [[title, [ids]]] in order of appearance
	var skipping := false
	var in_credits := false
	var credits := PackedStringArray()
	for n in lines.size():
		var raw: String = lines[n]
		var line := raw.strip_edges()
		if line.begins_with("=== "):
			if not cur.is_empty():
				_finish_node(s, cur, body, errors)
			body.clear()
			# the story's credits: "=== credits", then the lines as they are
			in_credits = line.substr(4).strip_edges() in ["credits", "credits | credits"]
			if in_credits:
				cur = {}
				skipping = false
				continue
			cur = _parse_header(line.substr(4), n + 1, errors)
			skipping = cur.is_empty()
			if cur.is_empty():
				continue
			if s.nodes.has(cur["id"]):
				errors.append("Line %d: duplicate node id '%s'." % [n + 1, cur["id"]])
			if cur.has("_at"):
				placed[cur["id"]] = true
			elif base and base.nodes.has(cur["id"]):
				cur["pos"] = base.nodes[cur["id"]]["pos"]
				placed[cur["id"]] = true
			cur.erase("_at")
			if cur.has("_chapter"):
				var ct: String = cur["_chapter"]
				var found := false
				for c in chapters:
					if c[0] == ct:
						c[1].append(cur["id"])
						found = true
				if not found:
					chapters.append([ct, [cur["id"]]])
				cur.erase("_chapter")
			s.nodes[cur["id"]] = cur
			continue
		if in_credits:
			credits.append(line)
			continue
		if skipping:
			continue
		if cur.is_empty():
			if line == "" or line.begins_with("//"):
				continue
			if line.begins_with("title:"):
				title = line.substr(6).strip_edges()
			elif line.begins_with("locale:"):
				s.locale = line.substr(7).strip_edges()
			elif line.begins_with("description:"):
				s.description = line.substr(12).strip_edges()
			elif line.begins_with("cover:"):
				s.cover = line.substr(6).strip_edges()
			elif line.begins_with("var "):
				var m := RegEx.create_from_string("^var\\s+(\\w+)\\s*(?::\\s*(\\w+))?\\s*=\\s*(.+)$").search(line)
				if m == null:
					errors.append("Line %d: can't read variable '%s'." % [n + 1, line])
					continue
				var tmp := {}
				TramaScript.run("x = " + m.get_string(3), tmp)
				var type := m.get_string(2) if m.get_string(2) != "" else TramaStory.infer_type(tmp.get("x"))
				s.variables.append({"name": m.get_string(1), "type": type, "default": TramaStory.coerce(tmp.get("x"), type)})
			elif line.begins_with("portrait "):
				var m := RegEx.create_from_string("^portrait\\s+(\\S+)(?:\\s+(\\S+))?\\s*=\\s*(\\S+)\\s*$").search(line)
				var ch := {}
				if m:
					for c in s.characters:
						if c.get("id", "") == m.get_string(1):
							ch = c
				if m == null or ch.is_empty():
					errors.append("Line %d: can't read portrait '%s' (portrait <character id> [expression] = res://path.png, after the char line)." % [n + 1, line])
					continue
				if not ch.has("portraits"):
					ch["portraits"] = {}
				var expr := m.get_string(2) if m.get_string(2) != "" else "default"
				ch["portraits"][expr] = m.get_string(3)
			elif line.begins_with("char "):
				var m := RegEx.create_from_string("^char\\s+(.+?)\\s*=\\s*(\"(?:[^\"\\\\]|\\\\.)*\")\\s*(#[0-9a-fA-F]{6})?\\s*(?:blip\\s+(\\d+))?\\s*$").search(line)
				if m == null:
					errors.append("Line %d: can't read character '%s'." % [n + 1, line])
					continue
				s.characters.append({"id": m.get_string(1), "name": JSON.parse_string(m.get_string(2)),
					"color": m.get_string(3) if m.get_string(3) != "" else "#ffffff",
					"blip": int(m.get_string(4)) if m.get_string(4) != "" else 64})
			else:
				errors.append("Line %d: text before the first '=== node' header." % (n + 1))
			continue
		body.append(raw)
	if not cur.is_empty():
		_finish_node(s, cur, body, errors)
	s.credits = "\n".join(credits).strip_edges()
	if s.get_start_id() == "":
		var st := s.add_node("start", Vector2.ZERO)
		errors.append("No start node: added '%s'." % st["id"])
	if title != "":
		s.nodes[s.get_start_id()]["title"] = title
	_auto_layout(s, placed, chapters)
	# chapters written in the text replace the base's (which keep their
	# colour, place and folding when the title matches)
	if not chapters.is_empty():
		var frames := []
		for i in chapters.size():
			var f := {}
			if base:
				for bf in base.frames:
					if str(bf.get("title", "")) == chapters[i][0]:
						f = bf.duplicate(true)
			if f.is_empty():
				f = {"title": chapters[i][0], "color": CHAPTER_COLORS[i % CHAPTER_COLORS.size()], "pos": [0, 0]}
			# keep the base's order of nodes, new ones after
			var listed: Array = chapters[i][1]
			var ordered := []
			for nid in f.get("nodes", []):
				if listed.has(nid):
					ordered.append(nid)
			for nid in listed:
				if not ordered.has(nid):
					ordered.append(nid)
			f["nodes"] = ordered
			frames.append(f)
		# and the base's order of chapters
		if base:
			var order := {}
			for k in base.frames.size():
				order[str(base.frames[k].get("title", ""))] = k
			var idx := {}
			for k in frames.size():
				idx[frames[k]] = k
			frames.sort_custom(func(x, y):
				var ox: int = order.get(str(x["title"]), 1000 + idx[x])
				var oy: int = order.get(str(y["title"]), 1000 + idx[y])
				return ox < oy)
		var used := {}
		for f in frames:
			if f.has("id") and not used.has(f["id"]):
				used[f["id"]] = true
			else:
				f.erase("id")
		var n := 1
		for f in frames:
			if not f.has("id"):
				while used.has("frame_%d" % n):
					n += 1
				f["id"] = "frame_%d" % n
				used[f["id"]] = true
		s.frames = frames
	return {"story": s, "errors": errors}


static func _parse_header(h: String, line_no: int, errors: Array) -> Dictionary:
	var parts := _split_header(h)
	var id := parts[0].strip_edges()
	if id == "" or parts.size() < 2:
		errors.append("Line %d: a header needs '=== id | type'." % line_no)
		return {}
	var tp := parts[1].strip_edges()
	var type := tp.split(":")[0].strip_edges()
	if not TramaStory.TYPES.has(type):
		errors.append("Line %d: unknown node type '%s'." % [line_no, type])
		return {}
	var d := TramaStory.make_node(type)
	d["id"] = id
	d["pos"] = [0, 0]
	var arg := tp.substr(tp.find(":") + 1).strip_edges() if tp.find(":") != -1 else ""
	match type:
		"branch":
			d["cond"] = arg
		"jump", "call":
			var at := arg.find("@")
			d["story"] = (arg.substr(0, at) if at != -1 else arg).strip_edges()
			d["target"] = arg.substr(at + 1).strip_edges() if at != -1 else ""
	for i in range(2, parts.size()):
		var p := parts[i].strip_edges()
		if p.begins_with("\""):
			var v = JSON.parse_string(p)
			if type == "choice":
				d["prompt"] = str(v)
			else:
				d["title"] = str(v)
		elif p.begins_with("mood:"):
			d["mood"] = p.substr(5).strip_edges()
		elif p.begins_with("at:"):
			var xy := p.substr(3).split(",")
			if xy.size() == 2:
				d["pos"] = [xy[0].to_float(), xy[1].to_float()]
				d["_at"] = true
		elif p.begins_with("timeout:"):
			var tv := p.substr(8).split("->")
			d["timeout"] = tv[0].strip_edges().to_float()
			d["timeout_option"] = max(0, tv[1].strip_edges().to_int() - 1) if tv.size() > 1 else 0
		elif p.begins_with("chapter:"):
			var cv := p.substr(8).strip_edges()
			var v = JSON.parse_string(cv) if cv.begins_with("\"") else cv
			d["_chapter"] = str(v)
		elif p.begins_with("credits:"):
			d["credits"] = not (p.substr(8).strip_edges().to_lower() in ["off", "no", "false", "0"])
		elif p.begins_with("transition:"):
			var tv := p.substr(11).strip_edges()
			if tv.is_valid_float():
				d["transition"] = tv.to_float()
			else:
				errors.append("Line %d: transition must be a number of seconds." % line_no)
		elif p.begins_with("tweak:"):
			var v = JSON.parse_string(p.substr(6).strip_edges())
			if v is Dictionary:
				d["mood_override"] = v
			else:
				errors.append("Line %d: tweak must be a JSON object, e.g. tweak: {\"fx.reverb\": 0.4}." % line_no)
		else:
			errors.append("Line %d: unknown header field '%s'." % [line_no, p])
	return d


## Splits on " | " but not inside quotes or {json}.
static func _split_header(h: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	var in_q := false
	var depth := 0
	var i := 0
	while i < h.length():
		var c := h[i]
		if c == "\"" and (i == 0 or h[i - 1] != "\\"):
			in_q = not in_q
		elif not in_q and c == "{":
			depth += 1
		elif not in_q and c == "}":
			depth -= 1
		if c == "|" and not in_q and depth == 0:
			out.append(cur)
			cur = ""
		else:
			cur += c
		i += 1
	out.append(cur)
	return out


static func _finish_node(s: TramaStory, d: Dictionary, body: PackedStringArray, errors: Array) -> void:
	# drop trailing blank lines
	var lines := Array(body)
	while not lines.is_empty() and str(lines.back()).strip_edges() == "":
		lines.pop_back()
	var next := ""
	if not lines.is_empty() and str(lines.back()).strip_edges().begins_with("->"):
		next = str(lines.pop_back()).strip_edges().substr(2).strip_edges()
	match d["type"]:
		"start", "call":
			d["next"] = next
		"scene":
			d["next"] = next
			var used := s._used_sub_ids()
			for l in lines:
				var t := str(l).strip_edges()
				var m := _id_re.search(t)
				var id := ""
				if m:
					id = m.get_string(1)
					t = t.substr(0, m.get_start()).strip_edges()
				if id == "" or used.has(id):
					id = s._unique_sub_id()
				used[id] = true
				d["lines"].append({"id": id, "text": t})
		"set":
			d["next"] = next
			d["code"] = "\n".join(PackedStringArray(lines.map(func(x): return str(x).strip_edges())))
		"choice":
			var used_opts := s._used_sub_ids()
			for l in lines:
				var t := str(l).strip_edges()
				if t == "":
					continue
				var oid := ""
				var m := _id_re.search(t)
				if m:
					oid = m.get_string(1)
					t = t.substr(0, m.get_start()).strip_edges()
				var once := _once_re.search(t) != null
				if once:
					t = _once_re.sub(t, "", true)
				var om := _opt_re.search(t)
				if om == null:
					errors.append("%s: can't read option '%s' (expected: * text [if cond] -> target)." % [d["id"], t])
					continue
				if oid == "" or used_opts.has(oid):
					oid = s._unique_sub_id()
				used_opts[oid] = true
				var opt := {"id": oid, "text": om.get_string(1),
					"cond": om.get_string(2).strip_edges(), "next": om.get_string(3)}
				if once:
					opt["once"] = true
				d["options"].append(opt)
		"branch":
			for l in lines:
				var t := str(l).strip_edges()
				if t.begins_with("true"):
					d["next_true"] = t.substr(t.find("->") + 2).strip_edges() if t.find("->") != -1 else ""
				elif t.begins_with("false"):
					d["next_false"] = t.substr(t.find("->") + 2).strip_edges() if t.find("->") != -1 else ""
		"end":
			d["text"] = "\n".join(PackedStringArray(lines.map(func(x): return str(x).strip_edges()))).strip_edges()


## Places nodes without a position in columns by distance from the start.
## Places nodes without a position: columns by distance from the start,
## each column stacked by the nodes' (estimated) heights. With chapters,
## every chapter gets its own band, so their frames don't overlap.
static func _auto_layout(s: TramaStory, placed: Dictionary, chapters: Array = []) -> void:
	var depth := {s.get_start_id(): 0}
	var queue := [s.get_start_id()]
	while not queue.is_empty():
		var id: String = queue.pop_front()
		var d: Dictionary = s.nodes[id]
		for p in TramaStory.out_count(d):
			var t := TramaStory.get_out(d, p)
			if t != "" and s.nodes.has(t) and not depth.has(t):
				depth[t] = depth[id] + 1
				queue.append(t)
	var deepest: int = depth.values().max() if not depth.is_empty() else 0
	var max_x := 0.0
	for id in placed:
		max_x = max(max_x, TramaStory.get_pos(s.nodes[id]).x)
	var offset_x := max_x + 520.0 if not placed.is_empty() else 0.0
	# groups of unplaced nodes: one per chapter, then the rest
	var groups := []
	var grouped := {}
	for c in chapters:
		var g := []
		for id in c[1]:
			if s.nodes.has(id) and not placed.has(id) and not grouped.has(id):
				g.append(id)
				grouped[id] = true
		if not g.is_empty():
			groups.append(g)
	var rest := []
	for id in _ordered_ids(s):
		if not placed.has(id) and not grouped.has(id):
			rest.append(id)
	if not rest.is_empty():
		groups.push_front(rest)  # the start and anything outside chapters, first
	var y := 0.0
	for g in groups:
		var min_col := 1 << 30
		for id in g:
			min_col = mini(min_col, depth.get(id, deepest + 1))
		var heights := {}
		var band := 0.0
		for id in g:
			var col: int = depth.get(id, deepest + 1) - (min_col if not chapters.is_empty() else 0)
			var top: float = heights.get(col, 0.0)
			s.nodes[id]["pos"] = [offset_x + col * 460.0, y + top]
			heights[col] = top + _estimated_height(s.nodes[id]) + 40.0
			band = maxf(band, heights[col])
		y += band + (160.0 if not chapters.is_empty() else 0.0)


## Roughly how tall the editor draws a node (for the automatic layout).
static func _estimated_height(d: Dictionary) -> float:
	# sized for the editor's screen previews (a 400x225 picture of the game
	# screen on start, scene, choice and end nodes); compact nodes are shorter
	match d["type"]:
		"start": return 380.0
		"scene": return 370.0
		"choice": return 330.0 + 34.0 * d.get("options", []).size()
		"end": return 350.0
		"branch", "set": return 130.0
		"jump", "call": return 140.0
	return 90.0


static func _ordered_ids(s: TramaStory) -> Array:
	var out := []
	var seen := {}
	var queue := [s.get_start_id()]
	while not queue.is_empty():
		var id: String = queue.pop_front()
		if seen.has(id) or not s.nodes.has(id):
			continue
		seen[id] = true
		out.append(id)
		var d: Dictionary = s.nodes[id]
		for p in TramaStory.out_count(d):
			queue.append(TramaStory.get_out(d, p))
	var rest := s.nodes.keys().filter(func(i): return not seen.has(i))
	rest.sort()
	return out + rest
