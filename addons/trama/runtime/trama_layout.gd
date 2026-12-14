@tool
class_name TramaLayout
extends RefCounted
## The player's responsive layout, as numbers, for a screen of w × h pixels
## (ins: safe-area insets left, top, right, bottom). TramaPlayer lays itself
## out with it and the editor's screen previews draw with it, so the two
## can't drift apart. Distances from the right or bottom edge are positive.
##
## Keys: w, h, compact, portrait, margin, inner_w, ins,
##   button_w, button_h, choice_w, choice_h, choice_gap,
##   box_left, box_right, box_bottom, box_top, box_h, box_pad, box_pad_x,
##   quick_full, quick_left, quick_right, quick_width, quick_bottom, quick_h, quick_font,
##   choices_top, choices_bottom, choices_left, choices_right,
##   scene_label_pos, scene_label_font, title_font, title_w, chapter_font,
##   end_title_font, end_title_w, end_text_font, end_text_w

## Lines stay readable on very wide screens: the text box is at most this wide.
const MAX_BOX_W := 1180.0
## Below this width the player uses its compact (phone) layout.
const COMPACT_W := 820.0


static func compute(w: float, h: float, ins := Vector4.ZERO, choices := 0) -> Dictionary:
	var compact := w < COMPACT_W
	var portrait := h > w
	var m := clampf(w * 0.04, 12.0, 64.0)
	var inner_w := w - 2.0 * m - ins.x - ins.z
	var side := maxf(m, (w - MAX_BOX_W) * 0.5)
	var many := choices > 4
	var L := {"w": w, "h": h, "compact": compact, "portrait": portrait, "margin": m, "ins": ins,
		"inner_w": inner_w, "button_w": minf(300.0, inner_w), "button_h": 46.0 if compact else 50.0,
		"choice_w": minf(560.0, inner_w), "choice_h": 42.0 if compact or many else 52.0,
		"choice_gap": 8.0 if compact or many else 12.0}
	# text box and quick menu
	L["box_h"] = clampf(h * (0.3 if portrait else 0.22), 130.0, 260.0)
	L["box_left"] = side + ins.x
	L["box_right"] = side + ins.z
	L["box_pad"] = 14.0 if compact else 24.0
	L["box_pad_x"] = L["box_pad"] + (0.0 if compact else 8.0)
	L["quick_full"] = compact
	L["quick_font"] = 16 if compact else 15
	if compact:
		L["quick_left"] = m + ins.x
		L["quick_right"] = m + ins.z
		L["quick_width"] = 0.0
		L["quick_bottom"] = 6.0 + ins.w
		L["quick_h"] = 40.0
		L["box_bottom"] = L["quick_bottom"] + L["quick_h"] + 4.0
	else:
		L["quick_right"] = side + ins.z
		L["quick_width"] = 420.0
		L["quick_left"] = 0.0
		L["quick_bottom"] = 8.0 + ins.w
		L["quick_h"] = 32.0
		L["box_bottom"] = 44.0 + ins.w
	L["box_top"] = L["box_bottom"] + L["box_h"]
	# choices: centred in the space above the box
	L["choices_top"] = ins.y + m
	L["choices_bottom"] = L["box_top"] + 12.0
	L["choices_left"] = m + ins.x
	L["choices_right"] = m + ins.z
	# labels and screens
	L["scene_label_pos"] = Vector2(m + ins.x, ins.y + m * 0.6)
	L["scene_label_font"] = 16 if compact else 20
	L["title_font"] = int(clampf(w / 13.0, 34.0, 64.0))
	L["title_w"] = inner_w
	L["chapter_font"] = int(clampf(w / 16.0, 28.0, 52.0))
	L["end_title_font"] = int(clampf(w / 15.0, 30.0, 56.0))
	L["end_title_w"] = minf(760.0, inner_w)
	L["end_text_font"] = 19 if compact else 22
	L["end_text_w"] = minf(720.0, inner_w)
	return L
