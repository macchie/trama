extends "res://tests/trama_test.gd"
## Line conditions, seen()/visits(), pick(), once-options, interpolated
## titles and endings.

const CHAIN := """var n: int = 2
var met: bool = false

=== start | start
-> s

=== s | scene | "Day {n}"
[if n == 1] one
[elif n == 2] two
[elif n >= 2] never: the chain is already taken
[else] other
always
[if met] @set n += 10
[if not met] @set n += 100
[else] wrong
n is {n}
-> e

=== e | end | "End {n}"
Epilogue with {pick(n > 50, "many", "few")}.
"""


func test_line_chain() -> void:
	var out := play(story(CHAIN))
	eq(texts(out), ["two", "always", "n is 102"], "if / elif / else and conditional commands")
	eq(out["end"][1], "End 102", "ending title interpolated")
	eq(out["end"][2], "Epilogue with many.", "ending text interpolated, pick()")


func test_chain_save_on_elif() -> void:
	var s := story(CHAIN)
	var r := TramaRunner.new(s)
	r.translate = false
	var shown := []
	r.line_shown.connect(func(_s, t, _i): shown.append(t))
	r.start()  # shows "two", an [elif] line
	var st := r.get_state()
	eq(st["v"], TramaRunner.STATE_VERSION, "save has a version")
	var r2 := TramaRunner.new(s)
	r2.translate = false
	var again := []
	r2.line_shown.connect(func(_s, t, _i): again.append(t))
	r2.load_state(st)
	eq(again, ["two"], "loading on an [elif] line shows it again")
	r2.advance()
	eq(again[-1], "always", "and the chain goes on correctly")


func test_old_save_loads() -> void:
	var s := story(CHAIN)
	var r := TramaRunner.new(s)
	r.translate = false
	var shown := []
	r.line_shown.connect(func(_s, t, _i): shown.append(t))
	# a version-1 save: no "v", "chosen" or "chain"; a variable missing
	r.load_state({"story": s.path, "current": "s", "line": 0, "vars": {"n": 2}, "visited": {}, "mood": "calm", "mood_override": {}, "stack": []})
	eq(shown, ["two"], "old saves still play")
	eq(r.vars.get("met"), false, "variables added since the save get their default")


const HUB := """var tempo: int = 0

=== start | start
-> hub

=== hub | choice | "Where?"
* Bar [once] -> bar
* Grandpa [if not seen("nonno")] -> nonno
* Home [if visits("hub") >= 3 or seen("bar") and seen("nonno")] -> home

=== bar | scene
At the bar.
-> hub

=== nonno | scene
[if seen("bar")] You smell of coffee.
Grandpa.
-> hub

=== home | end | "Home"
Done after {visits("hub")} visits to the hub.
"""


func test_once_and_seen() -> void:
	var s := story(HUB)
	var out := play(s, ["Bar", "Grandpa", "Home"])
	eq(out["choices"][0], ["Bar", "Grandpa"], "first visit")
	eq(out["choices"][1], ["Grandpa"], "once-option gone after picking it")
	eq(out["choices"][2], ["Home"], "seen() hides Grandpa and shows Home")
	eq(texts(out), ["At the bar.", "You smell of coffee.", "Grandpa."], "seen() on a line")
	eq(out["end"][2], "Done after 3 visits to the hub.", "visits() in an ending")


func test_once_survives_save() -> void:
	var s := story(HUB)
	var r := TramaRunner.new(s)
	r.translate = false
	var opts := []
	r.choices_shown.connect(func(_p, o): opts.append(o.map(func(x): return x["text"])))
	r.start()
	r.choose(0)  # Bar
	r.advance()  # back to the hub
	var st := r.get_state()
	var r2 := TramaRunner.new(s)
	r2.translate = false
	var opts2 := []
	r2.choices_shown.connect(func(_p, o): opts2.append(o.map(func(x): return x["text"])))
	r2.load_state(st)
	eq(opts2[0], ["Grandpa"], "a used once-option stays used after loading")


func test_explorer_with_memory() -> void:
	var r := TramaExplorer.new().explore(story(HUB))
	check(not r["truncated"], "terminates")
	eq(r["endings"].size(), 1, "ending found")
	eq(r["softlocks"], [], "no softlock")
	eq(r["never_shown"], [], "every option shows at some point")


func test_text_format_round_trip() -> void:
	var s := story(HUB)
	eq(s.nodes["hub"]["options"][0].get("once", false), true, "[once] imported")
	var a := TramaTextFormat.export_text(s, false, false)
	check(a.contains("* Bar [once] -> bar"), "[once] exported")
	check(a.contains("[if seen(\"bar\")] You smell of coffee."), "line condition kept as written")
	var b := TramaTextFormat.export_text(TramaTextFormat.import_text(a)["story"], false, false)
	eq(b, a, "round trip")


func test_validation() -> void:
	var s := story("""var x: int = 0

=== start | start
-> s

=== s | scene
[else] orphan
[if x == 1] a
[else] b
[else] never shown
[if seen("nowhere")] hi
[if x > 1 else 2] bad
{"a" if x else "b"}
Lo cancellai. Scrissi: «Cari»
Una signora: legit unnamed speaker
-> e

=== e | end | "E"
""")
	var msgs := s.validate().map(func(p): return p["msg"])
	var all := "\n".join(PackedStringArray(msgs))
	check(all.contains("[else] without an [if]"), "orphan [else]")
	check(all.contains("never shown (the chain is closed)"), "[else] after [else]")
	check(all.contains("'nowhere'"), "seen() of a missing node")
	check(all.contains("pick("), "ternary refused")
	check(all.contains("Lo cancellai. Scrissi"), "narration read as a speaker")
	check(not all.contains("Una signora"), "a real unnamed speaker is fine")
