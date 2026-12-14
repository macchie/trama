@tool
class_name TramaStory
extends RefCounted
## A story graph, stored on disk as plain JSON (diff-friendly, no importer).
##
## Root:  {format, version, uid, variables[], characters[], frames[], nodes[]}
## Every node is a Dictionary with "id", "type", "pos". Links are node ids.
##
## Node types:
##   start  - entry point and story title
##   scene  - lines (each {id, text}) shown one by one, with a mood
##   choice - the player picks an option ({id, text, cond, next})
##   branch - silent if/else on a condition
##   set    - silently changes variables
##   jump   - continue in another node / story file (no return)
##   call   - run another node / story file until a Return node, then continue
##   return - go back to the node after the last Call
##   end    - an ending (stories can have many)
##
## Lines and options carry stable ids so translations, "already read"
## tracking and save games survive edits to the text.

const FORMAT := "trama"
const VERSION := 2
const TYPES := ["start", "scene", "choice", "branch", "set", "jump", "call", "return", "end"]
const VAR_TYPES := ["bool", "int", "float", "string"]
const ID_CHARS := "abcdefghijklmnopqrstuvwxyz0123456789"

var uid: String = ""
## Language the story is written in (translations are skipped for it).
var locale: String = "en"
## Short blurb shown in a story library (TramaLibrary). Optional.
var description: String = ""
## Optional cover image (res:// path) for a story library card.
var cover: String = ""
## Credits, written once for the whole story and rolled after the endings
## (each ending picks the mood). One entry per line: "# Big title",
## "## Section", "Role: Name" (shown in two columns), plain text, or an
## empty line for space.
var credits: String = ""
var variables: Array = []   # [{name, type, default}]
var characters: Array = []  # [{id, name, color, blip}]
var frames: Array = []      # editor comment frames [{id, title, pos, size, color, nodes}]
var nodes: Dictionary = {}
var path: String = ""


func _init() -> void:
	uid = random_id(8)


static func random_id(length := 6) -> String:
	var s := ""
	for i in length:
		s += ID_CHARS[randi() % ID_CHARS.length()]
	return s


static func create_default() -> TramaStory:
	var s := TramaStory.new()
	var start := s.add_node("start", Vector2(40, 160))
	var scene := s.add_node("scene", Vector2(400, 120))
	var end := s.add_node("end", Vector2(860, 160))
	s.set_lines_text(scene, "Narrator: Once upon a time...\nThis is a narration line.\n@mood mystery\nStranger: And this is someone speaking.")
	start["next"] = scene["id"]
	scene["next"] = end["id"]
	return s


static func make_node(type: String) -> Dictionary:
	match type:
		"start":
			# mood: atmosphere of the title screen ("" = calm)
			return {"type": "start", "title": "My Story", "mood": "", "mood_override": {}, "transition": -1.0, "next": ""}
		"scene":
			return {"type": "scene", "title": "", "mood": "", "mood_override": {}, "transition": -1.0, "lines": [], "next": ""}
		"choice":
			return {"type": "choice", "prompt": "", "timeout": 0.0, "timeout_option": 0, "options": []}
		"branch":
			return {"type": "branch", "cond": "", "next_true": "", "next_false": ""}
		"set":
			return {"type": "set", "code": "", "next": ""}
		"jump":
			return {"type": "jump", "story": "", "target": ""}
		"call":
			return {"type": "call", "story": "", "target": "", "next": ""}
		"return":
			return {"type": "return"}
		"end":
			# mood: atmosphere of this ending's screen and of the credits
			# ("" = keep the last scene's); credits: roll the story's credits
			return {"type": "end", "title": "The End", "text": "", "mood": "", "mood_override": {}, "transition": -1.0, "credits": true}
	return {}


func add_node(type: String, pos: Vector2) -> Dictionary:
	var d := make_node(type)
	d["id"] = _new_id(type)
	d["pos"] = [pos.x, pos.y]
	if type == "choice":
		d["options"] = [new_option(), new_option()]
	nodes[d["id"]] = d
	return d


func new_option(text := "") -> Dictionary:
	return {"id": _unique_sub_id(), "text": text, "cond": "", "next": ""}


func remove_node(id: String) -> void:
	nodes.erase(id)
	for d in nodes.values():
		for p in out_count(d):
			if get_out(d, p) == id:
				set_out(d, p, "")
	for f in frames:
		f["nodes"].erase(id)


func _new_id(type: String) -> String:
	var i := 1
	while nodes.has("%s_%d" % [type, i]):
		i += 1
	return "%s_%d" % [type, i]


## Ids for lines and options, unique within the story.
func _unique_sub_id() -> String:
	var used := _used_sub_ids()
	var id := random_id()
	while used.has(id):
		id = random_id()
	return id


func _used_sub_ids() -> Dictionary:
	var used := {}
	for d in nodes.values():
		var lines = d.get("lines", [])
		if lines is Array:
			for l in lines:
				used[l["id"]] = true
		for o in d.get("options", []):
			used[o.get("id", "")] = true
	return used


func get_start_id() -> String:
	for id in nodes:
		if nodes[id].get("type") == "start":
			return id
	return ""


func get_title() -> String:
	var id := get_start_id()
	return nodes[id].get("title", "Untitled") if id != "" else "Untitled"


func get_endings() -> Array:
	var out := []
	for id in nodes:
		if nodes[id].get("type") == "end":
			out.append(id)
	return out


func get_default_vars() -> Dictionary:
	var v := {}
	for d in variables:
		v[d["name"]] = coerce(d.get("default"), d.get("type", "int"))
	return v


func var_names() -> Array:
	return variables.map(func(v): return v["name"])


static func coerce(value, type: String):
	match type:
		"bool":
			return true if value else false
		"int":
			return int(value) if value != null else 0
		"float":
			return float(value) if value != null else 0.0
		"string":
			return str(value) if value != null else ""
	return value


static func infer_type(value) -> String:
	if value is bool: return "bool"
	if value is int: return "int"
	if value is float: return "float"
	return "string"


# --- lines --------------------------------------------------------------------

static func lines_text(d: Dictionary) -> String:
	return "\n".join(PackedStringArray(d.get("lines", []).map(func(l): return l["text"])))


## Replaces a scene's text while keeping the ids of unchanged lines, and of
## lines that were edited in place (a line replaced by one line). New lines
## get new ids. Uses a line-level LCS diff.
func set_lines_text(d: Dictionary, text: String) -> void:
	var old: Array = d.get("lines", [])
	var new_texts := text.split("\n")
	var n := old.size()
	var m := new_texts.size()
	# LCS table
	var dp := []
	for i in n + 1:
		var row := PackedInt32Array()
		row.resize(m + 1)
		dp.append(row)
	for i in range(n - 1, -1, -1):
		for j in range(m - 1, -1, -1):
			if old[i]["text"] == new_texts[j]:
				dp[i][j] = dp[i + 1][j + 1] + 1
			else:
				dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
	var used := _used_sub_ids()
	var result := []
	var i := 0
	var j := 0
	var old_gap := []
	var new_gap := []
	var flush := func():
		for k in new_gap.size():
			var id: String
			if k < old_gap.size():
				id = old_gap[k]["id"]
			else:
				id = random_id()
				while used.has(id):
					id = random_id()
				used[id] = true
			result.append({"id": id, "text": new_gap[k]})
		old_gap.clear()
		new_gap.clear()
	while i < n or j < m:
		if i < n and j < m and old[i]["text"] == new_texts[j]:
			flush.call()
			result.append({"id": old[i]["id"], "text": new_texts[j]})
			i += 1
			j += 1
		elif j < m and (i >= n or dp[i][j + 1] >= dp[i + 1][j]):
			new_gap.append(new_texts[j])
			j += 1
		else:
			old_gap.append(old[i])
			i += 1
	flush.call()
	d["lines"] = result


## True for lines that are shown to the player (not blank/comment/command).
static func is_text_line(t: String) -> bool:
	var s := t.strip_edges()
	return s != "" and not s.begins_with("#") and not s.begins_with("@")


## Translation key helpers (used by localization).
func key_for(local: String) -> String:
	return "%s.%s" % [uid, local]


# --- ports ----------------------------------------------------------------

static func out_count(d: Dictionary) -> int:
	match d.get("type", ""):
		"start", "scene", "set", "call":
			return 1
		"branch":
			return 2
		"choice":
			return d.get("options", []).size()
	return 0


static func has_input(d: Dictionary) -> bool:
	return d.get("type", "") != "start"


static func get_out(d: Dictionary, port: int) -> String:
	match d.get("type", ""):
		"start", "scene", "set", "call":
			return d.get("next", "")
		"branch":
			return d.get("next_true" if port == 0 else "next_false", "")
		"choice":
			var opts: Array = d.get("options", [])
			return opts[port].get("next", "") if port < opts.size() else ""
	return ""


static func set_out(d: Dictionary, port: int, target: String) -> void:
	match d.get("type", ""):
		"start", "scene", "set", "call":
			d["next"] = target
		"branch":
			d["next_true" if port == 0 else "next_false"] = target
		"choice":
			var opts: Array = d.get("options", [])
			if port < opts.size():
				opts[port]["next"] = target


static func get_pos(d: Dictionary) -> Vector2:
	var p = d.get("pos", [0, 0])
	return Vector2(float(p[0]), float(p[1]))


# --- serialization ----------------------------------------------------------

func to_dict() -> Dictionary:
	var ids := nodes.keys()
	ids.sort()
	var arr := []
	for id in ids:
		arr.append(nodes[id])
	var out := {"format": FORMAT, "version": VERSION, "uid": uid, "locale": locale}
	if description != "":
		out["description"] = description
	if cover != "":
		out["cover"] = cover
	if credits != "":
		out["credits"] = credits
	out.merge({"variables": variables, "characters": characters, "frames": frames, "nodes": arr})
	return out


static func from_dict(data: Dictionary) -> TramaStory:
	var s := TramaStory.new()
	if data.get("uid", "") != "":
		s.uid = data["uid"]
	s.variables = data.get("variables", [])
	s.locale = data.get("locale", "en")
	s.description = str(data.get("description", ""))
	s.cover = str(data.get("cover", ""))
	s.credits = str(data.get("credits", ""))
	s.characters = data.get("characters", [])
	s.frames = data.get("frames", [])
	for n in data.get("nodes", []):
		if not (n is Dictionary) or not n.has("id") or not n.has("type"):
			continue
		var base := make_node(n["type"])
		for k in base:
			if not n.has(k):
				n[k] = base[k]
		if not n.has("pos"):
			n["pos"] = [0, 0]
		s.nodes[str(n["id"])] = n
	if int(data.get("version", 1)) < 2:
		s._migrate_v1()
	for v in s.variables:
		v["default"] = coerce(v.get("default"), v.get("type", "int"))
	for n in s.nodes.values():
		if n["type"] == "choice":
			n["timeout_option"] = int(n.get("timeout_option", 0))
	if s.get_start_id() == "":
		s.add_node("start", Vector2.ZERO)
	return s


func _migrate_v1() -> void:
	for d in nodes.values():
		match d["type"]:
			"start":
				if d.has("vars"):
					var tmp := {}
					TramaScript.run(str(d["vars"]), tmp)
					for k in tmp:
						variables.append({"name": k, "type": infer_type(tmp[k]), "default": tmp[k]})
					d.erase("vars")
			"scene":
				if d["lines"] is String:
					var text: String = d["lines"]
					d["lines"] = []
					set_lines_text(d, text)
			"choice":
				for o in d["options"]:
					if not o.has("id"):
						o["id"] = _unique_sub_id()


static func load_file(file_path: String) -> TramaStory:
	if not FileAccess.file_exists(file_path):
		push_error("Trama: story not found: " + file_path)
		return null
	var data = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	if not (data is Dictionary) or data.get("format", "") != FORMAT:
		push_error("Trama: not a Trama story: " + file_path)
		return null
	var s := from_dict(data)
	s.path = file_path
	return s


static func is_story_file(file_path: String) -> bool:
	if not file_path.ends_with(".json") or not FileAccess.file_exists(file_path):
		return false
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return false
	var head := f.get_buffer(min(f.get_length(), 200)).get_string_from_utf8()
	return head.find("\"format\"") != -1 and head.find("\"trama\"") != -1


func save_file(file_path: String = "") -> Error:
	if file_path != "":
		path = file_path
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict(), "\t", false))
	f.close()
	return OK


# --- validation -------------------------------------------------------------

## Returns problems as [{node, msg}] (node may be "" for story-wide issues).
## resolve: optional Callable(path) -> TramaStory for checking jumps to other files.
func validate(resolve: Callable = Callable()) -> Array:
	var problems := []
	var add := func(node: String, msg: String): problems.append({"node": node, "msg": msg})
	var start := get_start_id()
	if start == "":
		return [{"node": "", "msg": "The story has no start node."}]
	var names := var_names()
	for id in nodes:
		var d: Dictionary = nodes[id]
		var t: String = d["type"]
		for p in out_count(d):
			var target := get_out(d, p)
			if target != "" and not nodes.has(target):
				add.call(id, "Points to missing node '%s'." % target)
			elif target == "":
				match t:
					"choice":
						add.call(id, "Option %d (\"%s\") leads nowhere." % [p + 1, d["options"][p].get("text", "")])
					"branch":
						add.call(id, "The %s path leads nowhere." % ("true" if p == 0 else "false"))
					"scene":
						add.call(id, "No next node: the story ends here without an ending screen title.")
					"call":
						add.call(id, "Nothing to continue with after the call returns.")
					_:
						add.call(id, "Has no next node.")
		if t in ["scene", "start", "end"]:
			if d.get("mood", "") != "" and not TramaMoods.names().has(d["mood"]):
				add.call(id, "Unknown mood '%s'." % d["mood"])
			var ov: Dictionary = d.get("mood_override", {})
			for key in ov:
				var err := TramaMoods.check_value(key, ov[key])
				if err != "":
					add.call(id, "Atmosphere: " + err)
		match t:
			"choice":
				if d["options"].is_empty():
					add.call(id, "Has no options.")
				for i in d["options"].size():
					var o: Dictionary = d["options"][i]
					if str(o.get("text", "")).strip_edges() == "":
						add.call(id, "Option %d has no text." % (i + 1))
					_check_expr(add, id, o.get("cond", ""), names, "Option %d condition" % (i + 1))
					_check_refs(add, id, o.get("cond", ""))
					_check_interp(add, id, o.get("text", ""), names)
				_check_interp(add, id, d.get("prompt", ""), names)
			"branch":
				if str(d["cond"]).strip_edges() == "":
					add.call(id, "Empty condition.")
				else:
					_check_expr(add, id, d["cond"], names, "Condition")
					_check_refs(add, id, d["cond"])
			"set":
				_check_code(add, id, d.get("code", ""), names)
			"end":
				_check_interp(add, id, d.get("title", ""), names)
				_check_interp(add, id, d.get("text", ""), names)
			"scene":
				var in_chain := false
				var after_else := false
				for l in d["lines"]:
					var tx: String = l["text"].strip_edges()
					if tx.begins_with("["):
						var c := TramaScript.split_cond(tx)
						match c[0]:
							"if":
								in_chain = true
								after_else = false
							"elif", "else":
								if not in_chain:
									add.call(id, "[%s] without an [if] before it in this scene: %s" % [c[0], tx])
								elif after_else:
									add.call(id, "[%s] after an [else] is never shown (the chain is closed): %s. Repeat the condition with [if not …]." % [c[0], tx])
								after_else = c[0] == "else"
						if c[0] in ["if", "elif"]:
							_check_expr(add, id, c[1], names, "Line condition")
							_check_refs(add, id, c[1])
						tx = str(c[2]).strip_edges()
					if tx.begins_with("@show") or tx.begins_with("@hide"):
						var parts := tx.substr(1).split(" ", false, 1)
						var res := parse_stage(parts[0], parts[1] if parts.size() > 1 else "")
						if res.has("error"):
							add.call(id, res["error"])
					elif tx.begins_with("@set "):
						_check_code(add, id, tx.substr(5), names)
					elif tx.begins_with("@"):
						var err := check_command(tx.substr(1))
						if err != "":
							add.call(id, "%s  (%s)" % [err, tx])
					elif is_text_line(tx):
						_check_interp(add, id, tx, names)
						var sp := speaker_warning(tx)
						if sp != "":
							add.call(id, sp)
			"jump", "call":
				var target_story := self
				if str(d.get("story", "")) != "":
					target_story = resolve.call(d["story"]) if resolve.is_valid() else load_file(d["story"])
					if target_story == null:
						add.call(id, "Story file '%s' not found." % d["story"])
						continue
				if str(d.get("target", "")) != "" and not target_story.nodes.has(d["target"]):
					add.call(id, "Target node '%s' doesn't exist." % d["target"])
	# reachability (calls also continue into their target when it's in this file)
	var seen := {start: true}
	var queue := [start]
	while not queue.is_empty():
		var d: Dictionary = nodes[queue.pop_back()]
		var outs := []
		for p in out_count(d):
			outs.append(get_out(d, p))
		if d["type"] in ["jump", "call"] and str(d.get("story", "")) == "":
			outs.append(d.get("target", "") if d.get("target", "") != "" else start)
		for target in outs:
			if target != "" and nodes.has(target) and not seen.has(target):
				seen[target] = true
				queue.append(target)
	for id in nodes:
		if not seen.has(id):
			add.call(id, "Can never be reached from the start.")
	for ch in characters:
		var portraits: Dictionary = ch.get("portraits", {})
		for expr in portraits:
			if not TramaMoods.image_exists(str(portraits[expr])):
				add.call("", "Portrait '%s' of %s: image '%s' not found." % [expr, ch.get("id", ""), portraits[expr]])
	var has_exit := not get_endings().is_empty()
	for d in nodes.values():
		if d["type"] in ["jump", "return"]:
			has_exit = true
	if not has_exit:
		add.call("", "The story has no ending node.")
	return problems


const COMMANDS := ["mood", "set", "tweak", "music", "track", "ambience", "ambience2", "fx", "bg", "sfx",
	"show", "hide", "wait", "shake", "flash", "fade", "chapter", "clear"]

## Checks one "@command args" line (without the @). "" = fine.
static func check_command(c: String) -> String:
	var parts := c.strip_edges().split(" ", false, 1)
	if parts.is_empty():
		return "Empty command."
	var cmd := parts[0]
	var arg := parts[1] if parts.size() > 1 else ""
	if not COMMANDS.has(cmd):
		return "Unknown command '@%s'." % cmd
	if arg.find("{") != -1:
		return ""  # depends on variables: checked when it runs
	match cmd:
		"mood", "tweak", "music", "track", "ambience", "ambience2", "fx", "bg":
			var probe := TramaRunner.new()
			return probe.apply_atmosphere_command(cmd, arg)
		"sfx":
			var name := arg.split(" ", false)[0] if arg.strip_edges() != "" else ""
			if name == "":
				return "Which sound? e.g. @sfx thunder"
			if not TramaSoundLibrary.has(name) and not TramaMoods.audio_exists(name):
				return "Unknown sound '%s' (not built in, not a project sound, not a file)." % name
		"wait":
			if arg != "" and not arg.is_valid_float():
				return "@wait needs seconds, e.g. @wait 1.5"
		"fade":
			var a := arg.split(" ", false)
			if not a.is_empty() and not (a[0] in ["in", "out"]):
				return "Use: @fade out [seconds] or @fade in [seconds]"
	return ""


static func _check_expr(add: Callable, id: String, expr: String, names: Array, what: String) -> void:
	if expr.strip_edges() == "":
		return
	var err := TramaScript.check_syntax(expr, names)
	if err != "":
		add.call(id, "%s: %s" % [what, err])


# --- portraits (@show / @hide) ---------------------------------------------------

## Where a portrait can stand.
const STAGE_SPOTS := ["left", "center", "right"]


## The id of a declared character, by id or display name ("" if none).
func character_id(who: String) -> String:
	for ch in characters:
		if ch.get("id", "") == who or ch.get("name", "") == who:
			return ch.get("id", "")
	return ""


func get_character(id: String) -> Dictionary:
	for ch in characters:
		if ch.get("id", "") == id:
			return ch
	return {}


## Reads "@show who [expression] [left|center|right]" / "@hide [who|all]".
## Returns {error} or {id, expr, at} (show) / {id} or {all: true} (hide).
## `at` is "" when not given (the portrait keeps its place, or the centre).
func parse_stage(cmd: String, arg: String) -> Dictionary:
	var a := arg.strip_edges().split(" ", false)
	if cmd == "hide":
		if a.is_empty() or a[0] == "all":
			return {"all": true}
		var hid := character_id(a[0])
		return {"id": hid} if hid != "" else {"error": "@hide: '%s' isn't a declared character." % a[0]}
	if a.is_empty():
		return {"error": "Use: @show <character> [expression] [left|center|right]"}
	var id := character_id(a[0])
	if id == "":
		return {"error": "@show: '%s' isn't a declared character." % a[0]}
	var out := {"id": id, "expr": "default", "at": ""}
	for w in a.slice(1):
		if STAGE_SPOTS.has(w):
			out["at"] = w
		else:
			out["expr"] = w
	var portraits: Dictionary = get_character(id).get("portraits", {})
	if not portraits.has(out["expr"]):
		if portraits.is_empty():
			return {"error": "@show: %s has no portraits (add them in the Characters tab)." % id}
		return {"error": "@show: %s has no '%s' portrait (has: %s)." % [id, out["expr"], ", ".join(PackedStringArray(portraits.keys()))]}
	return out


## Node ids passed to seen() / visits() must exist (in this file).
func _check_refs(add: Callable, id: String, expr: String) -> void:
	for ref in TramaScript.node_refs(expr):
		if ref.begins_with("res://"):
			continue
		if not nodes.has(ref):
			add.call(id, "seen()/visits() name a node that doesn't exist: '%s'." % ref)


static var _speaker_line_re := RegEx.create_from_string("^([^:\\[\\]{}]{1,40}):\\s+(.+)$")

## A narration line the player would read as someone speaking ("Lo
## cancellai. Scrissi: …" becomes a speaker "Lo cancellai. Scrissi").
## Returns a warning, or "" when the line is fine.
func speaker_warning(line: String) -> String:
	if line.begins_with(">"):
		return ""
	var m := _speaker_line_re.search(line)
	if m == null:
		return ""
	var who := m.get_string(1).strip_edges()
	for ch in characters:
		if ch.get("id", "") == who or ch.get("name", "") == who:
			return ""
	if who.split(" ", false).size() > 3:
		return ""
	var punct := false
	for c in [".", ",", "!", "?", ";", "«", "\"", "…"]:
		if who.contains(c):
			punct = true
	if punct or who.left(1) != who.left(1).to_upper():
		return "\"%s:\" will be shown as a speaker. Start the line with > if it's narration." % who
	return ""


## Every node id that a seen()/visits() call in this story names.
func memory_refs() -> Array:
	var out := {}
	var add := func(expr: String):
		for r in TramaScript.node_refs(expr):
			out[r] = true
	for d in nodes.values():
		add.call(str(d.get("cond", "")))
		for o in d.get("options", []):
			add.call(str(o.get("cond", "")))
			add.call(str(o.get("text", "")))
		add.call(str(d.get("code", "")))
		add.call(str(d.get("prompt", "")))
		add.call(str(d.get("text", "")))
		for l in d.get("lines", []):
			add.call(str(l["text"]))
	return out.keys()


static func _check_code(add: Callable, id: String, code: String, names: Array) -> void:
	for err in TramaScript.check_code(code, names):
		add.call(id, err)


static func _check_interp(add: Callable, id: String, text: String, names: Array) -> void:
	for expr in TramaScript.interpolations(text):
		var err := TramaScript.check_syntax(expr, names)
		if err != "":
			add.call(id, "{%s}: %s" % [expr, err])
