extends "res://tests/trama_test.gd"
## TramaRunner: lines, choices, branches, variables, saves.

const STORY := """title: R
var gold: int = 0
char A = "Anna" #ffffff

=== start | start
-> s1

=== s1 | scene
A: Hello.
Narration with a colon: still narration because it is long enough.
@set gold += 2
> Forced: narration
You have {gold}.
@custom hello world
-> c

=== c | choice | "Pick"
* Rich [if gold >= 2] -> b
* Poor [if gold < 2] -> poor
* Leave -> poor

=== b | branch: gold > 1
true -> rich
false -> poor

=== rich | end | "Rich"
Gold.

=== poor | end | "Poor"
None.
"""


func test_lines_and_speakers() -> void:
	var out := play(story(STORY), ["Rich"])
	eq(out["lines"][0], ["A", "Hello."], "declared speaker")
	eq(out["lines"][1][0], "", "long prefix is narration")
	eq(out["lines"][2], ["", "Forced: narration"], "> forces narration")
	eq(out["lines"][3][1], "You have 2.", "@set then interpolation")
	eq(out["commands"], [["custom", "hello world"]], "unknown commands forwarded")


func test_conditions_on_options() -> void:
	var out := play(story(STORY), ["Rich"])
	eq(out["choices"][0], ["Rich", "Leave"], "hidden option")
	eq(out["end"][0], "rich", "branch true")


func test_save_and_load() -> void:
	var s := story(STORY)
	var r := TramaRunner.new(s)
	r.translate = false
	var shown := []
	r.line_shown.connect(func(_s, t, _i): shown.append(t))
	r.start()
	r.advance()
	var st := r.get_state()
	var r2 := TramaRunner.new(s)
	r2.translate = false
	var again := []
	r2.line_shown.connect(func(_s, t, _i): again.append(t))
	r2.load_state(st)
	eq(again[0], shown[-1], "load re-shows the current line")
	eq(r2.vars["gold"], r.vars["gold"], "variables restored")


func test_missing_node_fails() -> void:
	var s := story("=== start | start\n-> nowhere\n")
	var out := play(s)
	check(out["fail"].contains("nowhere"), "missing node reported")


func test_jump_in_file() -> void:
	var s := story("=== start | start\n-> j\n\n=== j | jump: @ e\n\n=== e | end | \"E\"\nx\n")
	eq(play(s)["end"][0], "e", "jump: @ node")
