extends RefCounted
## Base class for Trama's tests. Each test file extends it and defines
## test_* methods; run them all with
##   godot --headless --path . -s res://tests/run_tests.gd
## (exit code 1 when something fails, so CI can use it).

var failures: Array = []
var checks := 0
var _current := ""


func check(cond: bool, msg := "") -> void:
	checks += 1
	if not cond:
		failures.append("%s: %s" % [_current, msg])


func eq(got, want, msg := "") -> void:
	checks += 1
	if typeof(got) != typeof(want) and not ((got is int or got is float) and (want is int or want is float)):
		failures.append("%s: %s\n      got  %s (%s)\n      want %s (%s)" % [_current, msg, var_to_str(got), type_string(typeof(got)), var_to_str(want), type_string(typeof(want))])
	elif got != want:
		failures.append("%s: %s\n      got  %s\n      want %s" % [_current, msg, var_to_str(got), var_to_str(want)])


func near(got: float, want: float, msg := "", eps := 0.01) -> void:
	checks += 1
	if absf(got - want) > eps:
		failures.append("%s: %s\n      got  %s\n      want %s" % [_current, msg, got, want])


## Imports a story written in the text format; fails the test on import errors.
func story(text: String, path := "res://tests/_mem.json") -> TramaStory:
	var res := TramaTextFormat.import_text(text)
	for e in res["errors"]:
		failures.append("%s: import error: %s" % [_current, e])
	var s: TramaStory = res["story"]
	s.path = path
	return s


## Plays a story and records everything it shows. `picks` are option texts
## (or indexes) chosen in order at each choice. Returns
## {lines:[["speaker","text"]], choices:[[texts]], end:[id,title,text], fail, runner}.
func play(s: TramaStory, picks: Array = [], vars := {}) -> Dictionary:
	var r := TramaRunner.new(s)
	r.translate = false
	var out := {"lines": [], "choices": [], "end": [], "fail": "", "commands": [], "runner": r}
	var pending := [null]
	r.line_shown.connect(func(sp, t, _id): out["lines"].append([sp, t]))
	r.command.connect(func(n, a): out["commands"].append([n, a]))
	r.choices_shown.connect(func(_p, opts):
		out["choices"].append(opts.map(func(o): return o["text"]))
		pending[0] = opts)
	r.ended.connect(func(id, title, text): out["end"] = [id, title, text])
	r.failed.connect(func(m): out["fail"] = m)
	r.start("", vars)
	var guard := 0
	while out["end"].is_empty() and out["fail"] == "" and guard < 5000:
		guard += 1
		if pending[0] != null:
			var opts: Array = pending[0]
			pending[0] = null
			if picks.is_empty():
				out["fail"] = "no pick left at a choice"
				break
			var p = picks.pop_front()
			var idx := -1
			for o in opts:
				if (p is int and o["index"] == p) or (p is String and o["text"] == p):
					idx = o["index"]
			if idx == -1:
				out["fail"] = "option '%s' not shown (shown: %s)" % [str(p), str(opts.map(func(o): return o["text"]))]
				break
			r.choose(idx)
		else:
			r.advance()
	return out


func texts(out: Dictionary) -> Array:
	return out["lines"].map(func(l): return l[1])
