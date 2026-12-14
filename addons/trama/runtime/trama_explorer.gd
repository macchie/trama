@tool
class_name TramaExplorer
extends RefCounted
## Explores every route through a story by driving TramaRunner instances,
## branching at each choice. States are de-duplicated by (file, node,
## variables, call stack), so loops and hubs terminate.
##
## explore() returns:
##   endings      {key: {title, path:[choice texts], words, choices}}  shortest routes
##   unreachable  [ending keys never reached]
##   never_shown  [{file, node, text}] options never available in any state
##   unvisited    [{file, node}] nodes never reached
##   softlocks    [{file, node, path}] choice states from which no ending is reachable
##   failures     [{msg, path}] runtime errors (missing nodes, empty choices...)
##   states, truncated, min_words, max_words

var max_states := 4000
## Visits above this count look the same to the explorer.
const MEMORY_CAP := 3

var _shared_stories := {}
var _refs := {}  # file -> node ids named by seen()/visits() in it


func explore(story: TramaStory, overrides: Dictionary = {}, from_id := "") -> Dictionary:
	_shared_stories = {story.path: story}
	_refs = {}
	for p in _all_files(story):
		var fs := _load_story(p)
		if fs:
			var refs := fs.memory_refs()
			if not refs.is_empty():
				_refs[p] = refs
	var report := {"endings": {}, "unreachable": [], "never_shown": [], "unvisited": [],
		"softlocks": [], "failures": [], "states": 0, "truncated": false}
	var visited_nodes := {}
	var shown_options := {}
	var seen_choice_nodes := {}
	var states := {}      # key -> {path, words, next:[keys], end}
	var queue := []

	var r := _runner(story)
	var first := _run(r, func(): r.start(from_id, overrides))
	_absorb(r, visited_nodes)
	var root_key := _register(first, [], 0, states, queue, report)
	if first["kind"] == "choice":
		_note_options(first, shown_options, seen_choice_nodes)

	while not queue.is_empty():
		if states.size() >= max_states:
			report["truncated"] = true
			break
		var key: String = queue.pop_front()
		var st: Dictionary = states[key]
		for o in st["options"]:
			var r2 := _runner(story)
			r2.load_state(st["state"])  # re-shows the choice; not part of the result
			var res := _run(r2, r2.choose.bind(o["index"]))
			_absorb(r2, visited_nodes)
			var path: Array = st["path"] + [o["text"]]
			var k2 := _register(res, path, st["words"] + res["words"], states, queue, report)
			if res["kind"] == "choice":
				_note_options(res, shown_options, seen_choice_nodes)
			if k2 != "":
				st["next"].append(k2)
	report["states"] = states.size()

	# endings, softlocks
	var can_end := {}
	for k in states:
		if states[k]["kind"] == "end":
			can_end[k] = true
	var changed := true
	while changed:
		changed = false
		for k in states:
			if can_end.has(k):
				continue
			for n in states[k]["next"]:
				if can_end.has(n):
					can_end[k] = true
					changed = true
					break
	var soft := {}
	if not report["truncated"]:
		for k in states:
			var st: Dictionary = states[k]
			if st["kind"] == "choice" and not can_end.has(k):
				var sk: String = st["file"] + ":" + st["node"]
				var prev = soft.get(sk)
				if prev == null or st["path"].size() < prev["path"].size():
					soft[sk] = {"file": st["file"], "node": st["node"], "path": st["path"], "count": (prev["count"] if prev else 0) + 1}
				else:
					prev["count"] += 1
		report["softlocks"] = soft.values()

	# everything that exists, across files
	var all_endings := []
	for p in _all_files(story):
		var s: TramaStory = _load_story(p)
		if s == null:
			continue
		for id in s.nodes:
			var d: Dictionary = s.nodes[id]
			var vk: String = p + ":" + id
			if d["type"] == "end":
				all_endings.append(vk)
			if not visited_nodes.has(vk) and from_id == "":
				report["unvisited"].append({"file": p, "node": id})
			if d["type"] == "choice" and seen_choice_nodes.has(vk):
				for o in d["options"]:
					if not shown_options.has(vk + ":" + o.get("id", "")):
						report["never_shown"].append({"file": p, "node": id, "text": o.get("text", "")})
	for e in all_endings:
		if not report["endings"].has(e):
			report["unreachable"].append(e)
	var words: Array = report["endings"].values().map(func(e): return e["words"])
	report["min_words"] = words.min() if not words.is_empty() else 0
	report["max_words"] = words.max() if not words.is_empty() else 0
	return report


func _runner(story: TramaStory) -> TramaRunner:
	var r := TramaRunner.new(story)
	r._stories = _shared_stories
	r.translate = false
	return r


## Runs `action` and then advances until the runner needs a choice or stops.
func _run(r: TramaRunner, action: Callable) -> Dictionary:
	var res := {"kind": "", "words": 0, "options": [], "end_id": "", "title": "", "error": ""}
	var on_line := func(_s, text, _id): res["words"] += text.split(" ", false).size()
	var on_choice := func(_p, opts):
		res["kind"] = "choice"
		res["options"] = opts
	var on_end := func(id, title, _t):
		res["kind"] = "end"
		res["end_id"] = id
		res["title"] = title
	var on_fail := func(m):
		res["kind"] = "failed"
		res["error"] = m
	r.line_shown.connect(on_line)
	r.choices_shown.connect(on_choice)
	r.ended.connect(on_end)
	r.failed.connect(on_fail)
	action.call()
	var guard := 0
	while res["kind"] == "" and guard < 10000:
		guard += 1
		r.advance()
	res["state"] = r.get_state()
	res["file"] = r.cur.path
	res["node"] = r.current
	return res


func _register(res: Dictionary, path: Array, words: int, states: Dictionary, queue: Array, report: Dictionary) -> String:
	match res["kind"]:
		"failed":
			report["failures"].append({"msg": res["error"], "path": path})
			return ""
		"end":
			var ek: String = res["file"] + ":" + res["end_id"] if res["end_id"] != "" else res["file"] + ":<no ending node>"
			var e = report["endings"].get(ek)
			if e == null or path.size() < e["choices"]:
				report["endings"][ek] = {"title": res["title"], "path": path, "words": words, "choices": path.size()}
			var key := "END|" + ek
			if not states.has(key):
				states[key] = {"kind": "end", "next": [], "path": path, "words": words, "file": res["file"], "node": res["end_id"]}
			return key
		"choice":
			var s: Dictionary = res["state"]
			var key := "%s|%s|%s|%s|%s" % [s["story"], s["current"], _canon(s["vars"]), JSON.stringify(s["stack"]), _memory(s)]
			if not states.has(key):
				states[key] = {"kind": "choice", "state": s, "options": res["options"], "next": [], "path": path,
					"words": words, "file": res["file"], "node": res["node"]}
				queue.append(key)
			return key
	return ""


func _note_options(res: Dictionary, shown: Dictionary, nodes: Dictionary) -> void:
	var vk: String = res["file"] + ":" + res["node"]
	nodes[vk] = true
	for o in res["options"]:
		shown[vk + ":" + o.get("id", "")] = true


func _absorb(r: TramaRunner, visited: Dictionary) -> void:
	for k in r.visited:
		visited[k] = true


## What else changes what the player can see: once-options already picked,
## and the visits that seen()/visits() read (capped, so loops still end).
func _memory(s: Dictionary) -> String:
	var parts := PackedStringArray()
	var used: Array = s.get("chosen", {}).keys()
	used.sort()
	parts.append(",".join(PackedStringArray(used)))
	var visited: Dictionary = s.get("visited", {})
	for p in _refs:
		for id in _refs[p]:
			var k: String = id if id.begins_with("res://") else p + ":" + id
			parts.append("%s=%d" % [k, mini(int(visited.get(k, 0)), MEMORY_CAP)])
	return ";".join(parts)


static func _canon(vars: Dictionary) -> String:
	var keys := vars.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s=%s" % [k, var_to_str(vars[k])])
	return ",".join(parts)


func _load_story(p: String) -> TramaStory:
	if not _shared_stories.has(p):
		_shared_stories[p] = TramaStory.load_file(p)
	return _shared_stories[p]


func _all_files(story: TramaStory) -> Array:
	var out := []
	var queue := [story.path]
	while not queue.is_empty():
		var p: String = queue.pop_back()
		if out.has(p):
			continue
		out.append(p)
		var s := _load_story(p)
		if s == null:
			continue
		for d in s.nodes.values():
			if d["type"] in ["jump", "call"] and str(d.get("story", "")) != "":
				queue.append(d["story"])
	return out
