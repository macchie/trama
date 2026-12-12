@tool
class_name TramaRunner
extends RefCounted
## Plays a TramaStory. Pure logic, no UI: connect to the signals and call
## advance() / choose() from whatever front-end you like.
##
## Scene line syntax:
##   Name: text            a character speaks
##   plain text            narration
##   > Text: with colon    forced narration (escape for colons)
##   # comment             ignored
##   @mood tense           change mood mid-scene
##   @set gold += 1        change variables mid-scene
##   @<anything else>      forwarded to the front-end via command()
##   {expr}                interpolated, e.g. "You have {gold} coins"
##
## Stories can span several files: Jump continues in another file/node,
## Call runs one until a Return node and then comes back.

signal scene_entered(id: String, title: String)
signal line_shown(speaker: String, text: String, line_id: String)
signal choices_shown(prompt: String, options: Array) ## [{text, index, id}]
signal mood_changed(mood: String, overrides: Dictionary)
signal command(name: String, args: String)
signal ended(id: String, title: String, text: String)
signal failed(message: String)

const MAX_SILENT_STEPS := 1000

static var _speaker_re := RegEx.create_from_string("^([^:\\[\\]{}]{1,40}):\\s+(.+)$")

## The story the game started with.
var story: TramaStory
## The story file currently playing (changes on Jump / Call).
var cur: TramaStory
var vars: Dictionary = {}
var visited: Dictionary = {}
var current: String = ""
var mood: String = "calm"
var mood_override: Dictionary = {}
var stack: Array = []  # [{story, node}] return addresses
var finished := false
## When true, a missing translation falls back to the source text; set
## translate = false to skip TranslationServer lookups entirely.
var translate := true

var _stories: Dictionary = {}
var _lines: Array = []
var _line_i := 0
var _shown_i := 0


func _init(s: TramaStory = null) -> void:
	story = s
	cur = s
	if s:
		_stories[s.path] = s


func start(from_id: String = "", overrides: Dictionary = {}) -> void:
	cur = story
	vars = story.get_default_vars()
	_seen_files = {story.path: true}
	for k in overrides:
		vars[k] = overrides[k]
	visited = {}
	stack = []
	mood_override = {}
	finished = false
	_goto(from_id if from_id != "" else story.get_start_id())


## Shows the next line of the current scene, or moves on when it's over.
func advance() -> void:
	if finished or not cur.nodes.has(current):
		return
	var d: Dictionary = cur.nodes[current]
	if d["type"] != "scene":
		return
	while _line_i < _lines.size():
		var l: Dictionary = _lines[_line_i]
		var raw: String = l["text"].strip_edges()
		_line_i += 1
		if raw == "" or raw.begins_with("#"):
			continue
		if raw.begins_with("@"):
			_command(raw.substr(1))
			continue
		_shown_i = _line_i - 1
		_emit_line(raw, l["id"])
		return
	_goto(d.get("next", ""))


func choose(index: int) -> void:
	var d: Dictionary = cur.nodes.get(current, {})
	if d.get("type") != "choice" or index < 0 or index >= d["options"].size():
		return
	_goto(d["options"][index].get("next", ""))


func times_visited(id: String) -> int:
	return visited.get(cur.path + ":" + id, 0)


func current_node() -> Dictionary:
	return cur.nodes.get(current, {}) if cur else {}


## Unique key for a line, stable across edits (good for read-tracking).
func line_key(line_id: String) -> String:
	return cur.uid + "." + line_id


# --- save / load --------------------------------------------------------------

func get_state() -> Dictionary:
	return {"story": cur.path, "current": current, "line": _shown_i, "vars": vars.duplicate(true),
		"visited": visited.duplicate(), "mood": mood, "mood_override": mood_override.duplicate(),
		"stack": stack.duplicate(true)}


func load_state(s: Dictionary) -> void:
	s = s.duplicate(true)  # never mutate the caller's save data
	vars = TramaScript.normalize(s.get("vars", {}))
	visited = TramaScript.normalize(s.get("visited", {}))
	mood = s.get("mood", "calm")
	mood_override = s.get("mood_override", {})
	stack = s.get("stack", [])
	finished = false
	var sp: String = s.get("story", story.path)
	cur = _get_story(sp) if sp != "" else story
	if cur == null:
		cur = story
	current = s.get("current", "")
	mood_changed.emit(mood, mood_override)
	var d: Dictionary = cur.nodes.get(current, {})
	match d.get("type", ""):
		"scene":
			_lines = d["lines"]
			_line_i = int(s.get("line", 0))
			scene_entered.emit(current, _tr("title", d.get("title", ""), d))
			advance()
		"choice":
			_show_choice(d)
		"":
			start()
		_:
			_goto(current)


# --- internals ----------------------------------------------------------------

func _get_story(p: String) -> TramaStory:
	if p == "" or p == cur.path:
		return cur
	if not _stories.has(p):
		var s := TramaStory.load_file(p)
		if s == null:
			return null
		_stories[p] = s
	return _stories[p]


var _seen_files := {}

func _switch_story(p: String) -> bool:
	if p == "" or p == cur.path:
		return true
	var s := _get_story(p)
	if s == null:
		failed.emit("Story file '%s' not found." % p)
		return false
	cur = s
	if not _seen_files.has(p):
		_seen_files[p] = true
		var defaults := s.get_default_vars()
		for k in defaults:
			if not vars.has(k):
				vars[k] = defaults[k]
	return true


func _goto(id: String) -> void:
	for _i in MAX_SILENT_STEPS:
		if id == "":
			_finish("", "The End", "")
			return
		if not cur.nodes.has(id):
			failed.emit("Missing node '%s' in %s." % [id, cur.path])
			return
		var d: Dictionary = cur.nodes[id]
		current = id
		var vk := cur.path + ":" + id
		visited[vk] = visited.get(vk, 0) + 1
		match d["type"]:
			"start":
				id = d.get("next", "")
			"set":
				TramaScript.run(d.get("code", ""), vars)
				id = d.get("next", "")
			"branch":
				id = d["next_true"] if TramaScript.check(d.get("cond", ""), vars) else d["next_false"]
			"jump", "call":
				if d["type"] == "call":
					stack.append({"story": cur.path, "node": d.get("next", "")})
				if not _switch_story(d.get("story", "")):
					return
				id = d.get("target", "")
				if id == "":
					id = cur.get_start_id()
			"return":
				if stack.is_empty():
					_finish("", "The End", "")
					return
				var r: Dictionary = stack.pop_back()
				if not _switch_story(r["story"]):
					return
				id = r["node"]
			"scene":
				_enter_scene(d)
				return
			"choice":
				_show_choice(d)
				return
			"end":
				_node_atmosphere(d)
				_finish(id, _tr("title", d.get("title", ""), d), _tr("text", d.get("text", ""), d))
				return
			_:
				failed.emit("Unknown node type '%s'." % d["type"])
				return
	failed.emit("Too many silent steps: is there a loop of set/branch/jump nodes?")


## How a scene sets the atmosphere:
##  - mood chosen    -> replace: that mood + the scene's overrides (fresh start)
##  - "keep current" -> keep everything from before, adding the scene's
##                      overrides on top (empty = no change at all)
func _enter_scene(d: Dictionary) -> void:
	_node_atmosphere(d)
	_lines = d.get("lines", [])
	_line_i = 0
	_shown_i = 0
	scene_entered.emit(current, _tr("title", d.get("title", ""), d))
	advance()


## Applies a scene's or an ending's atmosphere: a mood replaces the
## atmosphere (mood + the node's overrides); no mood keeps the current one,
## with the node's overrides added on top.
func _node_atmosphere(d: Dictionary) -> void:
	var m: String = d.get("mood", "")
	var ov: Dictionary = d.get("mood_override", {})
	var t := float(d.get("transition", -1.0))
	if m == "":
		if not ov.is_empty():
			var merged := mood_override.duplicate()
			merged.merge(ov, true)
			if merged != mood_override:
				mood_override = merged
				_emit_mood(t)
	elif m != mood or ov != mood_override:
		mood = m
		mood_override = ov.duplicate()
		_emit_mood(t)


func _show_choice(d: Dictionary) -> void:
	var options := []
	for i in d["options"].size():
		var o: Dictionary = d["options"][i]
		if TramaScript.check(o.get("cond", ""), vars):
			var text := _translate(cur.key_for(o.get("id", "")), o.get("text", ""))
			options.append({"text": TramaScript.interpolate(text, vars), "index": i, "id": o.get("id", "")})
	if options.is_empty():
		failed.emit("Choice '%s' has no available options." % current)
		return
	choices_shown.emit(_tr("prompt", d.get("prompt", ""), d), options)


func _emit_line(raw: String, line_id: String) -> void:
	raw = _translate(cur.key_for(line_id), raw)
	var speaker := ""
	var text := raw
	if raw.begins_with(">"):
		text = raw.substr(1).strip_edges()
	else:
		var m := _speaker_re.search(raw)
		if m and is_speaker_name(m.get_string(1).strip_edges(), cur):
			speaker = m.get_string(1).strip_edges()
			text = m.get_string(2)
	line_shown.emit(TramaScript.interpolate(speaker, vars), TramaScript.interpolate(text, vars), line_id)


## A "Name:" prefix counts as a speaker when it's a declared character or
## at most 3 words long, so "Behind the door: a key." stays narration.
static func is_speaker_name(name: String, s: TramaStory = null) -> bool:
	if s:
		for ch in s.characters:
			if ch.get("id", "") == name or ch.get("name", "") == name:
				return true
	return name.split(" ", false).size() <= 3


func _command(c: String) -> void:
	var parts := c.strip_edges().split(" ", false, 1)
	if parts.is_empty():
		return
	var arg := parts[1] if parts.size() > 1 else ""
	arg = TramaScript.interpolate(arg, vars)
	match parts[0]:
		"set":
			TramaScript.run(arg, vars)
		"mood", "tweak", "music", "track", "ambience", "ambience2", "fx":
			var err := apply_atmosphere_command(parts[0], arg)
			if err != "":
				push_warning("Trama: @%s %s: %s" % [parts[0], arg, err])
		_:
			command.emit(parts[0], arg)


## Seconds for the atmosphere change being emitted (< 0 = default). Read it
## inside a mood_changed handler.
var fade := -1.0


func _emit_mood(seconds := -1.0) -> void:
	fade = seconds
	mood_changed.emit(mood, mood_override)
	fade = -1.0


func _set_override(key: String, value) -> void:
	mood_override[key] = TramaMoods.to_json_value(TramaMoods.coerce(key, value))


## Atmosphere commands. They change the running atmosphere (saved with the
## game) until the next scene that picks a mood. Returns "" or an error.
##   @mood noir [2]               switch mood (drops earlier tweaks)
##   @tweak music.tempo 120 [2]   set any setting
##   @music off|on [2] · @music volume 0.3 [2] · @music <setting> <value>
##   @track <file or name> [fade] · @track stop [fade] · @track volume 0.5 [2]
##   @ambience rain [volume] · @ambience stop · @ambience volume 0.3 (also @ambience2)
##   @fx muffle [2] · @fx reset [2] · @fx lowpass 800 [2]
func apply_atmosphere_command(cmd: String, arg: String) -> String:
	var a := arg.strip_edges().split(" ", false)
	var num := func(i: int, fallback: float) -> float:
		return a[i].to_float() if a.size() > i and a[i].is_valid_float() else fallback
	match cmd:
		"mood":
			if a.is_empty():
				return "Which mood?"
			if not TramaMoods.names().has(a[0]):
				return "Unknown mood '%s'." % a[0]
			mood = a[0]
			mood_override = {}
			_emit_mood(num.call(1, -1.0))
		"tweak":
			if a.size() < 2:
				return "Use: @tweak <setting> <value> [seconds]"
			var err := TramaMoods.check_value(a[0], a[1])
			if err != "":
				return err
			_set_override(a[0], a[1])
			_emit_mood(num.call(2, -1.0))
		"music":
			if a.is_empty():
				return "Use: @music on|off|volume <0-1>|<setting> <value>"
			match a[0]:
				"on", "off":
					_set_override("music.enabled", a[0])
					_emit_mood(num.call(1, -1.0))
				_:
					var key: String = "music." + a[0]
					if a.size() < 2:
						return "Use: @music %s <value>" % a[0]
					var err := TramaMoods.check_value(key, a[1])
					if err != "":
						return err
					_set_override(key, a[1])
					_emit_mood(num.call(2, -1.0))
		"track":
			if a.is_empty():
				return "Use: @track <file or sound name> [fade] · @track stop [fade] · @track volume <0-1>"
			match a[0]:
				"stop", "none", "off":
					var f: float = num.call(1, -1.0)
					if f >= 0.0:
						_set_override("track.fade_out", f)
					_set_override("track.file", "")
					_emit_mood(f)
				"volume":
					var err := TramaMoods.check_value("track.volume", a[1] if a.size() > 1 else "")
					if err != "":
						return err
					_set_override("track.volume", a[1])
					_emit_mood(num.call(2, -1.0))
				_:
					if not TramaMoods.audio_exists(a[0]):
						return "Audio file or sound name '%s' not found." % a[0]
					var f: float = num.call(1, -1.0)
					if f >= 0.0:
						_set_override("track.fade_in", f)
						_set_override("track.fade_out", f)
					_set_override("track.file", a[0])
					_emit_mood(f)
		"ambience", "ambience2":
			if a.is_empty():
				return "Use: @%s <type> [volume] · @%s stop · @%s volume <0-1>" % [cmd, cmd, cmd]
			match a[0]:
				"stop", "off", "none":
					_set_override(cmd + ".type", "none")
				"volume":
					var err := TramaMoods.check_value(cmd + ".volume", a[1] if a.size() > 1 else "")
					if err != "":
						return err
					_set_override(cmd + ".volume", a[1])
				_:
					var err := TramaMoods.check_value(cmd + ".type", a[0])
					if err != "":
						return err
					_set_override(cmd + ".type", a[0])
					if a.size() > 1:
						_set_override(cmd + ".volume", a[1])
			_emit_mood()
		"fx":
			if a.is_empty():
				return "Use: @fx <preset> [seconds] · @fx reset [seconds] · @fx <effect> <value> [seconds]"
			if a[0] == "reset" or a[0] == "off":
				for k in mood_override.keys():
					if k.begins_with("fx.") and k != "fx.sfx":
						mood_override.erase(k)
				_emit_mood(num.call(1, -1.0))
			elif TramaMoods.FX_PRESETS.has(a[0]):
				var ov := TramaMoods.fx_preset_overrides(a[0])
				for k in ov:
					_set_override(k, ov[k])
				_emit_mood(num.call(1, -1.0))
			else:
				var key: String = "fx." + a[0]
				if not TramaMoods.SCHEMA.has(key):
					return "Unknown effect or preset '%s'." % a[0]
				var err := TramaMoods.check_value(key, a[1] if a.size() > 1 else "")
				if err != "":
					return err
				_set_override(key, a[1])
				_emit_mood(num.call(2, -1.0))
	return ""


func _tr(field: String, source: String, d: Dictionary) -> String:
	return TramaScript.interpolate(_translate(cur.key_for(d.get("id", "") + "." + field), source), vars)


func _translate(key: String, source: String) -> String:
	if not translate or source == "":
		return source
	if TranslationServer.get_locale().left(2) == cur.locale.left(2):
		return source  # playing in the language the story was written in
	var t := TranslationServer.translate(key)
	return source if t == key else String(t)


func _finish(id: String, title: String, text: String) -> void:
	finished = true
	ended.emit(id, title, text)
