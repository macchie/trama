@tool
class_name TramaMusic
extends AudioStreamPlayer
## Real-time procedural music driven by a mood's "music" parameters.
##
## Composition: the music is a small song, not a loop. A seed-driven "song"
## has sections (A, B, a breakdown...), each with its own chord progression,
## bass pattern, arpeggio rhythm, drum pattern, pad style, instrument layers
## and a melody built from a motif that answers and varies itself. Chords are
## voiced close to each other, the last bar of a section can turn around,
## drums fill into the next section. "variation" decides how much all this
## changes (0 = one steady loop, 1 = a song that keeps moving).
##
## Synthesis: up to MAX_VOICES stereo voices with ADSR envelopes, a two-pole
## low-pass filter per voice whose cutoff follows the envelope, detuned
## unison (pad, strings, saw), FM (bell, electric piano, glass), plucked
## strings (Karplus-Strong), a breathy flute with vibrato, synthesized drums
## (kick, snare, hats, cymbal) and a tempo-synced ping-pong echo.
##
## Continuous parameters glide when the mood changes; key, scale,
## progression and seed start a new song on the next bar.
##
## Params (see TramaMoods.SCHEMA): enabled, volume, root, octave, scale,
## progression, tempo, density, brightness, pad, pad_wave, arp, arp_wave,
## arp_pattern, bass, bass_wave, melody, melody_wave, pulse, swing, space,
## variation, seed.

const MAX_VOICES := 16
const RATE := TramaAudio.RATE
const SIZE := float(TramaAudio.TABLE_SIZE)
const GLIDE_KEYS := ["volume", "tempo", "density", "brightness", "pad", "arp", "bass", "melody",
	"pulse", "swing", "space", "variation"]
const SNAP_KEYS := ["pad_wave", "arp_wave", "bass_wave", "melody_wave", "arp_pattern", "enabled"]
const HARMONY_KEYS := ["root", "scale", "seed", "progression", "octave"]
const ECHO_MAX := 1.6  # seconds

## Instruments. kind: 0 wavetable, 1 FM, 2 plucked string.
## a/d/s/r: attack s, decay s, sustain level, release s (scaled by the part).
## cut: filter cutoff in Hz at brightness 0.5; env: how far the envelope
## opens the filter (multiplier); uni: detune ratio of a second oscillator;
## vib: vibrato depth (ratio); breath: noise; ratio/index/idec: FM modulator
## ratio, index and seconds for the index to fade; send: echo send.
const INSTRUMENTS := {
	"pad": {"kind": 0, "table": "pad", "a": 1.0, "d": 1.5, "s": 0.85, "r": 1.0, "cut": 1500.0, "env": 1.2, "uni": 1.0055, "send": 0.15},
	"strings": {"kind": 0, "table": "saw", "a": 1.0, "d": 2.0, "s": 0.9, "r": 1.0, "cut": 1300.0, "env": 0.8, "uni": 1.0075, "vib": 0.0025, "send": 0.15},
	"sine": {"kind": 0, "table": "sine", "a": 0.4, "d": 1.0, "s": 0.8, "r": 1.0, "cut": 6000.0, "env": 0.0, "send": 0.2},
	"square": {"kind": 0, "table": "square", "a": 0.2, "d": 0.6, "s": 0.6, "r": 0.8, "cut": 2200.0, "env": 2.0, "send": 0.2},
	"saw": {"kind": 0, "table": "saw", "a": 0.2, "d": 0.8, "s": 0.6, "r": 0.8, "cut": 1800.0, "env": 2.5, "uni": 1.005, "send": 0.2},
	"organ": {"kind": 0, "table": "organ", "a": 0.15, "d": 0.3, "s": 0.95, "r": 0.5, "cut": 4500.0, "env": 0.2, "uni": 1.0015, "vib": 0.0015, "send": 0.12},
	"bass": {"kind": 0, "table": "bass", "a": 0.05, "d": 0.5, "s": 0.7, "r": 0.5, "cut": 500.0, "env": 2.5, "send": 0.0},
	"bell": {"kind": 1, "table": "sine", "a": 0.01, "d": 2.2, "s": 0.0, "r": 1.0, "cut": 7000.0, "env": 0.0, "ratio": 3.5, "index": 1.6, "idec": 0.9, "send": 0.35},
	"epiano": {"kind": 1, "table": "sine", "a": 0.02, "d": 2.5, "s": 0.2, "r": 0.6, "cut": 5000.0, "env": 0.5, "ratio": 1.0, "index": 1.8, "idec": 0.5, "send": 0.25},
	"glass": {"kind": 1, "table": "sine", "a": 0.01, "d": 3.5, "s": 0.0, "r": 1.2, "cut": 8000.0, "env": 0.0, "ratio": 4.95, "index": 1.1, "idec": 1.8, "send": 0.4},
	"pluck": {"kind": 2, "table": "sine", "a": 0.0, "d": 1.6, "s": 0.0, "r": 0.4, "cut": 4000.0, "env": 0.0, "send": 0.3},
	"flute": {"kind": 0, "table": "flute", "a": 0.6, "d": 1.0, "s": 0.85, "r": 0.7, "cut": 3200.0, "env": 0.5, "vib": 0.0045, "breath": 0.12, "send": 0.3},
}
const MELODY_AUTO := ["flute", "epiano", "glass", "pluck", "bell", "strings"]

## Bass patterns: [step, chord tone (-1 = approach note), octave, length].
const BASS_PATTERNS := [
	[[0, 0, 0, 16]],
	[[0, 0, 0, 8], [8, 2, 0, 8]],
	[[0, 0, 0, 6], [6, 0, 0, 2], [10, 2, 0, 6]],
	[[0, 0, 0, 2], [2, 0, 1, 2], [4, 0, 0, 2], [6, 0, 1, 2], [8, 2, 0, 2], [10, 2, 1, 2], [12, 0, 0, 2], [14, 0, 1, 2]],
	[[0, 0, 0, 4], [4, 1, 0, 4], [8, 2, 0, 4], [12, -1, 0, 4]],
	[[0, 0, 0, 3], [3, 0, 0, 3], [6, 0, 0, 2], [8, 2, 0, 3], [11, 2, 0, 3], [14, 1, 0, 2]],
]
## Arpeggio rhythms (steps of a bar).
const ARP_RHYTHMS := [
	[0, 2, 4, 6, 8, 10, 12, 14],
	[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
	[0, 3, 6, 8, 11, 14],
	[2, 6, 10, 14],
	[0, 4, 8, 12],
	[0, 2, 3, 6, 8, 10, 11, 14],
]
## Melody rhythm cells for half a bar (8 steps): onsets.
const CELLS := [[0, 4], [0, 2, 4, 6], [0, 3, 6], [0, 6], [0], [2, 4, 6], [0, 1, 2, 4], [0, 4, 6], [3, 4]]

## Also run inside the editor (used by editor previews).
var editor_preview := false

var _cur: Dictionary = {}
var _target: Dictionary = {}
var _pb: AudioStreamGeneratorPlayback
var _rng := RandomNumberGenerator.new()
var _human := RandomNumberGenerator.new()
var _voices: Array = []
var _tables := {}
var _sin: PackedFloat32Array

# song
var _scale: Array = [0, 2, 4, 5, 7, 9, 11]
var _root := 48.0
var _song := {}
var _form: Array = ["A"]
var _form_i := 0
var _passes := 0
var _sec: Dictionary = {}
var _sec_bar := 0
var _deg := 0
var _next_deg := 0
var _voicing: Array = []
var _arp_i := 0
var _mel_last := 0.0
var _melody_inst := "flute"

# clock
var _step_left := 0
var _step := 0
var _bar := 0
var _gain := 0.0

# drums
var _noise := 22222
var _kick_env := 0.0
var _kick_ph := 0.0
var _kick_f := 50.0
var _sn_env := 0.0
var _sn_ph := 0.0
var _sn_lp := 0.0
var _sn_lp2 := 0.0
var _hat_env := 0.0
var _hat_dec := 0.99
var _hat_lp := 0.0
var _cym_env := 0.0
var _cym_lp := 0.0

# echo
var _echo_l := PackedFloat32Array()
var _echo_r := PackedFloat32Array()
var _echo_w := 0
var _echo_fl := 0.0
var _echo_fr := 0.0

# mix buffers
var _bl := PackedFloat32Array()
var _br := PackedFloat32Array()
var _bs := PackedFloat32Array()


class Voice:
	var on := false
	var part := 0          # 0 pad, 1 bass, 2 arp, 3 melody
	var kind := 0
	var tab: PackedFloat32Array
	var ph := 0.0
	var ph2 := 0.0
	var inc := 0.0
	var uni := 0.0
	var mph := 0.0
	var mratio := 1.0
	var midx := 0.0
	var mfloor := 0.0
	var mdec := 1.0
	var amp := 0.0
	var gl := 0.7
	var gr := 0.7
	var send := 0.0
	var env := 0.0
	var stage := 1
	var att := 0.01
	var dec := 0.999
	var sus := 0.8
	var rel := 0.999
	var hold := 0
	var a0 := 0.5
	var a1 := 0.0
	var lp1 := 0.0
	var lp2 := 0.0
	var vib := 0.0
	var vph := 0.0
	var breath := 0.0
	var ks: PackedFloat32Array
	var ks_w := 0
	var ks_d := 10.0
	var ks_prev := 0.0
	var ks_damp := 0.999


func _init() -> void:
	_sin = TramaAudio.table("sine")
	for name in INSTRUMENTS:
		var t: String = INSTRUMENTS[name]["table"]
		if not _tables.has(t):
			_tables[t] = TramaAudio.table(t)
	for i in MAX_VOICES:
		_voices.append(Voice.new())
	_echo_l.resize(int(RATE * ECHO_MAX))
	_echo_r.resize(int(RATE * ECHO_MAX))


func _ready() -> void:
	TramaAudio.ensure_buses()
	bus = TramaAudio.BUS_MUSIC
	# Web exports default to "Sample" playback, which can't play generated
	# audio or apply bus effects (reverb). Stream playback supports both.
	playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = TramaAudio.buffer_seconds()
	stream = gen
	if _target.is_empty():
		set_params(TramaMoods.get_preset("calm")["music"], true)


## Applies a mood's music section. instant=true skips the glide.
func set_params(p: Dictionary, instant := false) -> void:
	_target = p.duplicate()
	if instant or _cur.is_empty():
		_cur = p.duplicate()
		_new_song()
		if instant:
			_gain = _target_gain()
	_update_reverb()


func start() -> void:
	if not playing:
		play()
		_pb = get_stream_playback()
		_step_left = 0


func stop_music() -> void:
	stop()
	_pb = null
	for v in _voices:
		v.on = false
	_kick_env = 0.0
	_sn_env = 0.0
	_hat_env = 0.0
	_cym_env = 0.0
	_echo_l.fill(0.0)
	_echo_r.fill(0.0)


func _target_gain() -> float:
	return float(_target.get("volume", 0.6)) if _target.get("enabled", true) else 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint() and not editor_preview:
		return
	if _pb == null or not playing:
		return
	_glide(delta)
	var n := TramaAudio.frames_to_render(_pb.get_frames_available())
	if n > 0:
		if _gain < 0.0005 and _target_gain() == 0.0:
			var silence := PackedVector2Array()
			silence.resize(n)
			_pb.push_buffer(silence)  # switched off: skip the synthesis
		else:
			_pb.push_buffer(_render(n))


func _glide(delta: float) -> void:
	var k := clampf(delta * 0.6, 0.0, 1.0)
	for key in GLIDE_KEYS:
		if _target.has(key):
			_cur[key] = lerpf(float(_cur.get(key, _target[key])), float(_target[key]), k)
	for key in SNAP_KEYS:
		_cur[key] = _target.get(key, _cur.get(key))


func _f(key: String, fallback: float) -> float:
	return float(_cur.get(key, fallback))


func _update_reverb() -> void:
	var idx := AudioServer.get_bus_index(TramaAudio.BUS_MUSIC)
	if idx == -1 or AudioServer.get_bus_effect_count(idx) == 0:
		return
	var rev := AudioServer.get_bus_effect(idx, 0) as AudioEffectReverb
	if rev:
		var sp := float(_target.get("space", 0.6))
		rev.room_size = 0.3 + sp * 0.65
		rev.wet = 0.08 + sp * 0.4


# --- composition --------------------------------------------------------------------

func _harmony_changed() -> bool:
	for key in HARMONY_KEYS:
		if _target.get(key) != _cur.get(key):
			return true
	return false


## Builds a new song from the harmony parameters and the seed.
func _new_song() -> void:
	for key in HARMONY_KEYS:
		_cur[key] = _target.get(key)
	_root = float(_cur.get("root", 48)) + 12.0 * int(_cur.get("octave", 0))
	_scale = TramaAudio.SCALES.get(_cur.get("scale", "major"), TramaAudio.SCALES["major"])
	_rng.seed = int(_cur.get("seed", 1)) * 7919 + int(_root) * 31 + _scale.size() * 101
	_human.seed = _rng.seed + 17
	var var_amt := clampf(float(_target.get("variation", 0.5)), 0.0, 1.0)
	var density := float(_target.get("density", 0.4))
	var prog_name: String = str(_cur.get("progression", "auto"))
	var idx := TramaMoods.PROGRESSION_NAMES.find(prog_name) - 1
	var base: Array = TramaAudio.PROGRESSIONS[idx] if idx >= 0 and idx < TramaAudio.PROGRESSIONS.size() \
		else TramaAudio.PROGRESSIONS[_rng.randi() % TramaAudio.PROGRESSIONS.size()]
	var mi := str(_target.get("melody_wave", "auto"))
	_melody_inst = MELODY_AUTO[_rng.randi() % MELODY_AUTO.size()] if mi == "auto" or not INSTRUMENTS.has(mi) else mi

	_song = {}
	_song["A"] = _make_section(base, density, 0.85, var_amt, true, true)
	if var_amt < 0.15:
		_form = ["A"]
	else:
		var other: Array = TramaAudio.PROGRESSIONS[_rng.randi() % TramaAudio.PROGRESSIONS.size()]
		if other == base:
			other = [base[2], base[3], base[0], base[1]]
		_song["B"] = _make_section(other, density, 1.0, var_amt, true, true)
		_form = ["A", "A", "B", "A"] if var_amt < 0.5 else ["A", "B", "A", "C", "B", "A"]
		if var_amt >= 0.5:
			# breakdown: no drums or bass, softer, the A chords re-harmonized
			var c := _make_section(_substitute(base, 0.6), density * 0.6, 0.7, var_amt, false, false)
			c["mel_on"] = _rng.randf() < 0.6
			_song["C"] = c
	_form_i = 0
	_passes = 0
	_sec = _song[_form[0]]
	_sec_bar = 0
	_voicing = []


func _make_section(prog: Array, density: float, intensity: float, var_amt: float, drums: bool, bass: bool) -> Dictionary:
	var bp: int
	if density < 0.3:
		bp = [0, 1][_rng.randi() % 2]
	elif density < 0.6:
		bp = [1, 2, 4, 5][_rng.randi() % 4]
	else:
		bp = [2, 3, 4, 5][_rng.randi() % 4]
	var rhythm: int
	if density < 0.35:
		rhythm = [4, 3, 0][_rng.randi() % 3]
	elif density < 0.7:
		rhythm = [0, 2, 5][_rng.randi() % 3]
	else:
		rhythm = [1, 5, 2][_rng.randi() % 3]
	return {
		"prog": prog,
		"prog2": _substitute(prog, var_amt * 0.5),  # second half of the section
		"turn": _rng.randf() < var_amt * 0.7,       # turnaround in the last bar
		"bass": bp,
		"rhythm": rhythm,
		"kick": _rng.randi() % 3,
		"pad_style": 0 if _rng.randf() > var_amt * 0.6 else 1 + _rng.randi() % 2,
		"intensity": intensity,
		"drums": drums,
		"bass_on": bass,
		"mel_on": true,
		"motif": _make_motif(density),
		"answer_shift": [0, 0, 1, -1][_rng.randi() % 4],
	}


## Replaces some chords with relatives (vi for I, ii for IV...).
func _substitute(prog: Array, amount: float) -> Array:
	var out := prog.duplicate()
	for i in out.size():
		if _rng.randf() < amount:
			out[i] = (int(out[i]) + [5, 2, 3][_rng.randi() % 3]) % 7
	if out == prog and amount > 0.3:
		out[out.size() - 2] = (int(out[out.size() - 2]) + 5) % 7
	return out


## A two-bar melodic motif: [step (0..31), length, scale offset from the
## chord root].
func _make_motif(density: float) -> Array:
	var notes: Array = []
	var off: int = [0, 2, 4][_rng.randi() % 3]
	for half in 4:
		var cell: Array = CELLS[_rng.randi() % CELLS.size()]
		if density < 0.3 and cell.size() > 2:
			cell = [cell[0], cell[cell.size() - 1]]
		if half == 3 and _rng.randf() < 0.5:
			cell = [0]  # phrases breathe at the end
		for s in cell:
			notes.append([half * 8 + int(s), 2, off])
			off = clampi(off + [-2, -1, -1, 1, 1, 2, 3, -3][_rng.randi() % 8], -3, 9)
	for i in notes.size():
		var nxt: int = notes[i + 1][0] if i + 1 < notes.size() else 32
		notes[i][1] = maxi(1, mini(nxt - int(notes[i][0]), 8))
	if not notes.is_empty():
		var last: int = notes[notes.size() - 1][2]
		notes[notes.size() - 1][2] = [0, 2, 4, 7].reduce(func(a, b): return a if absi(a - last) <= absi(b - last) else b)
	return notes


func _scale_note(deg: int, octave_base: float) -> float:
	var n := _scale.size()
	return octave_base + _scale[posmod(deg, n)] + 12.0 * floor(deg / float(n))


## Chord tones (MIDI) for a scale degree: root, third, fifth (+ seventh).
func _chord(deg: int, tones: int) -> Array:
	var out := []
	for i in tones:
		out.append(_scale_note(deg + i * 2, _root))
	return out


## Places chord tones close to the previous chord (smooth voice leading).
func _voice_chord(deg: int, tones: int) -> Array:
	var center := _root + 10.0
	var out := []
	for n in _chord(deg, tones):
		var x: float = n
		while x < center - 6.0:
			x += 12.0
		while x > center + 6.0:
			x -= 12.0
		out.append(x)
	out.sort()
	return out


func _chord_at(bar: int) -> int:
	var prog: Array = _sec["prog"] if bar < 4 else _sec["prog2"]
	return int(prog[bar % prog.size()])


func _on_bar() -> void:
	if _harmony_changed():
		_new_song()
	elif _sec_bar >= 8:
		_sec_bar = 0
		_form_i += 1
		if _form_i >= _form.size():
			_form_i = 0
			_passes += 1
			# later passes: refresh the motifs a little
			for k in _song:
				if _rng.randf() < float(_cur.get("variation", 0.5)) * 0.6:
					_song[k]["motif"] = _make_motif(_f("density", 0.4))
		_sec = _song[_form[_form_i]]
		if _f("pulse", 0.0) > 0.45 and _sec["drums"] and _f("variation", 0.5) > 0.3:
			_cym_env = 0.22 * _f("pulse", 0.0)
	_deg = _chord_at(_sec_bar)
	_next_deg = _chord_at((_sec_bar + 1) % 8)
	_pad_chord(_deg, 1.0)


func _intro() -> bool:
	return _passes == 0 and _form_i == 0 and _form.size() > 1


func _pad_chord(deg: int, strength: float) -> void:
	var pad := _f("pad", 0.6)
	for v in _voices:
		if v.on and v.part == 0 and v.stage != 3:
			v.stage = 3
	if pad < 0.01:
		return
	var tones := 4 if _f("brightness", 0.5) > 0.6 else 3
	_voicing = _voice_chord(deg, tones)
	var bar_s := 240.0 / _f("tempo", 72)
	var inst: String = str(_cur.get("pad_wave", "pad"))
	var style: int = _sec.get("pad_style", 0)
	var hold := bar_s * (0.9 if style == 0 else 0.45)
	var amp: float = pad * 0.15 * float(_sec["intensity"]) * strength
	for i in _voicing.size():
		var pan := (i - (_voicing.size() - 1) / 2.0) * 0.45
		_note(0, inst, _voicing[i], amp, hold, bar_s * 0.6, pan)


func _on_step() -> void:
	var step := _step
	if step == 0:
		_on_bar()
	var density := _f("density", 0.4)
	var var_amt := _f("variation", 0.5)
	var bar_s := 240.0 / _f("tempo", 72)
	var step_s := bar_s / 16.0
	var inten: float = _sec["intensity"]
	var last_bar := _sec_bar == 7
	var intro := _intro()

	# turnaround: the last bar moves to a new chord half-way
	if step == 8 and last_bar and _sec["turn"]:
		_deg = (_next_deg + 4) % 7 if _next_deg != (_deg + 4) % 7 else (_deg + 3) % 7
		_pad_chord(_deg, 0.85)
	# pad re-strikes
	var style: int = _sec["pad_style"]
	if style == 1 and step == 8 and not (last_bar and _sec["turn"]):
		_pad_chord(_deg, 0.6)
	elif style == 2 and step in [6, 12] and _f("pulse", 0.0) > 0.3:
		_pad_chord(_deg, 0.5)

	# bass
	var bass := _f("bass", 0.4)
	if bass > 0.01 and _sec["bass_on"] and not (intro and _sec_bar < 4):
		for b in BASS_PATTERNS[_sec["bass"]]:
			if int(b[0]) == step:
				var note: float
				if int(b[1]) == -1:
					note = _scale_note(_next_deg - 1, _root - 12.0)  # approach the next chord
				else:
					note = _scale_note(_deg + int(b[1]) * 2, _root - 12.0)
				while note > _root - 1.0:
					note -= 12.0
				note += 12.0 * int(b[2])
				_note(1, str(_cur.get("bass_wave", "bass")), note, bass * 0.36 * inten * _vel(),
					step_s * float(b[3]) * 0.85, step_s * 3.0, 0.0)

	# melody
	var mel := _f("melody", 0.3)
	var mel_on: bool = mel > 0.01 and _sec["mel_on"] and not intro
	if mel_on:
		var pos := (_sec_bar % 2) * 16 + step
		var phrase_bar := _sec_bar % 4
		for m in _sec["motif"]:
			if int(m[0]) == pos:
				var off: int = int(m[2])
				if phrase_bar >= 2:
					off += int(_sec["answer_shift"])  # the answer: same shape, moved
					if _rng.randf() < var_amt * 0.25:
						off += [-1, 1][_rng.randi() % 2]
					if pos + int(m[1]) >= 32 and phrase_bar == 3:
						off = 0  # the answer comes home
				var note := _scale_note(_deg + off, _root + 12.0)
				while note > _root + 31.0:
					note -= 12.0
				while note < _root + 10.0:
					note += 12.0
				_note(3, _melody_inst, note, mel * 0.16 * inten * _vel(), step_s * float(m[1]) * 0.9,
					step_s * 4.0, 0.12 if int(note) % 2 == 0 else -0.12)

	# arpeggio (thinner while the melody plays)
	var arp := _f("arp", 0.4)
	if arp > 0.01 and not (intro and _sec_bar < 2):
		var aw := str(_cur.get("arp_wave", "bell"))
		var thin := 0.55 if mel_on else 1.0
		var rel := step_s * (2.0 + 6.0 * (1.0 - density))
		if str(_cur.get("arp_pattern", "random")) == "chord":
			if step % 4 == 0 and _rng.randf() < density * 1.2 * thin:
				for n in _voicing:
					_note(2, aw, n + 12.0, arp * 0.07 * inten * _vel(), step_s, rel, _human.randf_range(-0.3, 0.3))
		elif step in ARP_RHYTHMS[_sec["rhythm"]]:
			var weight := 1.0 if step % 4 == 0 else (0.75 if step % 2 == 0 else 0.5)
			if _rng.randf() < (0.35 + density) * weight * thin:
				var pool: Array = _voicing if not _voicing.is_empty() else _chord(_deg, 3)
				var i := _arp_index(pool.size())
				var octave := 12.0 + (12.0 if _rng.randf() < _f("brightness", 0.5) * 0.5 else 0.0)
				_note(2, aw, pool[i] + octave, arp * 0.12 * inten * _vel(), step_s, rel,
					0.35 if _arp_i % 2 == 0 else -0.35)

	# drums
	var pulse := _f("pulse", 0.0)
	if pulse > 0.01 and _sec["drums"] and not (intro and _sec_bar < 4):
		var fill := last_bar and step >= 12 and var_amt > 0.25 and _rng.randf() < 0.4 + var_amt * 0.5
		var kicks: Array = [[0, 8], [0, 6, 8], [0, 8, 11]][_sec["kick"]]
		if pulse > 0.72:
			kicks = [0, 4, 8, 12]
		if step in kicks and not fill:
			_kick_env = pulse * 0.85 * _vel()
			_kick_f = 160.0
			_kick_ph = 0.0
		if pulse > 0.4 and step in [4, 12]:
			_sn_env = pulse * 0.35 * _vel()
		elif fill and pulse > 0.25:
			_sn_env = pulse * (0.12 + 0.06 * (step - 12)) * _vel()
		elif pulse > 0.4 and var_amt > 0.3 and step in [7, 15] and _rng.randf() < var_amt * 0.25:
			_sn_env = pulse * 0.08  # ghost note
		if pulse > 0.18:
			var on_hat := step % 2 == 0 if pulse < 0.62 else true
			if on_hat:
				var accent := 1.0 if step % 4 == 2 else 0.55
				_hat_env = pulse * 0.12 * accent * _vel()
				_hat_dec = 0.9965 if (step == 14 and _rng.randf() < var_amt * 0.5) else 0.991


func _vel() -> float:
	return _human.randf_range(0.86, 1.08)


func _arp_index(n: int) -> int:
	match str(_cur.get("arp_pattern", "random")):
		"up":
			_arp_i = (_arp_i + 1) % n
			return _arp_i
		"down":
			_arp_i = (_arp_i + n - 1) % n
			return _arp_i
		"updown":
			_arp_i = (_arp_i + 1) % maxi(1, 2 * n - 2)
			return _arp_i if _arp_i < n else 2 * n - 2 - _arp_i
	_arp_i += 1
	return _rng.randi() % n


# --- synthesis ------------------------------------------------------------------------

## Starts a note. part: 0 pad, 1 bass, 2 arp, 3 melody. hold_s: time before
## release; rel_s: release time (scaled by the instrument's own).
func _note(part: int, inst_name: String, midi: float, amp: float, hold_s: float, rel_s: float, pan: float) -> void:
	var inst: Dictionary = INSTRUMENTS.get(inst_name, INSTRUMENTS["sine"])
	var v: Voice = null
	for x in _voices:
		if not x.on:
			v = x
			break
	if v == null:  # steal the quietest voice
		var lo := 99.0
		for x in _voices:
			if x.env < lo:
				lo = x.env
				v = x
	var bright := _f("brightness", 0.5)
	var freq := TramaAudio.midi_freq(midi)
	v.on = true
	v.part = part
	v.kind = int(inst["kind"])
	v.tab = _tables[inst["table"]]
	v.ph = 0.0
	v.ph2 = _human.randf()
	v.inc = freq / RATE
	v.uni = float(inst.get("uni", 0.0))
	v.mph = 0.0
	v.mratio = float(inst.get("ratio", 1.0))
	v.midx = float(inst.get("index", 0.0)) * (0.6 + bright * 0.8)
	v.mfloor = v.midx * 0.12
	v.mdec = exp(-1.0 / (float(inst.get("idec", 1.0)) * RATE))
	v.amp = amp
	var th := (clampf(pan, -1.0, 1.0) + 1.0) * PI / 4.0
	v.gl = cos(th) * 1.41
	v.gr = sin(th) * 1.41
	v.send = float(inst.get("send", 0.0))
	v.env = 0.0
	v.stage = 1
	# a short part (pluck, arp) can't have a long attack
	var a := minf(float(inst["a"]) * (0.25 if part >= 2 else 1.0) * (hold_s if part == 0 else 0.4), hold_s * 0.5)
	v.att = 1.0 / maxf(a * RATE, 24.0)
	v.dec = exp(-4.0 / maxf(float(inst["d"]) * RATE, 1.0))
	v.sus = float(inst["s"])
	v.rel = exp(-6.9 / maxf(rel_s * float(inst["r"]) * RATE, 1.0))
	v.hold = int(hold_s * RATE)
	var cut := float(inst["cut"]) * pow(4.0, bright - 0.5)
	var c0 := minf(cut, RATE * 0.42)
	var c1 := minf(cut * (1.0 + float(inst["env"])), RATE * 0.42)
	v.a0 = 1.0 - exp(-TAU * c0 / RATE)
	v.a1 = (1.0 - exp(-TAU * c1 / RATE)) - v.a0
	v.lp1 = 0.0
	v.lp2 = 0.0
	v.vib = float(inst.get("vib", 0.0))
	v.vph = _human.randf()
	v.breath = float(inst.get("breath", 0.0))
	if v.kind == 2:
		# Karplus-Strong: a burst of filtered noise in a delay line as long as
		# one period; the loop's averaging makes it ring like a string
		var d := RATE / freq - 0.5
		var size := int(d) + 3
		v.ks = PackedFloat32Array()
		v.ks.resize(size)
		var lp := 0.0
		var k := 0.25 + bright * 0.6
		for i in size:
			lp += (_human.randf_range(-1.0, 1.0) - lp) * k
			v.ks[i] = lp
		v.ks_w = 0
		v.ks_d = d
		v.ks_prev = 0.0
		var decay_s := float(inst["d"]) * clampf(400.0 / freq, 0.35, 2.0)
		v.ks_damp = exp(-6.9 / (decay_s * RATE))
		v.att = 1.0
		v.sus = 1.0
		v.env = 1.0
		v.stage = 2


func _render(n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	var done := 0
	while done < n:
		if _step_left <= 0:
			_on_step()
			_step = (_step + 1) % 16
			if _step == 0:
				_bar += 1
				_sec_bar += 1
			var step_len := RATE * 60.0 / _f("tempo", 72) / 4.0
			var swing := _f("swing", 0.0)
			# swing: even 16ths are longer, odd ones shorter
			_step_left = maxi(1, int(step_len * (1.0 + swing if _step % 2 == 1 else 1.0 - swing)))
		var seg := mini(n - done, _step_left)
		_mix(out, done, seg)
		done += seg
		_step_left -= seg
	return out


func _mix(out: PackedVector2Array, offset: int, seg: int) -> void:
	if _bl.size() < seg:
		_bl.resize(seg)
		_br.resize(seg)
		_bs.resize(seg)
	var bl := _bl
	var br := _br
	var bs := _bs
	bl.fill(0.0)
	br.fill(0.0)
	bs.fill(0.0)
	for v in _voices:
		if v.on:
			match v.kind:
				0: _render_table(v, seg, bl, br, bs)
				1: _render_fm(v, seg, bl, br, bs)
				_: _render_pluck(v, seg, bl, br, bs)
	_render_drums(seg, bl, br)
	# echo (ping-pong, dotted eighth) + output stage
	var space := _f("space", 0.6)
	var wet := space * 0.45
	var fb := 0.3 + space * 0.25
	var esize := _echo_l.size()
	var delay := clampi(int(RATE * 60.0 / _f("tempo", 72) * 0.75), 100, esize - 1)
	var el := _echo_l
	var er := _echo_r
	var w := _echo_w
	var fl := _echo_fl
	var fr := _echo_fr
	var gain := _gain
	var target := _target_gain()
	for i in seg:
		var r := w - delay
		if r < 0:
			r += esize
		var yl := el[r]
		var yr := er[r]
		fl += (yr - fl) * 0.35  # darker repeats
		fr += (yl - fr) * 0.35
		el[w] = bs[i] + fl * fb
		er[w] = fr * fb
		w += 1
		if w >= esize:
			w = 0
		gain += (target - gain) * 0.0002
		var l := (bl[i] + yl * wet) * gain * 2.2
		var rr := (br[i] + yr * wet) * gain * 2.2
		out[offset + i] = Vector2(l / (1.0 + absf(l)), rr / (1.0 + absf(rr)))
	_echo_w = w
	_echo_fl = fl
	_echo_fr = fr
	_gain = gain


func _render_table(v: Voice, seg: int, bl: PackedFloat32Array, br: PackedFloat32Array, bs: PackedFloat32Array) -> void:
	var tab := v.tab
	var sn := _sin
	var ph := v.ph
	var ph2 := v.ph2
	var inc := v.inc
	var ur := v.uni
	var uni := ur > 0.0
	var e := v.env
	var st := v.stage
	var att := v.att
	var dec := v.dec
	var sus := v.sus
	var rel := v.rel
	var hold := v.hold
	var a0 := v.a0
	var a1 := v.a1
	var lp1 := v.lp1
	var lp2 := v.lp2
	var amp := v.amp
	var gl := v.gl * amp
	var gr := v.gr * amp
	var send := v.send * amp
	var vib := v.vib
	var vph := v.vph
	var vinc := 5.2 / RATE
	var breath := v.breath
	var noise := _noise
	for i in seg:
		if st == 1:
			e += att
			if e >= 1.0:
				e = 1.0
				st = 2
		elif st == 2:
			e = sus + (e - sus) * dec
		else:
			e *= rel
			if e < 0.001:
				st = 0
				break
		hold -= 1
		if hold == 0:
			st = 3
		var k := inc
		if vib > 0.0:
			vph += vinc
			if vph >= 1.0:
				vph -= 1.0
			k = inc * (1.0 + vib * e * sn[int(vph * SIZE)])
		ph += k
		if ph >= 1.0:
			ph -= 1.0
		var s := tab[int(ph * SIZE)]
		if uni:
			ph2 += k * ur
			if ph2 >= 1.0:
				ph2 -= 1.0
			s = (s + tab[int(ph2 * SIZE)]) * 0.6
		if breath > 0.0:
			noise = (noise * 1103515245 + 12345) & 0x7fffffff
			s += (noise / 1073741823.5 - 1.0) * breath
		var a := a0 + a1 * e
		lp1 += (s - lp1) * a
		lp2 += (lp1 - lp2) * a
		var o := lp2 * e
		bl[i] += o * gl
		br[i] += o * gr
		bs[i] += o * send
	_noise = noise
	v.on = st != 0
	v.ph = ph
	v.ph2 = ph2
	v.env = e
	v.stage = st
	v.hold = hold
	v.lp1 = lp1
	v.lp2 = lp2
	v.vph = vph


func _render_fm(v: Voice, seg: int, bl: PackedFloat32Array, br: PackedFloat32Array, bs: PackedFloat32Array) -> void:
	var sn := _sin
	var ph := v.ph
	var mph := v.mph
	var inc := v.inc
	var minc := v.inc * v.mratio
	var idx := v.midx
	var ifl := v.mfloor
	var idec := v.mdec
	var e := v.env
	var st := v.stage
	var att := v.att
	var dec := v.dec
	var sus := v.sus
	var rel := v.rel
	var hold := v.hold
	var a0 := v.a0
	var a1 := v.a1
	var lp1 := v.lp1
	var amp := v.amp
	var gl := v.gl * amp
	var gr := v.gr * amp
	var send := v.send * amp
	for i in seg:
		if st == 1:
			e += att
			if e >= 1.0:
				e = 1.0
				st = 2
		elif st == 2:
			e = sus + (e - sus) * dec
		else:
			e *= rel
			if e < 0.001:
				st = 0
				break
		hold -= 1
		if hold == 0:
			st = 3
		mph += minc
		if mph >= 1.0:
			mph -= 1.0
		ph += inc
		if ph >= 1.0:
			ph -= 1.0
		idx = ifl + (idx - ifl) * idec
		var p := ph + idx * sn[int(mph * SIZE)] * 0.16
		p -= floor(p)
		var s := sn[int(p * SIZE)]
		lp1 += (s - lp1) * (a0 + a1 * e)
		var o := lp1 * e
		bl[i] += o * gl
		br[i] += o * gr
		bs[i] += o * send
	v.on = st != 0
	v.ph = ph
	v.mph = mph
	v.midx = idx
	v.env = e
	v.stage = st
	v.hold = hold
	v.lp1 = lp1


func _render_pluck(v: Voice, seg: int, bl: PackedFloat32Array, br: PackedFloat32Array, bs: PackedFloat32Array) -> void:
	var buf := v.ks
	var size := buf.size()
	var w := v.ks_w
	var d := v.ks_d
	var di := int(d)
	var frac := d - di
	var prev := v.ks_prev
	var damp := v.ks_damp
	var e := v.env
	var st := v.stage
	var rel := v.rel
	var hold := v.hold
	var amp := v.amp
	var gl := v.gl * amp
	var gr := v.gr * amp
	var send := v.send * amp
	var peak := 0.0
	for i in seg:
		if st == 3:
			e *= rel
		hold -= 1
		if hold == 0:
			st = 3
		var r := w - di
		if r < 0:
			r += size
		var r2 := r - 1
		if r2 < 0:
			r2 += size
		var y := buf[r] * (1.0 - frac) + buf[r2] * frac
		var o := (y + prev) * 0.5 * damp
		prev = y
		buf[w] = o
		w += 1
		if w >= size:
			w = 0
		o *= e
		peak = maxf(peak, absf(o))
		bl[i] += o * gl
		br[i] += o * gr
		bs[i] += o * send
	v.ks_w = w
	v.ks_prev = prev
	v.env = e
	v.stage = st
	v.hold = hold
	v.on = not (st == 3 and e < 0.0005) and not (peak < 0.0004 and hold < 0)


func _render_drums(seg: int, bl: PackedFloat32Array, br: PackedFloat32Array) -> void:
	if _kick_env < 0.001 and _sn_env < 0.001 and _hat_env < 0.001 and _cym_env < 0.001:
		return
	var noise := _noise
	var ke := _kick_env
	var kf := _kick_f
	var kp := _kick_ph
	var se := _sn_env
	var sp := _sn_ph
	var sl := _sn_lp
	var sl2 := _sn_lp2
	var he := _hat_env
	var hd := _hat_dec
	var hl := _hat_lp
	var ce := _cym_env
	var cl := _cym_lp
	var sn := _sin
	for i in seg:
		noise = (noise * 1103515245 + 12345) & 0x7fffffff
		var wn := noise / 1073741823.5 - 1.0
		var l := 0.0
		var r := 0.0
		if ke > 0.001:
			kp += kf / RATE
			if kp >= 1.0:
				kp -= 1.0
			kf = 48.0 + (kf - 48.0) * 0.9991
			var k := sn[int(kp * SIZE)] * ke
			l += k
			r += k
			ke *= 0.99945
		if se > 0.001:
			sp += 185.0 / RATE
			if sp >= 1.0:
				sp -= 1.0
			sl += (wn - sl) * 0.45
			sl2 += (sl - sl2) * 0.08
			var s := ((sl - sl2) * 1.6 + sn[int(sp * SIZE)] * 0.35) * se
			l += s
			r += s
			se *= 0.9982
		if he > 0.001 or ce > 0.001:
			hl += (wn - hl) * 0.55
			var hp := wn - hl
			if he > 0.001:
				var h := hp * he
				l += h * 0.75
				r += h * 1.15
				he *= hd
			if ce > 0.001:
				cl += (hp - cl) * 0.6
				l += hp * ce * 0.6
				r += cl * ce * 0.9
				ce *= 0.99985
		bl[i] += l
		br[i] += r
	_noise = noise
	_kick_env = ke
	_kick_f = kf
	_kick_ph = kp
	_sn_env = se
	_sn_ph = sp
	_sn_lp = sl
	_sn_lp2 = sl2
	_hat_env = he
	_hat_lp = hl
	_cym_env = ce
	_cym_lp = cl
