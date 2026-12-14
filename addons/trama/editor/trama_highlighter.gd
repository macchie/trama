@tool
extends SyntaxHighlighter
## Colours Trama scene text: speaker names, @commands, # comments,
## {expressions}, [bbcode] tags, the ">" narration marker and line
## conditions ([if …], [elif …], [else]).

const C_TEXT := Color(0.86, 0.86, 0.86)
const C_SPEAKER := Color(0.45, 0.80, 1.0)
const C_COMMAND := Color(1.0, 0.65, 0.35)
const C_ARG := Color(1.0, 0.85, 0.6)
const C_COMMENT := Color(0.5, 0.5, 0.5)
const C_EXPR := Color(0.55, 0.9, 0.55)
const C_TAG := Color(0.78, 0.6, 1.0)
const C_MARK := Color(0.6, 0.6, 0.6)
const C_HEADER := Color(1.0, 0.82, 0.4)
const C_HEADER_ID := Color(1.0, 0.95, 0.75)
const C_COND := Color(0.95, 0.55, 0.95)

static var _speaker_re := RegEx.create_from_string("^(\\s*)([^:\\[\\]{}>@#]{1,40}):\\s")


func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var text := get_text_edit().get_line(line)
	var stripped := text.strip_edges(true, false)
	var indent := text.length() - stripped.length()
	# a line condition colours its tag, then the rest like any line
	if stripped.begins_with("["):
		var c := TramaScript.split_cond(stripped)
		if c[0] != "":
			var rest: String = c[2]
			var tag_end := indent + stripped.length() - rest.length()
			var out := {indent: {"color": C_COND}}
			var inner := _highlight(text.substr(tag_end))
			for k in inner:
				out[k + tag_end] = inner[k]
			if not inner.has(0):
				out[tag_end] = {"color": C_TEXT}
			return out
	return _highlight(text)


func _highlight(text: String) -> Dictionary:
	var out := {}
	var stripped := text.strip_edges(true, false)
	var indent := text.length() - stripped.length()
	if text.begins_with("==="):
		# node header in the script view: === id | type | fields
		out[0] = {"color": C_MARK}
		out[4] = {"color": C_HEADER_ID}
		var bar := text.find("|")
		if bar != -1:
			out[bar] = {"color": C_HEADER}
		return out
	if stripped.begins_with("#"):
		out[indent] = {"color": C_COMMENT}
		return out
	if stripped.begins_with("@"):
		var sp := stripped.find(" ")
		out[indent] = {"color": C_COMMAND}
		if sp != -1:
			out[indent + sp] = {"color": C_ARG}
		return out
	out[0] = {"color": C_TEXT}
	var body_start := 0
	if stripped.begins_with(">"):
		out[indent] = {"color": C_MARK}
		out[indent + 1] = {"color": C_TEXT}
	else:
		var m := _speaker_re.search(text)
		if m and m.get_string(2).strip_edges().split(" ", false).size() <= 3:
			out[m.get_start(2)] = {"color": C_SPEAKER}
			out[m.get_end(2)] = {"color": C_MARK}
			out[m.get_end(2) + 1] = {"color": C_TEXT}
			body_start = m.get_end(2) + 1
	# inline {expr} and [tags]
	var i := body_start
	while i < text.length():
		var ch := text[i]
		if ch == "{" or ch == "[":
			var close := "}" if ch == "{" else "]"
			var j := text.find(close, i)
			if j == -1:
				break
			out[i] = {"color": C_EXPR if ch == "{" else C_TAG}
			out[j + 1] = {"color": C_TEXT}
			i = j + 1
		else:
			i += 1
	return out
