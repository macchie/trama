@tool
extends RefCounted
## TramaPlayer's rolling credits: written once on the Start node ("# Big
## title", "## Section", "Role: Name", text), rolled over the ending's or
## the title screen's atmosphere. Owned by the player (`p`).

## Scrolling speed, pixels per second.
const SPEED := 42.0

var p  # TramaPlayer
var _from := ""  # "end" or "title": where to go back afterwards
var _tween: Tween


func _init(player) -> void:
	p = player


func text() -> String:
	if p.story and p.story.credits.strip_edges() != "":
		return p.story.credits
	if p.runner and p.runner.cur and p.runner.cur.credits.strip_edges() != "":
		return p.runner.cur.credits
	return ""


func roll(from: String) -> void:
	var t := text()
	if t == "":
		return
	_from = from
	p._state = "credits"
	p._close_overlay()
	p._title_layer.hide()
	p._end_layer.hide()
	var box: VBoxContainer = p._credits_box
	for c in box.get_children():
		c.queue_free()
	var width := minf(720.0, p._ui["w"] - 2.0 * p._ui["margin"])
	box.custom_minimum_size.x = width
	for raw in t.split("\n"):
		box.add_child(line(raw.strip_edges(), width))
	box.add_child(p._spacer(40))
	p._credits_layer.show()
	p._credits_layer.modulate.a = 0.0
	box.position = Vector2((p._ui["w"] - width) / 2.0, p._ui["h"])
	await p.get_tree().process_frame
	await p.get_tree().process_frame
	if p._state != "credits":
		return
	var h := box.get_combined_minimum_size().y
	box.size.y = h
	var secs: float = (h + float(p._ui["h"])) / SPEED
	p.create_tween().tween_property(p._credits_layer, "modulate:a", 1.0, 0.6)
	_tween = p.create_tween()
	_tween.tween_property(box, "position:y", -h, secs)
	_tween.finished.connect(finish)


## One credits line: "# Big title", "## Section", "Role: Name", text, or
## an empty line (space).
func line(text_line: String, width: float) -> Control:
	if text_line == "":
		return p._spacer(28)
	if text_line.begins_with("## "):
		var h2: Label = p._label(text_line.substr(3).to_upper(), 16, HORIZONTAL_ALIGNMENT_CENTER)
		h2.modulate.a = 0.6
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(p._spacer(18))
		v.add_child(h2)
		return v
	if text_line.begins_with("# "):
		var h1: Label = p._label(text_line.substr(2), 44, HORIZONTAL_ALIGNMENT_CENTER)
		h1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h1.custom_minimum_size.x = width
		return h1
	var colon := text_line.find(": ")
	if colon > 0 and colon < 40:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 24)
		var role: Label = p._label(text_line.substr(0, colon), 20, HORIZONTAL_ALIGNMENT_RIGHT)
		role.modulate.a = 0.6
		role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var who: Label = p._label(text_line.substr(colon + 2), 20, HORIZONTAL_ALIGNMENT_LEFT)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(role)
		row.add_child(who)
		return row
	var l: Label = p._label(text_line, 22, HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l


## Stops the credits (at the end, or skipped) and goes back.
func finish() -> void:
	if p._state != "credits":
		return
	if _tween and _tween.is_valid():
		_tween.kill()
	p._credits_layer.hide()
	if _from == "end":
		p._state = "end"
		p._end_layer.show()
		p._end_layer.find_child("BackBtn", true, false).grab_focus()
	else:
		p._show_title()
