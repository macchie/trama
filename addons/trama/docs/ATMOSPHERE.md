# Atmosphere: moods, music, tracks, ambience, audio effects and sounds

Every scene has an **atmosphere**: a moving background, procedural music, an optional
background music file ("track"), two ambience layers and a chain of audio effects. On top
of that, any line can play a **sound effect**.

You control it at three levels, from broad to precise:

| Level | Where | Use it for |
|---|---|---|
| **Moods** | Atmosphere ▸ Moods tab, `res://trama_moods.json` | Reusable presets: "noir", "storm", your own "office_night" |
| **Scene atmosphere** | Node tab → *Atmosphere*, `tweak:` in text | One scene that is "noir, but with rain and an echo" |
| **Commands** | `@mood`, `@tweak`, `@music`, `@track`, `@ambience`, `@fx`, `@sfx` in the scene text | Changes at an exact line: thunder now, the radio turns on now |

Everything is saved in the player's save files, so loading a game restores the exact sound
and look.

---

## 1. How the layers combine

From bottom to top, later layers win:

1. **Defaults** of every setting (tables in section 7).
2. **The mood**: built-in values, or `extends` + your values for project moods.
3. **Your project's changes** to that mood (Atmosphere ▸ Moods tab).
4. **The scene's overrides** (Atmosphere panel / `tweak:`).
5. **Commands** run in the scene (`@tweak`, `@fx`, …).

### What happens when a scene starts

| The scene's mood is… | Result |
|---|---|
| A mood (e.g. `noir`) | The atmosphere becomes that mood + this scene's overrides. Earlier commands and overrides are dropped. |
| **(keep current)** with no overrides | Nothing changes: the previous atmosphere, commands included, carries on. |
| **(keep current)** with overrides | The previous atmosphere carries on, with this scene's overrides added on top. Good for "same place, but now the radio is on". |

The change is smooth. **Transition** sets how many seconds it takes (`-1` = default of about
1.5 s, `0` = hard cut). It applies to the background, the music, the effects and the
track's crossfade.

**Track continuity:** if the new scene uses the same track file as the previous one, the
track keeps playing without restarting. A different file crossfades, using the new track's
fade-in and the old track's fade-out.

---

## 2. Scene atmosphere (the Node tab)

Select a scene and scroll to **ATMOSPHERE**:

- **Mood**: the starting preset, or *(keep current)*.
- **Transition**: seconds (see above).
- A summary of what is changed, a live **preview** of the background, and **Play sound** to
  hear the result (only one preview plays at a time; the sound stops when you pick another).
- All settings, grouped in sections. A changed setting is marked **•** and has a **↺** button
  to undo just that one. Section titles show how many settings are changed.
- **Reset all** removes every override of this scene.
- **Save as new mood…** turns "mood + overrides" into a reusable project mood (it `extends`
  the base mood), sets the scene to it and clears the overrides.

The scene node on the canvas shows a short summary, e.g.
`Atmosphere: ♪ theme.ogg · fx · +2 tweaks · 3 audio cues`.

In the text format the same data is the `transition:` and `tweak:` header fields:

```
=== cellar | scene | mood: dark | transition: 3 | tweak: {"fx.reverb": 0.5, "track.file": "res://music/cellar.ogg"}
```

---

### Title screen and endings

The **Start** node and every **Ending** node have the same Atmosphere panel:

- Start: the **title screen's** atmosphere (calm when no mood is picked).
- Ending: the atmosphere of that **ending's screen and of the credits** rolled after it
  ("keep the last scene's" by default). The credits are written once for the story, so each
  ending changes only how they look and sound.

## 3. Moods (the Atmosphere ▸ Moods tab)

- Pick a mood to edit it with a live preview. Built-in moods can be changed: only the
  differences are saved, and **Reset** brings back the original. Changed settings show
  **•** and **↺**.
- **New…** creates a mood starting from any existing one. Project moods can be **deleted**.
- Everything is stored in `res://trama_moods.json`:

```json
{
  "moods": {
    "calm":   { "music": { "tempo": 60.0 } },
    "office_night": { "extends": "noir", "bg": { "overlay": "rain", "overlay_amount": 0.4 },
                      "track": { "file": "res://music/office.ogg" } }
  },
  "sounds": { "typewriter": "res://sfx/typewriter.wav" }
}
```

**Built-in moods (31).** Each one covers a different situation, so that two moods never
look and sound the same; pick the closest one and tweak it.

| Group | Mood | For | Looks / sounds like |
|---|---|---|---|
| Feelings | calm | quiet moments, everyday life | 3D calm sea, soft pads |
| | joyful | good news, light comedy | bright volumetric clouds, fireflies, major tune |
| | sad | loss, rain at the window | 3D grey sea, slow, rain |
| | romantic | love, tenderness | 3D dusk sea, petals |
| | tense | suspense indoors, a countdown | 3D red crystal shards, faint heartbeat, fast pulse |
| | dark | grim and heavy, not frightening | 3D black monoliths, dust, low drone |
| | horror | fear, monsters | 3D black woods in mist, low dissonant music |
| Mind | dream | dreams, softness, floating | volumetric violet clouds, chorus |
| | delirium | fever, intoxication, madness | 3D warped reef, ripples, wobbly pitch |
| | nostalgia | memories, flashbacks | 3D sepia dunes, dust, muffled sound |
| | mystery | curiosity, investigation | 3D violet monoliths in fog, glass melody |
| | eerie | liminal places, "something is wrong" | 3D pale green peaks in mist, hum, out of tune |
| Wonder | magic | wonder, spells, sparkles | 3D glowing crystals, sparkles, stars |
| | sacred | temples, rituals, revelations | 3D stone monoliths, light shafts, organ, big reverb |
| | space | the cosmos, sci-fi exploration | volumetric cosmic clouds, shooting stars, hum |
| Action | heroic | victory, rescue, big decisions | golden volumetric clouds, light shafts, strings |
| | battle | fights, chases, sieges | 3D ruined monoliths, smoke and embers, drums |
| Fun | whimsical | comedy, mischief, children's stories | 3D pastel crystals, bubbles, swing |
| | festive | parties, holidays, weddings | 3D festive skyline, confetti, epiano, crowd |
| Places | underwater | under the sea | 3D reef with caustics and light shafts, bubbles |
| | storm | weather outside | 3D stormy sea, rain and lightning, thunder |
| | winter | snow and cold | 3D snowy peaks, bells, wind |
| | desert | heat, sand, ruins | 3D dunes, blowing sand |
| | forest | woods and nature | 3D woods with sun through the canopy, falling leaves, birds |
| | campfire | warmth, stories by the fire | 3D night woods, embers, crackling fire |
| | journey | travel, open roads | 3D mountains at sunset, fog in the valleys |
| | dawn | new beginnings, epilogues | sunrise volumetric clouds, light shafts, birds |
| | noir | detective, city at night | 3D city skyline, rain |
| | cyber | hacking, neon tech | 3D neon city, falling code, machine hum |
| | retro | synthwave, old screens | 3D neon grid, scanlines, arcade music |
| | sterile | hospitals, labs, offices | 3D cold grid, sparse, hum |

Some of them use effects already (underwater is muffled, nostalgia is filtered, sacred and
dream have reverb, eerie and delirium bend the pitch).

---

## 4. Commands

Commands go on their own line in a scene, run when the player reaches that line, and stay
in effect until the next scene with a mood (except `@sfx`, which just plays). Arguments can
use `{expressions}`. The optional last number is a fade time in seconds.

| Command | Example | What it does |
|---|---|---|
| `@mood name [s]` | `@mood storm 3` | Switch to another mood; clears overrides and earlier commands |
| `@tweak setting value [s]` | `@tweak bg.overlay rain` | Change any setting (keys in section 7) |
| `@music on` / `@music off [s]` | `@music off 4` | Procedural music on/off |
| `@music setting value [s]` | `@music tempo 120 2` | A procedural music setting (`tempo`, `scale`, `volume`, `arp_wave`, …) |
| `@track file-or-name [s]` | `@track res://music/chase.ogg 1` | Play a background track (crossfade in `s` seconds) |
| `@track stop [s]` | `@track stop 3` | Fade the track out |
| `@track volume v [s]` | `@track volume 0.3 2` | Track volume, e.g. to duck under a dialogue |
| `@ambience type [volume]` | `@ambience rain 0.6` | First ambience layer |
| `@ambience2 type [volume]` | `@ambience2 city 0.2` | Second ambience layer, mixed with the first |
| `@ambience stop` / `@ambience volume v` | `@ambience2 stop` | Stop it / change its volume |
| `@fx preset [s]` | `@fx telephone 0.5` | Apply an effect preset (section 5) |
| `@fx effect value [s]` | `@fx lowpass 800 2` | One effect (`lowpass`, `reverb`, `pitch`, …) |
| `@fx reset [s]` | `@fx reset 1` | Back to the mood's own effects |
| `@sfx name [volume] [pitch]` | `@sfx thunder 0.8 0.9` | Play a sound effect once |
| `@bg file [s]` / `@bg none [s]` | `@bg res://art/station.png 2` | A picture over the background, cross-fading |

Mistakes (unknown names, values out of range, missing files) appear in the **Problems** tab
with a clear message, before you ever run the game. Type `@` in the scene editor for
suggestions; after `@sfx`, `@track`, `@fx`, `@tweak`, `@ambience`, `@music` and `@mood` you
get the valid names.

### Example

```
=== call | scene | mood: campfire | "A call from home"
@sfx phone 0.8
The phone rang twice.
@fx telephone 0.5
Mum: Did you find a flat?
Mum: Come home, the sun's out in Oropa.
@fx reset 1
I looked at the rain. I looked at the cats.
```

---

## 5. Audio effects

The effects work on the procedural music, the track and both ambience layers (like a filter
over the whole soundscape). With **Affect sound effects** (`fx.sfx`) on, they also apply to
`@sfx` and the typing sounds. Effects that are off cost nothing.

Changes glide smoothly, so `@fx lowpass 600 3` sounds like walking into another room.

**Presets** for `@fx name`:

| Preset | Sounds like |
|---|---|
| `muffle` | Through a wall |
| `underwater` | Under water |
| `radio` | An old radio |
| `telephone` | A phone call |
| `dream` | A dream: big soft reverb and chorus |
| `echo` | A clear repeating echo |
| `cave` | A huge stone room |
| `distant` | Far away and quieter |
| `slowmo` | Slow motion: lower and darker |
| `chipmunk` | High-pitched, comic |
| `nightmare` | Low, swirling and gritty |

A preset sets every effect (the ones it doesn't use go back to off), so presets don't stack;
combine by following a preset with single effects: `@fx radio` then `@fx echo 0.3`.

---

## 6. Sound effects and your own audio files

**Built-in sounds (25)**, generated at load time (no files, work on the web):
thunder, rumble, knock, door, footsteps, glass, phone, meow, purr, bell, ding, whoosh,
heartbeat, drip, clock, coin, splash, gust, click, stinger_tense, stinger_magic,
choice_show, choice_pick, ending, page. Preview them in the **Sounds** tab.

**Your files** (`.ogg`, `.mp3`, `.wav`) can be used directly by path
(`@sfx res://sfx/typewriter.wav`, `@track res://music/theme.ogg`) or registered with a short
name in the **Sounds** tab (`@sfx typewriter`, `@track theme`). Names are stored in
`res://trama_moods.json`, so you can move a file and only fix one place.

- Use **ogg** for music (small, loops cleanly); wav for short effects.
- Tracks loop by default (`track.loop`); `track.start` skips an intro.
- The procedural music keeps playing under a track unless you turn it off
  (`music.enabled`, `@music off`). Many moods sound good with a quiet procedural pad under a
  track.
- The player's **Music** volume slider controls both the procedural music and tracks;
  **Ambience** and **Effects** have their own sliders.

---

## 6b. How the procedural music works

The music is a small song generated from the mood, not a loop.

- **Song form.** A song has sections (A, B and, with high *Variation*, a breakdown C with no
  drums or bass). Each section has its own chord progression (the B section picks another
  one; the second half of a section swaps some chords for relatives), bass pattern,
  arpeggio rhythm, drum pattern and pad style (sustained, re-struck or stabs). The first
  bars are an intro: pad only, then bass and arpeggio, then the melody.
- **Melody.** A two-bar motif in the mood's scale, built on the chords: it's played, then
  answered (the same shape moved, ending on the home note), and slowly mutated on later
  passes. The arpeggio gets thinner while the melody plays.
- **Groove.** Bass patterns from long roots to walking lines; drums with kick, snare, hats,
  ghost notes, fills at the end of a section and a soft cymbal at the start of the next.
- **Variation** (0–1) sets how much of this happens: 0 is one steady loop, 1 a song that
  keeps moving. **Seed** picks a different song in the same style.

**Instruments** (for pad, arpeggio, bass and melody): `pad` and `strings` (detuned, slow,
filtered), `sine`, `square`, `saw`, `organ`, `bass`, `bell`, `epiano` and `glass` (FM
synthesis), `pluck` (a plucked string, Karplus-Strong) and `flute` (breathy, with vibrato).
Every note has an ADSR envelope and its own low-pass filter that follows the envelope
(*Brightness* moves all the filters); voices are spread in stereo, and the arpeggio and
melody feed a tempo-synced ping-pong echo (*Reverb* sets its amount).

## 7. Every setting

### Background

| Key | Setting | Values | Default | What it does |
|---|---|---|---|---|
| `bg.style` | Style | fog, gradient, geometric, waves, aurora, bokeh, plasma, cells, tunnel, ink, hills, city, sky, nebula, forest, peaks, monoliths, dunes, sea, metropolis, crystals, cloudscape, woods, reef, grid | `"fog"` | The kind of procedural background. The last ten (peaks, monoliths, dunes, sea, metropolis, crystals, cloudscape, woods, reef, grid) are raymarched 3D scenes with ambient occlusion and volumetric lighting — the sun scatters through the fog and casts real light shafts (god rays) between the shapes; cloudscape is fully volumetric clouds. Every built-in mood now uses one of these 3D scenes. |
| `bg.a` | Dark colour | `#rrggbb` | `#12293b` | Darkest colour of the background. |
| `bg.b` | Mid colour | `#rrggbb` | `#2e6e7d` | Main colour of the background. |
| `bg.c` | Light colour | `#rrggbb` | `#9ed4c7` | Highlights, lights and overlay colour. |
| `bg.speed` | Speed | 0.0 – 0.4 | `0.03` | How fast the background moves. |
| `bg.scale` | Scale | 0.5 – 8.0 | `2.5` | Size of the shapes: higher = smaller, busier. |
| `bg.grain` | Film grain | 0.0 – 0.2 | `0.03` | Noise on top of the image. |
| `bg.vignette` | Vignette | 0.0 – 2.0 | `0.9` | How much the edges darken. |
| `bg.overlay` | Overlay | none, rain, snow, stars, fireflies, dust, embers, bubbles, petals, lightning, mist, scanlines, glitch, sparkles, heartbeat, rays, clouds, smoke, confetti, leaves, sand, shooting_stars, data, ripples | `"none"` | Animated layer on top: weather, particles, effects. |
| `bg.overlay_amount` | Overlay amount | 0.0 – 1.0 | `0.0` | Strength of the overlay (0 = invisible). |
| `bg.overlay2` | Second overlay | none, rain, snow, stars, fireflies, dust, embers, bubbles, petals, lightning, mist, scanlines, glitch, sparkles, heartbeat, rays, clouds, smoke, confetti, leaves, sand, shooting_stars, data, ripples | `"none"` | A second overlay, e.g. rain + lightning. |
| `bg.overlay2_amount` | Second amount | 0.0 – 1.0 | `0.0` | Strength of the second overlay. |
| `bg.image` | Image | image file | (none) | A picture (png, jpg, webp, svg) over the procedural background. `@bg res://… [s]` / `@bg none` in a scene. |
| `bg.image_opacity` | Image opacity | 0.0 – 1.0 | `1.0` | Lower it to let the procedural background and its overlays show through. |
| `bg.image_fit` | Image fit | cover, contain, stretch | `"cover"` | cover fills the screen (cropping), contain shows all of it, stretch distorts it. |

### Procedural music

| Key | Setting | Values | Default | What it does |
|---|---|---|---|---|
| `music.enabled` | Enabled | true / false | `true` | Turn the procedural music on or off. |
| `music.volume` | Volume | 0.0 – 1.0 | `0.6` | Volume of the procedural music. |
| `music.scale` | Scale | major, minor, dorian, phrygian, lydian, mixolydian, pentatonic, harmonic_minor | `"major"` | Musical scale: major = bright, minor/phrygian = dark, lydian = dreamy. |
| `music.root` | Key | 36.0 – 60.0 | `48` | Key (root note) of the music. |
| `music.octave` | Octave | -2.0 – 2.0 | `0` | Moves every instrument up or down by octaves. |
| `music.tempo` | Tempo | 40.0 – 160.0 | `72.0` | Beats per minute. |
| `music.progression` | Chords | auto, I-vi-IV-V, I-IV-V-I, I-vi-ii-V, I-V-vi-IV, vi-IV-I-V, I-iii-IV-V, I-vii-vi-V, I-IV-I-V, I-vi-IV-IV, IV-V-I-I | `"auto"` | Chord progression; auto picks one from the seed. |
| `music.density` | Density | 0.0 – 1.0 | `0.4` | How many notes the arpeggio plays. |
| `music.brightness` | Brightness | 0.0 – 1.0 | `0.5` | Tone: low = soft and muffled, high = bright. |
| `music.pad` | Pad | 0.0 – 1.0 | `0.6` | Volume of the sustained chords. |
| `music.pad_wave` | Pad sound | pad, sine, square, saw, bell, bass, organ, strings, epiano, pluck, glass, flute | `"pad"` | Instrument of the sustained chords. |
| `music.arp` | Arpeggio | 0.0 – 1.0 | `0.4` | Volume of the arpeggio (broken chords). |
| `music.arp_wave` | Arpeggio sound | pad, sine, square, saw, bell, bass, organ, strings, epiano, pluck, glass, flute | `"bell"` | Instrument of the arpeggio. |
| `music.arp_pattern` | Arpeggio pattern | random, up, down, updown, chord | `"random"` | Order of the arpeggio notes. |
| `music.bass` | Bass | 0.0 – 1.0 | `0.4` | Volume of the bass line. |
| `music.bass_wave` | Bass sound | pad, sine, square, saw, bell, bass, organ, strings, epiano, pluck, glass, flute | `"bass"` | Instrument of the bass line. |
| `music.melody` | Melody | 0.0 – 1.0 | `0.3` | Volume of the lead melody, built from a motif that answers and varies itself. |
| `music.melody_wave` | Melody sound | auto, pad, sine, square, saw, bell, bass, organ, strings, epiano, pluck, glass, flute | `"auto"` | Instrument of the melody; auto picks one from the seed. |
| `music.pulse` | Pulse (drums) | 0.0 – 1.0 | `0.0` | Soft kick and hi-hat. |
| `music.swing` | Swing | 0.0 – 0.5 | `0.0` | Shuffle feel: delays every other note. |
| `music.space` | Reverb | 0.0 – 1.0 | `0.6` | Room size and echo of the procedural music. |
| `music.variation` | Variation | 0.0 – 1.0 | `0.5` | How much the music changes over time: 0 = one steady loop, 1 = a song with sections, breakdowns, fills and new chords. |
| `music.seed` | Seed | 0.0 – 999.0 | `1` | Picks a different song (melody, chords, patterns) in the same style. |

### Background track

| Key | Setting | Values | Default | What it does |
|---|---|---|---|---|
| `track.file` | File | audio file or sound name | (none) | Background music file (ogg, mp3 or wav). Empty = no track. A scene using the same file as the previous one keeps it playing. |
| `track.volume` | Volume | 0.0 – 1.0 | `0.8` | Volume of the background track. |
| `track.loop` | Loop | true / false | `true` | Repeat the track when it ends. |
| `track.fade_in` | Fade in (s) | 0.0 – 10.0 | `2.0` | Seconds to fade in when the track starts. |
| `track.fade_out` | Fade out (s) | 0.0 – 10.0 | `2.0` | Seconds to fade out when the track stops or changes. |
| `track.start` | Start at (s) | 0.0 – 600.0 | `0.0` | Start playing from this many seconds in. |

### Ambience

| Key | Setting | Values | Default | What it does |
|---|---|---|---|---|
| `ambience.type` | Type | none, rain, wind, sea, fire, room, night, storm, city, underwater, forest, hum, crowd | `"none"` | Procedural ambience bed. |
| `ambience.volume` | Volume | 0.0 – 1.0 | `0.5` | Volume of this ambience layer. |

### Ambience (second layer)

| Key | Setting | Values | Default | What it does |
|---|---|---|---|---|
| `ambience2.type` | Type | none, rain, wind, sea, fire, room, night, storm, city, underwater, forest, hum, crowd | `"none"` | Procedural ambience bed. |
| `ambience2.volume` | Volume | 0.0 – 1.0 | `0.5` | Volume of this ambience layer. |

### Audio effects

| Key | Setting | Values | Default | What it does |
|---|---|---|---|---|
| `fx.lowpass` | Low-pass (Hz) | 200.0 – 20000.0 | `20000.0` | Cuts high frequencies: low values sound muffled, through a wall or under water. 20000 = off. |
| `fx.highpass` | High-pass (Hz) | 20.0 – 5000.0 | `20.0` | Cuts low frequencies: radio or telephone sound. 20 = off. |
| `fx.reverb` | Reverb | 0.0 – 1.0 | `0.0` | Room echo on music and ambience. 0 = off. |
| `fx.room` | Room size | 0.0 – 1.0 | `0.6` | Size of the reverb's room. |
| `fx.echo` | Echo | 0.0 – 1.0 | `0.0` | Repeating echo. 0 = off. |
| `fx.echo_time` | Echo time (s) | 0.05 – 1.5 | `0.3` | Time between echoes. |
| `fx.echo_feedback` | Echo feedback | 0.0 – 0.9 | `0.4` | How many times the echo repeats. |
| `fx.distortion` | Distortion | 0.0 – 1.0 | `0.0` | Gritty, overdriven sound. 0 = off. |
| `fx.chorus` | Chorus | 0.0 – 1.0 | `0.0` | Wobbly, doubled sound. 0 = off. |
| `fx.phaser` | Phaser | 0.0 – 1.0 | `0.0` | Sweeping, swirling sound. 0 = off. |
| `fx.pitch` | Pitch | 0.5 – 2.0 | `1.0` | Pitch shift: below 1 deeper and slower-feeling, above 1 higher. 1 = off. |
| `fx.volume` | Volume | 0.0 – 1.5 | `1.0` | Overall volume after the effects. |
| `fx.sfx` | Affect sound effects | true / false | `false` | Also apply the effects to sound effects and typing sounds. |

Colours are written `"#rrggbb"` in JSON and text. `music.root` is a MIDI note (48 = C3; the
editor shows the note name).

---

## 8. Performance and the web

- Everything runs in real time on one CPU thread: procedural music is about 5–11 % of one
  desktop core (busy moods with drums and many voices cost most; browsers are slower), each
  ambience layer about 1–2 %, effects only when on. Lower *Density* or *Variation*, or turn
  the music off for a scene, on very slow devices. Built-in sounds are rendered
  once on a background thread when a story that uses them starts.
- On the web all audio is played as a stream (Godot's "Sample" playback can't do generated
  sound or effects). Browsers only start audio after the first click or key, which the title
  screen provides.
- Mobile browsers vary: keep the number of simultaneous effects modest, and test on a phone.

## 9. Using the audio in your own UI

If you don't use the ready-made player, `TramaAudioDirector` plays an atmosphere for you:

```gdscript
var audio := TramaAudioDirector.new()
add_child(audio)
runner.mood_changed.connect(func(mood, overrides):
    audio.apply(TramaMoods.get_preset(mood, overrides), runner.fade))
runner.command.connect(func(name, arg):
    if name == "sfx":
        var w := arg.split(" ", false)
        audio.play_sfx(w[0], w[1].to_float() if w.size() > 1 else 1.0))
TramaAudioDirector.set_volumes(music, ambience, sfx)
```

`TramaMoods.get_preset(mood, overrides)` returns the fully resolved settings as a
dictionary of sections (`preset.fx.reverb`), and `TramaBackground.apply(preset.bg)` draws the
background.
