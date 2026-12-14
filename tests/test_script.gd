extends "res://tests/trama_test.gd"
## Conditions, assignments and {interpolation}.

func test_evaluate_and_check() -> void:
	var v := {"gold": 3, "met": false, "name": "Ada"}
	eq(TramaScript.evaluate("gold * 2", v), 6, "arithmetic")
	check(TramaScript.check("gold >= 3 and not met", v), "and / not")
	check(not TramaScript.check("met or gold > 10", v), "or")
	check(TramaScript.check("", v), "empty condition is true")
	check(TramaScript.check('name == "Ada"', v), "strings")


func test_pick_instead_of_ternary() -> void:
	var v := {"x": 2}
	eq(TramaScript.evaluate('pick(x > 1, "yes", "no")', v), "yes", "pick true")
	eq(TramaScript.interpolate('{pick(x == 1, "one", "many")} cats', v), "many cats", "pick in text")
	# Godot's own inline if/else always returns the first value: refuse it
	check(TramaScript.check_syntax('"a" if x > 1 else "b"', ["x"]).contains("pick"), "ternary refused with a hint")
	eq(TramaScript.check_syntax('pick(x > 1, "if", "else")', ["x"]), "", "if/else inside strings is fine")


func test_run_assignments() -> void:
	var v := {"gold": 1, "met": false, "name": ""}
	TramaScript.run("gold += 4; met = true\nname = \"Ada\"", v)
	eq(v["gold"], 5, "+=")
	eq(v["met"], true, "=")
	eq(v["name"], "Ada", "string")
	TramaScript.run("gold -= 1\ngold *= 3\ngold /= 2", v)
	eq(v["gold"], 6, "-= *= /=")


func test_interpolate() -> void:
	var v := {"gold": 2}
	eq(TramaScript.interpolate("You have {gold} coins and {gold * 2} dreams.", v), "You have 2 coins and 4 dreams.", "two expressions")
	eq(TramaScript.interpolate("No braces here", v), "No braces here", "plain")


func test_check_syntax() -> void:
	eq(TramaScript.check_syntax("gold > 1", ["gold"]), "", "valid")
	check(TramaScript.check_syntax("gold > 1 and has_kye", ["gold", "has_key"]) != "", "typo caught")
	check(TramaScript.check_code("gold ++ 1", ["gold"]).size() > 0, "bad assignment caught")


func test_normalize() -> void:
	var v := TramaScript.normalize({"a": 3.0, "b": 2.5})
	eq(typeof(v["a"]), TYPE_INT, "whole floats become ints")
	eq(v["b"], 2.5, "others stay")
