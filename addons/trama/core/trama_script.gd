@tool
class_name TramaScript
extends RefCounted
## Minimal scripting for stories, built on Godot's Expression class.
##   conditions:    gold >= 10 and not met_anna
##   assignments:   gold += 5; met_anna = true; name = "Ada"
##   interpolation: "You have {gold} coins"  ({...} can hold any expression)
##   functions:     seen("cellar")  visits("hub") >= 2  pick(gold > 1, "coins", "coin")
##
## seen(node) / visits(node) read how often the player has reached a node of
## the current story file (counting the node being played); a node of another
## file is named "res://path.json:node". pick(cond, a, b) is the inline
## if/else: Godot's own "a if cond else b" always returns a, so it is refused.

static var _assign_re := RegEx.create_from_string("^\\s*([A-Za-z_][A-Za-z0-9_]*)\\s*(\\+=|-=|\\*=|/=|=)(?!=)\\s*(.+?)\\s*$")
static var _strings_re := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*'")
static var _ident_re := RegEx.create_from_string("(?<![\\w.])([A-Za-z_][A-Za-z0-9_]*)(?![\\w(])(?!\\s*\\()")
const KEYWORDS := ["and", "or", "not", "true", "false", "null", "PI", "TAU", "INF", "NAN", "in", "self"]
## Functions stories can call (besides Godot's built-ins such as max, min, abs).
const FUNCTIONS := ["seen", "visits", "pick"]
static var _cond_re := RegEx.create_from_string("^\\[(if|elif)\\s+(.+?)\\]\\s*(.*)$")
static var _else_re := RegEx.create_from_string("^\\[else\\]\\s*(.*)$")
static var _ternary_re := RegEx.create_from_string("\\bif\\b[\\s\\S]*\\belse\\b")
static var _fn_ref_re := RegEx.create_from_string("\\b(seen|visits)\\s*\\(\\s*\"([^\"]*)\"\\s*\\)")

## The object whose methods expressions can call (seen, visits, pick). The
## runner that is playing sets it; otherwise nothing has been seen yet.
static var context: Functions
static var _nobody := Functions.new()
## Parsed expressions, by source text and variable names.
static var _cache := {}


## The functions available in conditions and {interpolations}.
class Functions extends RefCounted:
	var _runner: WeakRef

	func _init(runner: Object = null) -> void:
		_runner = weakref(runner) if runner else null

	func visits(id: String) -> int:
		var r = _runner.get_ref() if _runner else null
		if r == null:
			return 0
		return int(r.visited.get(id if id.begins_with("res://") else r.cur.path + ":" + id, 0))

	func seen(id: String) -> bool:
		return visits(id) > 0

	func pick(cond, a, b):
		return a if cond else b
static var _interp_re := RegEx.create_from_string("\\{([^{}]+)\\}")


static func evaluate(expr: String, vars: Dictionary, fallback = null):
	var names := PackedStringArray()
	var values := []
	for k in vars:
		names.append(str(k))
		values.append(vars[k])
	var key := expr + "\u0001" + ",".join(names)
	var e: Expression = _cache.get(key)
	if e == null:
		e = Expression.new()
		if e.parse(expr, names) != OK:
			push_warning("Trama: cannot parse '%s': %s" % [expr, e.get_error_text()])
			return fallback
		if _cache.size() > 4096:
			_cache.clear()
		_cache[key] = e
	var base: Functions = context if context else _nobody
	var result = e.execute(values, base, false)
	if e.has_execute_failed():
		push_warning("Trama: cannot evaluate '%s': %s" % [expr, e.get_error_text()])
		return fallback
	return result


static func check(cond: String, vars: Dictionary) -> bool:
	if cond.strip_edges() == "":
		return true
	var r = evaluate(cond, vars, false)
	return true if r else false


static func run(code: String, vars: Dictionary) -> void:
	for stmt in code.replace(";", "\n").split("\n"):
		stmt = stmt.strip_edges()
		if stmt == "" or stmt.begins_with("#"):
			continue
		var m := _assign_re.search(stmt)
		if m == null:
			push_warning("Trama: not an assignment: '%s'" % stmt)
			continue
		var name := m.get_string(1)
		var op := m.get_string(2)
		var value = evaluate(m.get_string(3), vars)
		var cur = vars.get(name, 0)
		match op:
			"=": vars[name] = value
			"+=": vars[name] = cur + value
			"-=": vars[name] = cur - value
			"*=": vars[name] = cur * value
			"/=": vars[name] = cur / value if value else cur


static func interpolate(text: String, vars: Dictionary) -> String:
	if text.find("{") == -1:
		return text
	var out := ""
	var last := 0
	for m in _interp_re.search_all(text):
		out += text.substr(last, m.get_start() - last)
		var v = evaluate(m.get_string(1), vars, m.get_string())
		out += str(v)
		last = m.get_end()
	return out + text.substr(last)


## Returns "" when the expression is valid for the given variable names,
## otherwise a short error message (catches typos like "has_kye").
static func check_syntax(expr: String, names: Array) -> String:
	if _ternary_re.search(_strings_re.sub(expr, "\"\"", true)):
		return "Godot can't do \"a if cond else b\" (it always gives a): use pick(cond, a, b)."
	var e := Expression.new()
	var err := e.parse(expr, PackedStringArray(names))
	if err != OK:
		return e.get_error_text()
	var code := _strings_re.sub(expr, "\"\"", true)
	for m in _ident_re.search_all(code):
		var w := m.get_string(1)
		if not names.has(w) and not KEYWORDS.has(w):
			return "Unknown variable '%s'." % w
	return ""


static func check_code(code: String, names: Array) -> Array:
	var errors := []
	for stmt in code.replace(";", "\n").split("\n"):
		stmt = stmt.strip_edges()
		if stmt == "" or stmt.begins_with("#"):
			continue
		var m := _assign_re.search(stmt)
		if m == null:
			errors.append("Not an assignment: '%s'" % stmt)
			continue
		if not names.has(m.get_string(1)):
			errors.append("Unknown variable '%s' (declare it in Variables)." % m.get_string(1))
		var e := check_syntax(m.get_string(3), names)
		if e != "":
			errors.append("'%s': %s" % [stmt, e])
	return errors


static func interpolations(text: String) -> Array:
	return _interp_re.search_all(text).map(func(m): return m.get_string(1))


## Literal for showing a value in the editor ("Ada" with quotes, numbers plain).
static func literal(v) -> String:
	if v is String:
		return JSON.stringify(v)
	if v is bool:
		return "true" if v else "false"
	return str(v)


## JSON turns every number into a float; turn whole floats back into ints
## so "{gold}" prints "5" and not "5.0".
static func normalize(vars: Dictionary) -> Dictionary:
	for k in vars:
		var v = vars[k]
		if v is float and is_equal_approx(v, roundf(v)):
			vars[k] = int(v)
	return vars


## A scene line's own condition: "[if cond] text", "[elif cond] text",
## "[else] text". Returns [kind, cond, rest] with kind "" (no condition),
## "if", "elif" or "else".
static func split_cond(line: String) -> Array:
	if not line.begins_with("["):
		return ["", "", line]
	var m := _cond_re.search(line)
	if m:
		return [m.get_string(1), m.get_string(2).strip_edges(), m.get_string(3)]
	m = _else_re.search(line)
	if m:
		return ["else", "", m.get_string(1)]
	return ["", "", line]


## Node ids named by seen("…") / visits("…") in an expression.
static func node_refs(expr: String) -> Array:
	return _fn_ref_re.search_all(expr).map(func(m): return m.get_string(2))
