@tool
class_name TramaAmbience
extends AudioStreamPlayer
## Real-time procedural ambience beds: rain, wind, sea, fire, room, night,
## storm, city, underwater, forest, hum, crowd.
## Changing type cross-fades between the old and new bed.

const RATE := TramaAudio.RATE
const TYPES := ["none", "rain", "wind", "sea", "fire", "room", "night", "storm", "city", "underwater",
	"forest", "hum", "crowd"]

var editor_preview := false

var _type := "none"
var _prev_type := "none"
var _fade := 1.0
var _volume := 0.5
var _target_volume := 0.5
var _pb: AudioStreamGeneratorPlayback
var _t := 0.0
var _seed := 777
# per-generator state, indexed by layer (0 current, 1 previous)
var _brown := [0.0, 0.0]
var _lp := [0.0, 0.0]
var _ping := [0.0, 0.0]
var _ping_ph := [0.0, 0.0]
var _ping_f := [3000.0, 3000.0]
var _gust := [0.0, 0.0]
var _rumble := [0.0, 0.0]
var _rumble_lp := [0.0, 0.0]
var _lp2 := [0.0, 0.0]
var _chirps := [0, 0]      # notes left in the current bird call
var _chirp_wait := [0, 0]  # samples to the next note
var _chirp_len := [0, 0]
# stereo: the right channel is a decorrelated mix of the signal and a short
# delay of it (about 11 ms), so beds feel wide instead of coming from the centre
var _wide := PackedFloat32Array()
var _wide_i := 0
var _wide_lp := 0.0


func _ready() -> void:
	TramaAudio.ensure_buses()
	bus = TramaAudio.BUS_AMBIENCE
	# Web exports default to "Sample" playback, which can't play generated
	# audio or apply bus effects (reverb). Stream playback supports both.
	playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = TramaAudio.buffer_seconds()
	stream = gen


func set_params(p: Dictionary, instant := false) -> void:
	var t: String = p.get("type", "none")
	_target_volume = float(p.get("volume", 0.5))
	if t != _type:
		_prev_type = _type
		_type = t
		_fade = 1.0 if instant else 0.0
		_brown[1] = _brown[0]
		_lp[1] = _lp[0]
	if instant:
		_volume = _target_volume


func start() -> void:
	if not playing:
		play()
		_pb = get_stream_playback()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() and not editor_preview:
		return
	if _pb == null or not playing:
		return
	_volume = lerpf(_volume, _target_volume, clampf(delta, 0.0, 1.0))
	var n := TramaAudio.frames_to_render(_pb.get_frames_available())
	if n > 0:
		_pb.push_buffer(_render(n))


func _white() -> float:
	_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
	return _seed / 1073741823.5 - 1.0


func _render(n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	if _type == "none" and (_fade >= 1.0 or _prev_type == "none"):
		return out  # silent layer: skip the synthesis
	var fade_inc := 1.0 / (RATE * 2.5)
	if _wide.is_empty():
		_wide.resize(int(RATE * 0.011))
	var wide := _wide
	var wn := wide.size()
	var wi := _wide_i
	var wlp := _wide_lp
	for i in n:
		_t += 1.0 / RATE
		var s := 0.0
		if _type != "none":
			s += _gen(_type, 0) * _fade
		if _fade < 1.0:
			if _prev_type != "none":
				s += _gen(_prev_type, 1) * (1.0 - _fade)
			_fade = minf(_fade + fade_inc, 1.0)
		s *= _volume
		s = s / (1.0 + absf(s))  # soft limiter
		var d := wide[wi]
		wide[wi] = s
		wi += 1
		if wi >= wn:
			wi = 0
		wlp += (d - wlp) * 0.5
		out[i] = Vector2(s * 0.85 + wlp * 0.25, s * 0.45 + d * 0.65)
	_wide_i = wi
	_wide_lp = wlp
	return out


func _gen(type: String, L: int) -> float:
	var w := _white()
	_brown[L] = (_brown[L] + w * 0.02) * 0.997
	var b: float = _brown[L] * 3.0
	match type:
		"rain":
			_lp[L] += (w - _lp[L]) * 0.35
			var s: float = _lp[L] * 0.22
			if randf() < 0.0009:
				_ping[L] = 0.25 + randf() * 0.25
				_ping_f[L] = 1800.0 + randf() * 2500.0
			if _ping[L] > 0.001:
				_ping_ph[L] += _ping_f[L] / RATE
				s += sin(_ping_ph[L] * TAU) * _ping[L]
				_ping[L] *= 0.993
			return s
		"wind":
			_gust[L] += ((0.5 + 0.5 * sin(_t * 0.31) * sin(_t * 0.083)) - _gust[L]) * 0.0005
			_lp[L] += (b - _lp[L]) * (0.03 + _gust[L] * 0.15)
			return _lp[L] * (0.25 + _gust[L] * 0.6)
		"sea":
			var swell := pow(0.5 + 0.5 * sin(_t * TAU * 0.085), 2.0)
			_lp[L] += (w - _lp[L]) * (0.04 + swell * 0.25)
			return b * (0.15 + swell * 0.45) + _lp[L] * swell * 0.25
		"fire":
			var s: float = b * 0.35
			if randf() < 0.0012:
				_ping[L] = 0.3 + randf() * 0.4
			if _ping[L] > 0.001:
				s += w * _ping[L]
				_ping[L] *= 0.97
			return s
		"room":
			return b * 0.12 + sin(_t * TAU * 50.0) * 0.012 + sin(_t * TAU * 100.0) * 0.006
		"storm":
			_lp[L] += (w - _lp[L]) * 0.45
			var s: float = _lp[L] * 0.28
			_gust[L] += ((0.5 + 0.5 * sin(_t * 0.23) * sin(_t * 0.071)) - _gust[L]) * 0.0004
			s += b * (0.15 + _gust[L] * 0.35)
			if randf() < 0.00002:
				_rumble[L] = 0.7 + randf() * 0.5
			if _rumble[L] > 0.001:
				_rumble_lp[L] += (b - _rumble_lp[L]) * 0.004
				s += _rumble_lp[L] * _rumble[L] * 0.6
				_rumble[L] *= 0.99993
			return s
		"city":
			_lp[L] += (b - _lp[L]) * 0.02
			var hum := 0.6 + 0.4 * sin(_t * 0.17) * sin(_t * 0.051)
			var s: float = _lp[L] * 0.9 * hum + sin(_t * TAU * 60.0) * 0.004
			if randf() < 0.00003:
				_ping[L] = 0.06
				_ping_f[L] = 330.0 + randf() * 120.0
			if _ping[L] > 0.0005:
				_ping_ph[L] += _ping_f[L] / RATE
				s += (sin(_ping_ph[L] * TAU) + 0.5 * sin(_ping_ph[L] * TAU * 1.5)) * _ping[L]
				_ping[L] *= 0.99985
			return s
		"underwater":
			_lp[L] += (b - _lp[L]) * 0.01
			var s: float = _lp[L] * 1.4 * (0.7 + 0.3 * sin(_t * 0.4))
			if randf() < 0.0004:
				_ping[L] = 0.08 + randf() * 0.08
				_ping_f[L] = 300.0 + randf() * 500.0
			if _ping[L] > 0.001:
				_ping_f[L] *= 1.0004
				_ping_ph[L] += _ping_f[L] / RATE
				s += sin(_ping_ph[L] * TAU) * _ping[L]
				_ping[L] *= 0.9985
			return s
		"forest":
			# leaves in a light breeze, and birds: short calls of 2-5 rising
			# or falling notes, now and then
			_gust[L] += ((0.5 + 0.5 * sin(_t * 0.27) * sin(_t * 0.09)) - _gust[L]) * 0.0005
			_lp[L] += (w - _lp[L]) * 0.25
			_lp2[L] += (_lp[L] - _lp2[L]) * 0.05
			var s: float = (_lp[L] - _lp2[L]) * (0.14 + _gust[L] * 0.26) + b * 0.12
			if _chirps[L] == 0 and randf() < 0.00012:
				_chirps[L] = 2 + randi() % 4
				_ping_f[L] = 2400.0 + randf() * 1800.0
				_chirp_wait[L] = 0
			if _chirps[L] > 0:
				if _chirp_wait[L] <= 0:
					_ping[L] = 0.08 + randf() * 0.06
					_chirp_len[L] = int(RATE * (0.04 + randf() * 0.05))
					_chirp_wait[L] = int(RATE * (0.09 + randf() * 0.08))
					_chirps[L] -= 1
				_chirp_wait[L] -= 1
			if _ping[L] > 0.0005:
				_ping_f[L] *= 1.00008 if _chirp_len[L] % 2 == 0 else 0.99993
				_ping_ph[L] += _ping_f[L] / RATE
				s += sin(_ping_ph[L] * TAU) * _ping[L]
				_chirp_len[L] -= 1
				_ping[L] *= 0.9993 if _chirp_len[L] > 0 else 0.99
			return s
		"hum":
			# machines, a spaceship, a server room: a low drone with slow
			# beating and a faint filtered hiss
			var beat := 0.75 + 0.25 * sin(_t * 0.6)
			var s: float = (sin(_t * TAU * 55.0) * 0.1 + sin(_t * TAU * 110.3) * 0.055 + sin(_t * TAU * 165.0) * 0.02) * beat
			_lp[L] += (w - _lp[L]) * 0.06
			return s + _lp[L] * 0.08 + b * 0.07
		"crowd":
			# many people talking: noise in the voice range, shaped into
			# irregular syllables, and a glass clinking now and then
			_lp[L] += (w - _lp[L]) * 0.18
			_lp2[L] += (_lp[L] - _lp2[L]) * 0.025
			var voice: float = _lp[L] - _lp2[L]
			var syl := 0.55 + 0.25 * sin(_t * 7.3 + L) * sin(_t * 3.1) + 0.2 * sin(_t * 11.7 + L * 2.0)
			var s: float = voice * syl * 1.1 + b * 0.14
			if randf() < 0.00004:
				_ping[L] = 0.05
				_ping_f[L] = 2600.0 + randf() * 1400.0
			if _ping[L] > 0.0005:
				_ping_ph[L] += _ping_f[L] / RATE
				s += sin(_ping_ph[L] * TAU) * _ping[L]
				_ping[L] *= 0.9992
			return s
		"night":
			_lp[L] += (b - _lp[L]) * 0.03
			var s: float = _lp[L] * 0.25
			var cycle := fmod(_t, 1.4)
			if cycle < 0.24:
				var gate := 1.0 if fmod(cycle, 0.08) < 0.045 else 0.0
				s += sin(_t * TAU * 4400.0) * 0.035 * gate
			return s
	return 0.0
