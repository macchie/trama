@tool
class_name TramaMoods
extends RefCounted
## Atmosphere presets ("moods") and the schema of every atmosphere parameter.
##
## A preset has six sections:
##   bg        procedural background (style, colours, overlays…)
##   music     procedural music (key, scale, tempo, instruments…)
##   track     background music from an audio file (ogg/mp3/wav)
##   ambience  first ambience bed      ambience2  second ambience bed
##   fx        audio effects applied to music, track and ambience
##
## The effective atmosphere of a scene is built in layers:
##   SCHEMA defaults <- built-in mood / "extends" <- project file
##   <- scene overrides <- changes made by commands during play.
## Overrides and commands use dotted keys: {"bg.speed": 0.2, "fx.lowpass": 800}.
## Projects add or change moods (and name their own sounds) in
## res://trama_moods.json:
##   {"moods": {"stormy": {"extends": "storm", "music": {"tempo": 90}}},
##    "sounds": {"door": "res://audio/door.ogg"}}

const PROJECT_FILE := "res://trama_moods.json"

## Order matters: the shader uses these indexes. Append new entries at the end.
# The order matches the shader's numbers: add new ones at the end.
const BG_STYLES := ["fog", "gradient", "geometric", "waves", "aurora", "bokeh", "plasma",
	"cells", "tunnel", "ink", "hills", "city", "sky", "nebula", "forest",
	"peaks", "monoliths", "dunes", "sea", "metropolis", "crystals", "cloudscape",
	"woods", "reef", "grid"]
const OVERLAYS := ["none", "rain", "snow", "stars", "fireflies", "dust", "embers", "bubbles",
	"petals", "lightning", "mist", "scanlines", "glitch", "sparkles", "heartbeat",
	"rays", "clouds", "smoke", "confetti", "leaves", "sand", "shooting_stars", "data", "ripples"]
const SCALES := ["major", "minor", "dorian", "phrygian", "lydian", "mixolydian", "pentatonic", "harmonic_minor"]
const AMBIENCES := ["none", "rain", "wind", "sea", "fire", "room", "night", "storm", "city", "underwater",
	"forest", "hum", "crowd"]
const WAVES := ["pad", "sine", "square", "saw", "bell", "bass", "organ", "strings", "epiano", "pluck", "glass", "flute"]
const MELODY_WAVES := ["auto", "pad", "sine", "square", "saw", "bell", "bass", "organ", "strings", "epiano", "pluck", "glass", "flute"]
const ARP_PATTERNS := ["random", "up", "down", "updown", "chord"]
## Chord progressions (scale degrees); "auto" lets the seed pick one.
const PROGRESSION_NAMES := ["auto", "I-vi-IV-V", "I-IV-V-I", "I-vi-ii-V", "I-V-vi-IV", "vi-IV-I-V",
	"I-iii-IV-V", "I-vii-vi-V", "I-IV-I-V", "I-vi-IV-IV", "IV-V-I-I"]
const SECTIONS := ["bg", "music", "track", "ambience", "ambience2", "fx"]
const SECTION_LABELS := {"bg": "Background", "music": "Procedural music", "track": "Background track",
	"ambience": "Ambience", "ambience2": "Ambience (second layer)", "fx": "Audio effects"}
const AUDIO_EXTENSIONS := ["ogg", "mp3", "wav"]
const IMAGE_EXTENSIONS := ["png", "jpg", "jpeg", "webp", "svg"]
const IMAGE_FITS := ["cover", "contain", "stretch"]

## Ready-made audio effect settings for @fx <name>. Keys not listed are neutral.
const FX_PRESETS := {
	"muffle": {"lowpass": 700.0},
	"underwater": {"lowpass": 450.0, "chorus": 0.5, "reverb": 0.4, "room": 0.9},
	"radio": {"highpass": 500.0, "lowpass": 3200.0, "distortion": 0.35},
	"telephone": {"highpass": 800.0, "lowpass": 2800.0, "distortion": 0.2},
	"dream": {"reverb": 0.6, "room": 0.95, "chorus": 0.4, "lowpass": 9000.0},
	"echo": {"echo": 0.45, "echo_time": 0.35, "echo_feedback": 0.5},
	"cave": {"reverb": 0.7, "room": 1.0, "echo": 0.2, "echo_time": 0.25},
	"distant": {"lowpass": 1600.0, "reverb": 0.45, "volume": 0.6},
	"slowmo": {"pitch": 0.8, "lowpass": 5000.0},
	"chipmunk": {"pitch": 1.5},
	"nightmare": {"pitch": 0.75, "phaser": 0.8, "reverb": 0.5, "distortion": 0.2},
}

## key -> {type, default, min, max, step, options, label, help}
## types: float, int, enum, color, bool, file
static var SCHEMA: Dictionary = _make_schema()

## Defaults from the schema, as {section: {param: value}}.
static var BASE: Dictionary = _make_base()

static var _project: Dictionary = {}
static var _sounds: Dictionary = {}
static var _project_mtime := -1


static func _make_schema() -> Dictionary:
	var s := {}
	var f := func(key, def, mn, mx, step, label, help):
		s[key] = {"type": "float", "default": float(def), "min": float(mn), "max": float(mx), "step": float(step), "label": label, "help": help}
	var i := func(key, def, mn, mx, label, help):
		s[key] = {"type": "int", "default": int(def), "min": float(mn), "max": float(mx), "step": 1.0, "label": label, "help": help}
	var e := func(key, def, options, label, help):
		s[key] = {"type": "enum", "default": def, "options": options, "label": label, "help": help}
	var c := func(key, def, label, help):
		s[key] = {"type": "color", "default": def, "label": label, "help": help}
	var b := func(key, def, label, help):
		s[key] = {"type": "bool", "default": def, "label": label, "help": help}
	# background
	e.call("bg.style", "fog", BG_STYLES, "Style", "The kind of procedural background.")
	c.call("bg.a", Color(0.07, 0.16, 0.23), "Dark colour", "Darkest colour of the background.")
	c.call("bg.b", Color(0.18, 0.43, 0.49), "Mid colour", "Main colour of the background.")
	c.call("bg.c", Color(0.62, 0.83, 0.78), "Light colour", "Highlights, lights and overlay colour.")
	f.call("bg.speed", 0.03, 0.0, 0.4, 0.005, "Speed", "How fast the background moves.")
	f.call("bg.scale", 2.5, 0.5, 8.0, 0.1, "Scale", "Size of the shapes: higher = smaller, busier.")
	f.call("bg.grain", 0.03, 0.0, 0.2, 0.005, "Film grain", "Noise on top of the image.")
	f.call("bg.vignette", 0.9, 0.0, 2.0, 0.05, "Vignette", "How much the edges darken.")
	e.call("bg.overlay", "none", OVERLAYS, "Overlay", "Animated layer on top: weather, particles, effects.")
	f.call("bg.overlay_amount", 0.0, 0.0, 1.0, 0.01, "Overlay amount", "Strength of the overlay (0 = invisible).")
	e.call("bg.overlay2", "none", OVERLAYS, "Second overlay", "A second overlay, e.g. rain + lightning.")
	f.call("bg.overlay2_amount", 0.0, 0.0, 1.0, 0.01, "Second amount", "Strength of the second overlay.")
	s["bg.image"] = {"type": "image", "default": "", "label": "Image", "help": "A picture (png, jpg, webp, svg) shown over the procedural background. Empty = none. @bg res://path.png in a scene."}
	f.call("bg.image_opacity", 1.0, 0.0, 1.0, 0.01, "Image opacity", "Lower it to let the procedural background and its overlays show through the picture.")
	e.call("bg.image_fit", "cover", IMAGE_FITS, "Image fit", "cover fills the screen (cropping), contain shows all of it, stretch distorts it to fit.")
	# procedural music
	b.call("music.enabled", true, "Enabled", "Turn the procedural music on or off.")
	f.call("music.volume", 0.6, 0.0, 1.0, 0.01, "Volume", "Volume of the procedural music.")
	e.call("music.scale", "major", SCALES, "Scale", "Musical scale: major = bright, minor/phrygian = dark, lydian = dreamy.")
	i.call("music.root", 48, 36, 60, "Key", "Key (root note) of the music.")
	i.call("music.octave", 0, -2, 2, "Octave", "Moves every instrument up or down by octaves.")
	f.call("music.tempo", 72.0, 40.0, 160.0, 1.0, "Tempo", "Beats per minute.")
	e.call("music.progression", "auto", PROGRESSION_NAMES, "Chords", "Chord progression; auto picks one from the seed.")
	f.call("music.density", 0.4, 0.0, 1.0, 0.01, "Density", "How many notes the arpeggio plays.")
	f.call("music.brightness", 0.5, 0.0, 1.0, 0.01, "Brightness", "Tone: low = soft and muffled, high = bright.")
	f.call("music.pad", 0.6, 0.0, 1.0, 0.01, "Pad", "Volume of the sustained chords.")
	e.call("music.pad_wave", "pad", WAVES, "Pad sound", "Instrument of the sustained chords.")
	f.call("music.arp", 0.4, 0.0, 1.0, 0.01, "Arpeggio", "Volume of the arpeggio (broken chords).")
	e.call("music.arp_wave", "bell", WAVES, "Arpeggio sound", "Instrument of the arpeggio.")
	e.call("music.arp_pattern", "random", ARP_PATTERNS, "Arpeggio pattern", "Order of the arpeggio notes.")
	f.call("music.bass", 0.4, 0.0, 1.0, 0.01, "Bass", "Volume of the bass line.")
	e.call("music.bass_wave", "bass", WAVES, "Bass sound", "Instrument of the bass line.")
	f.call("music.melody", 0.3, 0.0, 1.0, 0.01, "Melody", "Volume of the lead melody, built from a motif that answers and varies itself.")
	e.call("music.melody_wave", "auto", MELODY_WAVES, "Melody sound", "Instrument of the melody; auto picks one from the seed.")
	f.call("music.pulse", 0.0, 0.0, 1.0, 0.01, "Pulse (drums)", "Soft kick and hi-hat.")
	f.call("music.swing", 0.0, 0.0, 0.5, 0.01, "Swing", "Shuffle feel: delays every other note.")
	f.call("music.space", 0.6, 0.0, 1.0, 0.01, "Reverb", "Room size and echo of the procedural music.")
	f.call("music.variation", 0.5, 0.0, 1.0, 0.01, "Variation", "How much the music changes over time: 0 = one steady loop, 1 = a song with sections, breakdowns, fills and new chords.")
	i.call("music.seed", 1, 0, 999, "Seed", "Picks a different song (melody, chords, patterns) in the same style.")
	# background track (audio file)
	s["track.file"] = {"type": "file", "default": "", "label": "File", "help": "Background music file (ogg, mp3 or wav). Empty = no track. A scene using the same file as the previous one keeps it playing."}
	f.call("track.volume", 0.8, 0.0, 1.0, 0.01, "Volume", "Volume of the background track.")
	b.call("track.loop", true, "Loop", "Repeat the track when it ends.")
	f.call("track.fade_in", 2.0, 0.0, 10.0, 0.1, "Fade in (s)", "Seconds to fade in when the track starts.")
	f.call("track.fade_out", 2.0, 0.0, 10.0, 0.1, "Fade out (s)", "Seconds to fade out when the track stops or changes.")
	f.call("track.start", 0.0, 0.0, 600.0, 0.5, "Start at (s)", "Start playing from this many seconds in.")
	# ambience layers
	for sec in ["ambience", "ambience2"]:
		e.call(sec + ".type", "none", AMBIENCES, "Type", "Procedural ambience bed.")
		f.call(sec + ".volume", 0.5, 0.0, 1.0, 0.01, "Volume", "Volume of this ambience layer.")
	# audio effects
	f.call("fx.lowpass", 20000.0, 200.0, 20000.0, 50.0, "Low-pass (Hz)", "Cuts high frequencies: low values sound muffled, through a wall or under water. 20000 = off.")
	f.call("fx.highpass", 20.0, 20.0, 5000.0, 10.0, "High-pass (Hz)", "Cuts low frequencies: radio or telephone sound. 20 = off.")
	f.call("fx.reverb", 0.0, 0.0, 1.0, 0.01, "Reverb", "Room echo on music and ambience. 0 = off.")
	f.call("fx.room", 0.6, 0.0, 1.0, 0.01, "Room size", "Size of the reverb's room.")
	f.call("fx.echo", 0.0, 0.0, 1.0, 0.01, "Echo", "Repeating echo. 0 = off.")
	f.call("fx.echo_time", 0.3, 0.05, 1.5, 0.01, "Echo time (s)", "Time between echoes.")
	f.call("fx.echo_feedback", 0.4, 0.0, 0.9, 0.01, "Echo feedback", "How many times the echo repeats.")
	f.call("fx.distortion", 0.0, 0.0, 1.0, 0.01, "Distortion", "Gritty, overdriven sound. 0 = off.")
	f.call("fx.chorus", 0.0, 0.0, 1.0, 0.01, "Chorus", "Wobbly, doubled sound. 0 = off.")
	f.call("fx.phaser", 0.0, 0.0, 1.0, 0.01, "Phaser", "Sweeping, swirling sound. 0 = off.")
	f.call("fx.pitch", 1.0, 0.5, 2.0, 0.01, "Pitch", "Pitch shift: below 1 deeper and slower-feeling, above 1 higher. 1 = off.")
	f.call("fx.volume", 1.0, 0.0, 1.5, 0.01, "Volume", "Overall volume after the effects.")
	b.call("fx.sfx", false, "Affect sound effects", "Also apply the effects to sound effects and typing sounds.")
	return s


static func _make_base() -> Dictionary:
	var out := {}
	for key in SCHEMA:
		var parts: PackedStringArray = key.split(".")
		if not out.has(parts[0]):
			out[parts[0]] = {}
		out[parts[0]][parts[1]] = SCHEMA[key]["default"]
	return out


static var BUILTIN := {
	"calm": {"bg": {"style": "sea", "a": Color("12293b"), "b": Color("2f6f7c"), "c": Color("9fd3c7")},
		"music": {"melody": 0.3, "melody_wave": "flute", "variation": 0.4, "root": 50, "scale": "lydian", "tempo": 66, "density": 0.35, "seed": 3},
		"ambience": {"type": "sea", "volume": 0.35}},
	# curiosity, investigation, night (violet, floating dust)
	"mystery": {"bg": {"style": "monoliths", "a": Color("0a0d1c"), "b": Color("25285a"), "c": Color("6f5fa8"), "speed": 0.03,
			"scale": 3.0, "grain": 0.05, "overlay": "dust", "overlay_amount": 0.5},
		"music": {"melody": 0.25, "melody_wave": "glass", "variation": 0.5, "root": 45, "scale": "dorian", "tempo": 60, "density": 0.3, "brightness": 0.35, "arp": 0.5, "seed": 7},
		"ambience": {"type": "wind", "volume": 0.35}},
	"tense": {"bg": {"style": "crystals", "a": Color("170808"), "b": Color("4a1010"), "c": Color("d9572b"), "speed": 0.05,
			"scale": 3.0, "grain": 0.07, "vignette": 1.2, "overlay": "heartbeat", "overlay_amount": 0.35},
		"music": {"melody": 0.15, "melody_wave": "pluck", "pad_wave": "strings", "variation": 0.7, "root": 40, "scale": "phrygian", "tempo": 112, "density": 0.7, "brightness": 0.6,
			"pad": 0.5, "arp": 0.7, "bass": 0.7, "pulse": 0.6, "space": 0.3, "seed": 11},
		"ambience": {"type": "room", "volume": 0.4}},
	"joyful": {"bg": {"style": "cloudscape", "a": Color("33244f"), "b": Color("b8614f"), "c": Color("f2c46b"),
			"speed": 0.06, "scale": 2.0, "grain": 0.02, "overlay": "fireflies", "overlay_amount": 0.4},
		"music": {"melody": 0.4, "melody_wave": "pluck", "arp_wave": "epiano", "variation": 0.7, "root": 52, "scale": "major", "tempo": 96, "density": 0.6, "brightness": 0.75,
			"arp": 0.6, "pulse": 0.3, "seed": 5},
		"ambience": {"type": "none"}},
	"sad": {"bg": {"style": "sea", "a": Color("151b26"), "b": Color("33405a"), "c": Color("7d8ca3"),
			"speed": 0.015, "scale": 2.0, "grain": 0.05, "overlay": "rain", "overlay_amount": 0.3},
		"music": {"melody": 0.35, "melody_wave": "epiano", "pad_wave": "strings", "variation": 0.4, "root": 45, "scale": "minor", "tempo": 56, "density": 0.25, "brightness": 0.3,
			"pad": 0.7, "arp": 0.3, "bass": 0.3, "space": 0.8, "seed": 2},
		"ambience": {"type": "rain", "volume": 0.4}},
	# grim and heavy, not frightening (that's "horror")
	"dark": {"bg": {"style": "monoliths", "a": Color("040404"), "b": Color("121212"), "c": Color("3a3a3a"), "speed": 0.02,
			"scale": 3.5, "grain": 0.08, "vignette": 1.3, "overlay": "dust", "overlay_amount": 0.3},
		"music": {"melody": 0.15, "melody_wave": "glass", "variation": 0.3, "root": 38, "scale": "harmonic_minor", "tempo": 50, "density": 0.2, "brightness": 0.2,
			"pad": 0.7, "arp": 0.15, "bass": 0.6, "space": 0.7, "seed": 13},
		"ambience": {"type": "wind", "volume": 0.3}},
	# soft, blurred, floating (wonder and sparkles are "magic")
	"dream": {"bg": {"style": "cloudscape", "a": Color("231238"), "b": Color("54357f"), "c": Color("e0a3d8"),
			"speed": 0.05, "scale": 1.6, "grain": 0.02, "overlay": "sparkles", "overlay_amount": 0.25},
		"music": {"melody": 0.3, "melody_wave": "sine", "variation": 0.5, "root": 55, "scale": "pentatonic", "tempo": 70, "density": 0.45, "brightness": 0.8,
			"pad": 0.6, "arp": 0.55, "bass": 0.2, "space": 0.9, "seed": 9},
		"ambience": {"type": "night", "volume": 0.3},
		"fx": {"reverb": 0.35, "room": 0.9, "chorus": 0.4}},
	"romantic": {"bg": {"style": "sea", "a": Color("2a1028"), "b": Color("8a3a5c"), "c": Color("ffc2d4"),
			"speed": 0.04, "grain": 0.02, "overlay": "petals", "overlay_amount": 0.5},
		"music": {"melody": 0.4, "melody_wave": "epiano", "pad_wave": "strings", "variation": 0.6, "root": 53, "scale": "major", "tempo": 68, "density": 0.35, "brightness": 0.6,
			"pad": 0.7, "arp": 0.45, "bass": 0.3, "space": 0.8, "seed": 21},
		"ambience": {"type": "none"}},
	"horror": {"bg": {"style": "woods", "a": Color("070303"), "b": Color("3a0a0a"), "c": Color("8c1c1c"),
			"speed": 0.025, "scale": 2.2, "grain": 0.09, "vignette": 1.4, "overlay": "heartbeat", "overlay_amount": 0.8,
			"overlay2": "glitch", "overlay2_amount": 0.15},
		"music": {"melody": 0.1, "melody_wave": "glass", "variation": 0.3, "root": 37, "scale": "phrygian", "tempo": 48, "density": 0.15, "brightness": 0.15,
			"pad": 0.8, "arp": 0.1, "bass": 0.7, "pulse": 0.25, "space": 0.9, "seed": 66},
		"ambience": {"type": "room", "volume": 0.6},
		"fx": {"reverb": 0.3, "room": 0.95}},
	"underwater": {"bg": {"style": "reef", "a": Color("04213a"), "b": Color("0b4f6c"), "c": Color("7fd8e8"),
			"speed": 0.03, "scale": 2.0, "grain": 0.03, "overlay": "bubbles", "overlay_amount": 0.6},
		"music": {"melody": 0.2, "melody_wave": "sine", "variation": 0.3, "root": 47, "scale": "lydian", "tempo": 58, "density": 0.3, "brightness": 0.3,
			"pad": 0.75, "arp": 0.35, "bass": 0.3, "space": 1.0, "seed": 31},
		"ambience": {"type": "underwater", "volume": 0.55},
		"fx": {"lowpass": 2200.0, "chorus": 0.3}},
	"noir": {"bg": {"style": "metropolis", "a": Color("08090f"), "b": Color("27304a"), "c": Color("f2c46b"),
			"speed": 0.01, "grain": 0.07, "overlay": "rain", "overlay_amount": 0.6},
		"music": {"melody": 0.35, "melody_wave": "epiano", "variation": 0.6, "root": 43, "scale": "dorian", "tempo": 76, "density": 0.35, "brightness": 0.35,
			"pad": 0.5, "arp": 0.35, "bass": 0.6, "pulse": 0.2, "space": 0.6, "seed": 44},
		"ambience": {"type": "city", "volume": 0.5}},
	"magic": {"bg": {"style": "crystals", "a": Color("070b1f"), "b": Color("27c4a0"), "c": Color("b48cff"),
			"speed": 0.04, "scale": 2.5, "grain": 0.02, "overlay": "sparkles", "overlay_amount": 0.7,
			"overlay2": "stars", "overlay2_amount": 0.4},
		"music": {"melody": 0.35, "melody_wave": "glass", "variation": 0.6, "root": 54, "scale": "lydian", "tempo": 72, "density": 0.55, "brightness": 0.85,
			"pad": 0.6, "arp": 0.7, "bass": 0.25, "space": 0.95, "seed": 77},
		"ambience": {"type": "night", "volume": 0.25}},
	"storm": {"bg": {"style": "sea", "a": Color("05070c"), "b": Color("1c2433"), "c": Color("9aa9c4"),
			"speed": 0.15, "scale": 3.0, "grain": 0.06, "overlay": "rain", "overlay_amount": 0.9,
			"overlay2": "lightning", "overlay2_amount": 0.8},
		"music": {"melody": 0.2, "melody_wave": "strings", "pad_wave": "strings", "variation": 0.8, "root": 40, "scale": "minor", "tempo": 100, "density": 0.55, "brightness": 0.4,
			"pad": 0.6, "arp": 0.4, "bass": 0.7, "pulse": 0.5, "space": 0.5, "seed": 55},
		"ambience": {"type": "storm", "volume": 0.6}},
	"retro": {"bg": {"style": "grid", "a": Color("1a0533"), "b": Color("ff2e88"), "c": Color("2ee6ff"),
			"speed": 0.05, "scale": 2.0, "grain": 0.03, "overlay": "scanlines", "overlay_amount": 0.7},
		"music": {"melody": 0.4, "melody_wave": "square", "arp_wave": "square", "variation": 0.8, "root": 48, "scale": "minor", "tempo": 118, "density": 0.7, "brightness": 0.9,
			"pad": 0.4, "arp": 0.8, "bass": 0.6, "pulse": 0.6, "space": 0.3, "seed": 88},
		"ambience": {"type": "none"}},
	"journey": {"bg": {"style": "peaks", "a": Color("1d2a3a"), "b": Color("e08a5c"), "c": Color("ffd9a0"),
			"speed": 0.02, "grain": 0.02, "overlay": "mist", "overlay_amount": 0.5},
		"music": {"melody": 0.4, "melody_wave": "flute", "variation": 0.7, "root": 50, "scale": "mixolydian", "tempo": 84, "density": 0.5, "brightness": 0.65,
			"pad": 0.55, "arp": 0.55, "bass": 0.45, "pulse": 0.15, "space": 0.6, "seed": 12},
		"ambience": {"type": "wind", "volume": 0.3}},
	# hacking, neon tech: falling code (screens and synthwave are "retro")
	"cyber": {"bg": {"style": "metropolis", "a": Color("02040a"), "b": Color("0f3b5a"), "c": Color("00ffd0"),
			"speed": 0.06, "scale": 2.5, "grain": 0.04, "overlay": "data", "overlay_amount": 0.6},
		"music": {"melody": 0.3, "melody_wave": "saw", "variation": 0.8, "root": 45, "scale": "phrygian", "tempo": 124, "density": 0.75, "brightness": 0.8,
			"pad": 0.35, "arp": 0.8, "bass": 0.75, "pulse": 0.75, "space": 0.35, "seed": 99},
		"ambience": {"type": "hum", "volume": 0.35}},
	"campfire": {"bg": {"style": "woods", "a": Color("080404"), "b": Color("3a160a"), "c": Color("c8602a"),
			"speed": 0.05, "scale": 2.0, "grain": 0.04, "overlay": "embers", "overlay_amount": 0.7,
			"overlay2": "stars", "overlay2_amount": 0.25},
		"music": {"melody": 0.4, "melody_wave": "pluck", "arp_wave": "pluck", "variation": 0.5, "root": 47, "scale": "pentatonic", "tempo": 70, "density": 0.4, "brightness": 0.5,
			"pad": 0.45, "arp": 0.5, "bass": 0.35, "space": 0.5, "seed": 17},
		"ambience": {"type": "fire", "volume": 0.6}},
	# --- triumph, action, comedy, celebration ---
	# victory, a rescue, a big decision: bright, marching, light shafts
	"heroic": {"bg": {"style": "cloudscape", "a": Color("1a2850"), "b": Color("c8963c"), "c": Color("ffe7a0"), "speed": 0.05,
			"scale": 2.0, "grain": 0.02, "overlay": "rays", "overlay_amount": 0.6},
		"music": {"melody": 0.45, "melody_wave": "strings", "pad_wave": "strings", "arp_wave": "pluck", "variation": 0.7, "root": 50,
			"scale": "mixolydian", "tempo": 108, "density": 0.6, "brightness": 0.75, "pad": 0.6, "arp": 0.5, "bass": 0.6,
			"pulse": 0.6, "space": 0.6, "seed": 101},
		"ambience": {"type": "wind", "volume": 0.25}},
	# fights, chases, sieges: smoke and sparks, heavy drums
	"battle": {"bg": {"style": "monoliths", "a": Color("0d0a0a"), "b": Color("4a1e10"), "c": Color("ff6a2a"), "speed": 0.12,
			"scale": 2.4, "grain": 0.08, "vignette": 1.2, "overlay": "smoke", "overlay_amount": 0.7, "overlay2": "embers", "overlay2_amount": 0.5},
		"music": {"melody": 0.3, "melody_wave": "saw", "pad_wave": "strings", "arp_wave": "saw", "variation": 0.9, "root": 40,
			"scale": "harmonic_minor", "tempo": 132, "density": 0.75, "brightness": 0.6, "pad": 0.45, "arp": 0.7, "bass": 0.8,
			"pulse": 0.85, "space": 0.35, "seed": 102},
		"ambience": {"type": "crowd", "volume": 0.3}},
	# comedy, mischief, cartoons, children's stories
	"whimsical": {"bg": {"style": "crystals", "a": Color("2a2350"), "b": Color("ff9ec4"), "c": Color("ffe58a"), "speed": 0.07,
			"scale": 1.8, "grain": 0.01, "overlay": "bubbles", "overlay_amount": 0.4},
		"music": {"melody": 0.45, "melody_wave": "pluck", "arp_wave": "square", "arp_pattern": "updown", "variation": 0.7, "root": 55,
			"scale": "major", "tempo": 104, "density": 0.55, "brightness": 0.8, "pad": 0.35, "arp": 0.6, "bass": 0.5,
			"pulse": 0.35, "swing": 0.3, "space": 0.4, "seed": 103},
		"ambience": {"type": "none"}},
	# parties, holidays, weddings
	"festive": {"bg": {"style": "metropolis", "a": Color("1a0f2e"), "b": Color("d43f6f"), "c": Color("ffd24a"), "speed": 0.06,
			"grain": 0.02, "overlay": "confetti", "overlay_amount": 0.7, "overlay2": "sparkles", "overlay2_amount": 0.3},
		"music": {"melody": 0.45, "melody_wave": "epiano", "arp_wave": "epiano", "variation": 0.8, "root": 52, "scale": "major",
			"tempo": 120, "density": 0.7, "brightness": 0.85, "pad": 0.4, "arp": 0.6, "bass": 0.7, "pulse": 0.8, "space": 0.4, "seed": 104},
		"ambience": {"type": "crowd", "volume": 0.35}},
	# --- memory, the sacred, the uncanny ---
	# memories, flashbacks, old letters: warm sepia, like an old recording
	"nostalgia": {"bg": {"style": "dunes", "a": Color("2a1d12"), "b": Color("8a6a45"), "c": Color("f0d8a8"), "speed": 0.02,
			"grain": 0.06, "vignette": 1.3, "overlay": "dust", "overlay_amount": 0.4},
		"music": {"melody": 0.4, "melody_wave": "epiano", "arp_wave": "pluck", "variation": 0.5, "root": 48, "scale": "mixolydian",
			"tempo": 72, "density": 0.35, "brightness": 0.45, "pad": 0.6, "arp": 0.35, "bass": 0.35, "space": 0.6, "seed": 105},
		"ambience": {"type": "room", "volume": 0.25},
		"fx": {"lowpass": 4500.0}},
	# temples, rituals, funerals, revelations: solemn, stone, light from above
	"sacred": {"bg": {"style": "monoliths", "a": Color("1c1a24"), "b": Color("6a5a45"), "c": Color("fff0c8"), "speed": 0.01,
			"grain": 0.03, "overlay": "rays", "overlay_amount": 0.7, "overlay2": "dust", "overlay2_amount": 0.25},
		"music": {"melody": 0.3, "melody_wave": "organ", "pad_wave": "organ", "variation": 0.3, "root": 45, "scale": "dorian",
			"tempo": 52, "density": 0.25, "brightness": 0.5, "pad": 0.8, "arp": 0.2, "bass": 0.4, "space": 1.0, "seed": 106},
		"ambience": {"type": "room", "volume": 0.3},
		"fx": {"reverb": 0.45, "room": 0.95}},
	# liminal places, "something is wrong": quiet, pale, slightly out of tune
	"eerie": {"bg": {"style": "peaks", "a": Color("0c120e"), "b": Color("2e3f33"), "c": Color("a8c8a0"), "speed": 0.015,
			"grain": 0.07, "vignette": 1.3, "overlay": "mist", "overlay_amount": 0.6},
		"music": {"melody": 0.15, "melody_wave": "glass", "arp_wave": "glass", "variation": 0.3, "root": 44, "scale": "lydian",
			"tempo": 50, "density": 0.15, "brightness": 0.3, "pad": 0.55, "arp": 0.2, "bass": 0.25, "space": 0.9, "seed": 107},
		"ambience": {"type": "hum", "volume": 0.3},
		"fx": {"chorus": 0.2, "pitch": 0.97}},
	# --- places ---
	# snow and cold: lonely or cosy
	"winter": {"bg": {"style": "peaks", "a": Color("1a2a40"), "b": Color("8fb0cf"), "c": Color("f4fbff"), "speed": 0.01,
			"grain": 0.02, "overlay": "snow", "overlay_amount": 0.7},
		"music": {"melody": 0.35, "melody_wave": "bell", "pad_wave": "strings", "arp_wave": "bell", "variation": 0.5, "root": 50,
			"scale": "dorian", "tempo": 64, "density": 0.35, "brightness": 0.6, "pad": 0.6, "arp": 0.45, "bass": 0.3, "space": 0.8, "seed": 108},
		"ambience": {"type": "wind", "volume": 0.4}},
	# heat, sand, ruins, pilgrimages
	"desert": {"bg": {"style": "dunes", "a": Color("3a1f10"), "b": Color("d08a4a"), "c": Color("ffe0a0"), "speed": 0.02,
			"grain": 0.03, "overlay": "sand", "overlay_amount": 0.6},
		"music": {"melody": 0.4, "melody_wave": "pluck", "arp_wave": "pluck", "variation": 0.6, "root": 47, "scale": "harmonic_minor",
			"tempo": 80, "density": 0.45, "brightness": 0.6, "pad": 0.45, "arp": 0.5, "bass": 0.45, "pulse": 0.3, "space": 0.6, "seed": 109},
		"ambience": {"type": "wind", "volume": 0.45}},
	# sci-fi exploration, the cosmos, vastness
	"space": {"bg": {"style": "cloudscape", "a": Color("04040e"), "b": Color("3a2a7a"), "c": Color("4ac8e8"), "speed": 0.01,
			"scale": 2.0, "grain": 0.02, "vignette": 1.1, "overlay": "shooting_stars", "overlay_amount": 0.8},
		"music": {"melody": 0.25, "melody_wave": "sine", "pad_wave": "strings", "arp_wave": "glass", "variation": 0.5, "root": 46,
			"scale": "lydian", "tempo": 60, "density": 0.3, "brightness": 0.55, "pad": 0.7, "arp": 0.4, "bass": 0.3, "space": 1.0, "seed": 110},
		"ambience": {"type": "hum", "volume": 0.25}},
	# woods, nature spirits, hunts: alive, green, birds
	"forest": {"bg": {"style": "woods", "a": Color("0a1a10"), "b": Color("2f6a3a"), "c": Color("c8e8a0"), "speed": 0.01,
			"grain": 0.03, "overlay": "leaves", "overlay_amount": 0.5, "overlay2": "rays", "overlay2_amount": 0.45},
		"music": {"melody": 0.4, "melody_wave": "flute", "arp_wave": "pluck", "variation": 0.6, "root": 50, "scale": "dorian",
			"tempo": 78, "density": 0.45, "brightness": 0.6, "pad": 0.5, "arp": 0.45, "bass": 0.35, "pulse": 0.15, "space": 0.7, "seed": 111},
		"ambience": {"type": "forest", "volume": 0.45}},
	# --- beginnings, institutions, altered states ---
	# new beginnings, hope after loss, epilogues
	"dawn": {"bg": {"style": "cloudscape", "a": Color("2a2a5a"), "b": Color("f0a080"), "c": Color("ffe8b0"), "speed": 0.01,
			"grain": 0.02, "overlay": "rays", "overlay_amount": 0.4},
		"music": {"melody": 0.35, "melody_wave": "bell", "arp_wave": "bell", "variation": 0.5, "root": 52, "scale": "major",
			"tempo": 70, "density": 0.35, "brightness": 0.65, "pad": 0.6, "arp": 0.4, "bass": 0.3, "space": 0.75, "seed": 112},
		"ambience": {"type": "forest", "volume": 0.3}},
	# hospitals, labs, offices, interrogations: cold, white, sparse
	"sterile": {"bg": {"style": "grid", "a": Color("e8eef2"), "b": Color("c0ccd4"), "c": Color("ffffff"), "speed": 0.005,
			"grain": 0.015, "vignette": 0.4},
		"music": {"melody": 0.15, "melody_wave": "sine", "pad_wave": "sine", "arp_wave": "sine", "variation": 0.3, "root": 57,
			"scale": "major", "tempo": 90, "density": 0.2, "brightness": 0.7, "pad": 0.3, "arp": 0.35, "bass": 0.15, "pulse": 0.1,
			"space": 0.3, "seed": 113},
		"ambience": {"type": "hum", "volume": 0.25}},
	# fever, intoxication, madness: warped and unstable
	"delirium": {"bg": {"style": "reef", "a": Color("1a0a2a"), "b": Color("8a2a6a"), "c": Color("e8c84a"), "speed": 0.09,
			"scale": 2.6, "grain": 0.05, "overlay": "ripples", "overlay_amount": 0.6, "overlay2": "glitch", "overlay2_amount": 0.1},
		"music": {"melody": 0.3, "melody_wave": "epiano", "arp_wave": "glass", "variation": 0.9, "root": 41, "scale": "harmonic_minor",
			"tempo": 88, "density": 0.5, "brightness": 0.6, "pad": 0.55, "arp": 0.6, "bass": 0.5, "pulse": 0.3, "swing": 0.15,
			"space": 0.8, "seed": 114},
		"ambience": {"type": "none"},
		"fx": {"chorus": 0.6, "phaser": 0.5, "pitch": 0.96}},
}


## How the built-in moods are grouped in the editor's mood gallery, with a
## few words on when to use each (shown under the thumbnail).
const GROUPS := [
	["Feelings", ["calm", "joyful", "sad", "romantic", "tense", "dark", "horror"]],
	["Mind", ["dream", "delirium", "nostalgia", "mystery", "eerie"]],
	["Wonder", ["magic", "sacred", "space"]],
	["Action & fun", ["heroic", "battle", "whimsical", "festive"]],
	["Places", ["underwater", "storm", "winter", "desert", "forest", "campfire", "journey", "dawn",
		"noir", "cyber", "retro", "sterile"]],
]
const DESCRIPTIONS := {
	"calm": "quiet moments, everyday life", "joyful": "good news, light comedy",
	"sad": "loss, rain at the window", "romantic": "love, tenderness",
	"tense": "suspense, a countdown", "dark": "grim and heavy", "horror": "fear, monsters",
	"dream": "dreams, floating", "delirium": "fever, madness", "nostalgia": "memories, flashbacks",
	"mystery": "curiosity, investigation", "eerie": "liminal, something is wrong",
	"magic": "wonder, spells", "sacred": "temples, revelations", "space": "the cosmos, sci-fi",
	"heroic": "victory, big decisions", "battle": "fights, chases", "whimsical": "comedy, mischief",
	"festive": "parties, holidays", "underwater": "under the sea", "storm": "bad weather",
	"winter": "snow and cold", "desert": "heat, sand, ruins", "forest": "woods, nature",
	"campfire": "warmth, stories by the fire", "journey": "travel, open roads",
	"dawn": "new beginnings, epilogues", "noir": "detective, city at night",
	"cyber": "hacking, neon tech", "retro": "synthwave, old screens", "sterile": "hospitals, labs, offices",
}


## Short description of a mood for the editor ("extends storm" for project moods).
static func describe(mood: String) -> String:
	if DESCRIPTIONS.has(mood):
		return DESCRIPTIONS[mood]
	_load_project()
	var parent: String = _project.get(mood, {}).get("extends", "")
	return "project mood" + (", from " + parent if parent != "" else "")


static func names() -> Array:
	_load_project()
	var out := BUILTIN.keys()
	for k in _project:
		if not out.has(k):
			out.append(k)
	return out


static func is_builtin(mood: String) -> bool:
	return BUILTIN.has(mood)


## Full preset: schema defaults <- builtin/extends <- project file <- overrides.
static func get_preset(mood: String, overrides: Dictionary = {}) -> Dictionary:
	_load_project()
	var p := deep_merge(BASE, {})
	var proj: Dictionary = _project.get(mood, {})
	var parent: String = proj.get("extends", "")
	if BUILTIN.has(mood):
		p = deep_merge(p, BUILTIN[mood])
	elif parent != "" and parent != mood:
		p = deep_merge(p, get_preset(parent).duplicate(true)) if not BUILTIN.has(parent) else deep_merge(p, BUILTIN[parent])
	elif not _project.has(mood):
		p = deep_merge(p, BUILTIN["calm"])
	p = deep_merge(p, proj)
	p.erase("extends")
	for key in overrides:
		set_dotted(p, key, overrides[key])
	return _coerce_all(p)


## Makes every value match its schema type (JSON stores 3 as 3.0, colours as text).
static func _coerce_all(p: Dictionary) -> Dictionary:
	for key in SCHEMA:
		var parts: PackedStringArray = key.split(".")
		if p.has(parts[0]) and p[parts[0]].has(parts[1]):
			p[parts[0]][parts[1]] = coerce(key, p[parts[0]][parts[1]])
	return p


static func get_dotted(p: Dictionary, key: String):
	var parts := key.split(".")
	return p.get(parts[0], {}).get(parts[1]) if parts.size() == 2 else p.get(key)


static func set_dotted(p: Dictionary, key: String, value) -> void:
	var parts := key.split(".")
	if parts.size() != 2:
		return
	if not p.has(parts[0]):
		p[parts[0]] = {}
	p[parts[0]][parts[1]] = coerce(key, value)


static func deep_merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate(true)
	for k in b:
		if out.get(k) is Dictionary and b[k] is Dictionary:
			out[k] = deep_merge(out[k], b[k])
		elif out.get(k) is Color and b[k] is String:
			out[k] = Color(b[k])
		else:
			out[k] = b[k]
	return out


# --- values & validation -------------------------------------------------------------

## Converts a value (possibly text from a command or JSON) to the key's type.
static func coerce(key: String, value):
	var sch: Dictionary = SCHEMA.get(key, {})
	match sch.get("type", ""):
		"float":
			return float(value) if (value is float or value is int or (value is String and value.is_valid_float())) else sch["default"]
		"int":
			return int(round(float(value))) if (value is float or value is int or (value is String and value.is_valid_float())) else sch["default"]
		"bool":
			if value is String:
				return value.to_lower() in ["true", "on", "yes", "1"]
			return true if value else false
		"color":
			if value is Color:
				return value
			return Color(str(value)) if str(value).begins_with("#") or Color.html_is_valid(str(value)) else sch["default"]
		"enum":
			return str(value)
		"file", "image":
			return str(value) if value != null else ""
	return value


## Value for saving in JSON (colours as #hex).
static func to_json_value(value):
	if value is Color:
		return "#" + value.to_html(false)
	return value


## Returns "" when key/value are valid, else a short error.
static func check_value(key: String, value) -> String:
	if not SCHEMA.has(key):
		return "Unknown setting '%s'." % key
	var sch: Dictionary = SCHEMA[key]
	var t: String = sch["type"]
	var text := str(value)
	match t:
		"float", "int":
			if not (value is float or value is int or text.is_valid_float()):
				return "%s needs a number." % key
			var x := float(value) if not (value is String) else text.to_float()
			if x < sch["min"] - 0.0001 or x > sch["max"] + 0.0001:
				return "%s must be between %s and %s." % [key, str(sch["min"]), str(sch["max"])]
		"enum":
			if not sch["options"].has(text):
				return "'%s' isn't a valid %s (options: %s)." % [text, key, ", ".join(PackedStringArray(sch["options"]))]
		"color":
			if not (value is Color) and not Color.html_is_valid(text.trim_prefix("#")):
				return "%s needs a colour like #ff8800." % key
		"bool":
			if not (value is bool) and not text.to_lower() in ["true", "false", "on", "off", "yes", "no", "1", "0"]:
				return "%s needs on/off." % key
		"file":
			if text != "" and not audio_exists(text):
				return "Audio file '%s' not found." % text
		"image":
			if text != "" and not image_exists(text):
				return "Image '%s' not found." % text
	return ""


static func image_exists(path: String) -> bool:
	return path != "" and (ResourceLoader.exists(path) or FileAccess.file_exists(path))


static var _textures := {}

## Loads an image as a texture: imported resources, or plain files (user://,
## files added while the game runs). Cached; null when it can't be read.
static func load_image(path: String) -> Texture2D:
	if path == "":
		return null
	if _textures.has(path):
		return _textures[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img:
			tex = ImageTexture.create_from_image(img)
	if tex:
		_textures[path] = tex
	return tex


static func is_neutral_fx(key: String, value) -> bool:
	return SCHEMA.has(key) and is_equal_approx(float(value), float(SCHEMA[key]["default"]))


## Overrides that apply an @fx preset (every effect set explicitly).
static func fx_preset_overrides(name: String) -> Dictionary:
	var out := {}
	var preset: Dictionary = FX_PRESETS.get(name, {})
	for key in SCHEMA:
		if key.begins_with("fx.") and key != "fx.sfx":
			var p: String = key.substr(3)
			out[key] = preset.get(p, SCHEMA[key]["default"])
	return out


# --- sounds ---------------------------------------------------------------------------

## Project sound names -> files, from res://trama_moods.json.
static func get_sounds() -> Dictionary:
	_load_project()
	return _sounds


static func save_sounds(sounds: Dictionary) -> void:
	_load_project()
	_sounds = sounds
	_write()


## Resolves a sound or track name: project alias, else the text itself if it's
## a path. Returns "" for built-in procedural sound names.
static func resolve_audio(name: String) -> String:
	if name.begins_with("res://") or name.begins_with("user://"):
		return name
	return str(get_sounds().get(name, ""))


static func audio_exists(name: String) -> bool:
	var p := resolve_audio(name)
	return p != "" and (ResourceLoader.exists(p) or FileAccess.file_exists(p))


# --- project file ---------------------------------------------------------------------

## Project moods (raw, as written in res://trama_moods.json).
static func get_project_moods() -> Dictionary:
	_load_project()
	return _project


static func save_project_moods(moods: Dictionary) -> void:
	_load_project()
	_project = moods
	_write()


static func _write() -> void:
	var data := {"moods": _to_json(_project)}
	if not _sounds.is_empty():
		data["sounds"] = _sounds
	var f := FileAccess.open(PROJECT_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()
	_project_mtime = FileAccess.get_modified_time(PROJECT_FILE)


static func _to_json(v):
	if v is Color:
		return "#" + v.to_html(false)
	if v is Dictionary:
		var o := {}
		for k in v:
			o[k] = _to_json(v[k])
		return o
	return v


static func _load_project() -> void:
	if not FileAccess.file_exists(PROJECT_FILE):
		if _project_mtime != -2:
			_project = {}
			_sounds = {}
			_project_mtime = -2
		return
	var mt := FileAccess.get_modified_time(PROJECT_FILE)
	if mt == _project_mtime:
		return
	_project_mtime = mt
	var data = JSON.parse_string(FileAccess.get_file_as_string(PROJECT_FILE))
	_project = data.get("moods", {}) if data is Dictionary else {}
	_sounds = data.get("sounds", {}) if data is Dictionary else {}
