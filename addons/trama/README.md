# Trama: visual novel toolkit for Godot 4.7

Text-based branching stories built visually, with procedural atmosphere.
No code needed: write, wire, test and ship from one editor tab.

## Quick start
1. Copy `addons/trama` into your project and enable **Trama** in *Project Settings → Plugins*.
2. Open the **Trama** tab at the top of the editor (next to 2D / 3D / Script).
3. Build the story graph, **Save** it as `.json`, press **Play** (or preview it in the side panel).
4. To ship: a scene with a `TramaPlayer` node (or `addons/trama/runtime/trama_player.tscn`),
   set **Story Path**, make it the main scene. **Story ▸ Export Web Build** makes a browser build.

**This project's main scene is a story library** (`library.tscn`): every story in the
`stories/` folder gets a card; pick one to play it. The two demo stories are in Italian,
written in the text format, and use the whole atmosphere system: *Il Bilocale Maltese*
(noir comedy) and *L'Ultima Riga* (a dream story with nine endings). The `.txt` files next
to them are their text-format sources. To play a single story directly, open it in the
**Trama** tab and press **Play**.

## Nodes
| Node | What it does | Outputs |
|---|---|---|
| **Start** | Story title | 1 |
| **Scene** | Lines shown one at a time, with an atmosphere: a mood plus any per-scene overrides | 1 |
| **Choice** | Player picks an option; options can have conditions; optional time limit | 1 per option |
| **Branch** | Silent if/else on a condition | true / false |
| **Set Variables** | Silently changes variables (`gold += 5; met = true`) | 1 |
| **Jump** | Continue at a node in this or another story file | – |
| **Call** | Run a node/file until a **Return**, then continue | 1 |
| **Return** | Go back to the node after the last Call | – |
| **Ending** | Ending title + epilogue. Have as many as you like | – |

## Writing scenes
```
K: a declared character speaks (id or name)
Old Keeper: any "Name:" of up to 3 words is a speaker
Narration is any other line.
> Forced narration: use ">" when a line contains a colon
# comment
You have {gold} coins and {gold * 2} dreams.     ← any expression in {}
[if gold > 5] K: Rich, are we?                   ← a line only when its condition holds
[elif gold > 0] K: Not much, but something.      ← the rest of the chain
[else] K: Nothing at all.
[if seen("cellar")] @sfx door                     ← commands can have conditions too
You came back {visits("hub")} times, {pick(gold == 1, "one coin", "some coins")}.
```
Problems flags narration that would be read as a speaker ("Lo cancellai. Scrissi: …").
BBCode works: `[b]bold[/b]`, `[i]italic[/i]`, `[color=#f88]red[/color]`, `[wave]…[/wave]`.

Commands (one per line):
`@set gold += 1` · `@wait 1.5` · `@shake 12` · `@flash #ff0000` ·
`@fade out 1` / `@fade in 1` · `@chapter Chapter Two` · `@clear`

Pictures (optional: everything works without them):
`@bg res://art/street.png 2` puts a picture over the procedural background (`@bg none` takes
it away; it's the `bg.image` atmosphere setting, so moods and scene overrides can set it too).
`@show Anna happy left` / `@show Anna right` / `@hide Anna` / `@hide` show characters'
portraits (declared per character in the **Characters** tab, one picture per expression;
`portrait Anna happy = res://art/anna_happy.png` in text). The one speaking stays bright,
the others step back. Saves keep the stage; the editor's previews draw it.

Atmosphere and sound commands (see [docs/ATMOSPHERE.md](docs/ATMOSPHERE.md)):
`@mood storm 3` · `@sfx thunder 0.8` · `@track res://music/theme.ogg 2` · `@track stop 3` ·
`@music off` · `@music tempo 120` · `@ambience rain 0.6` · `@ambience2 city 0.2` ·
`@fx telephone` · `@fx lowpass 800 2` · `@fx reset` · `@tweak bg.overlay snow`

Conditions use Godot's `Expression`: `gold >= 10 and not met_anna`, `name == "Ada"`.
Variables are declared (typed, with defaults) in the **Variables** tab; typos are flagged.
Functions: `seen("node")` (the player has reached that node), `visits("node")` (how many
times, the node being played included; another file's node is `"res://x.json:node"`) and
`pick(cond, a, b)`, the inline if/else (Godot's own `a if cond else b` always returns `a`,
so Trama refuses it). Choice options marked **1×** (`[once]` in text) disappear after the
player picks them: hubs need no "visited" variables.

## The editor
- **Own window:** the **Window** button (right end of Trama's toolbar) moves the whole
  editor (graph, side panel, toolbar) into a separate window with nothing else of Godot:
  put it on a second monitor or full screen. Godot's shortcuts (Ctrl+S, Ctrl+Z, F5…) keep
  working from it. **Dock** or closing the window brings it back to the Trama tab. The
  window remembers its size and position, and reopens by itself next time.
- **Adding nodes:** press **Tab** or right-click on the canvas (or **Add** in the toolbar)
  for a palette of node kinds, each with a line on what it does; type to filter, Enter to
  add. Drop a connection on empty space and the new node comes already connected (from an
  output, or into an input). Ctrl+C/X/V/D, Delete, Ctrl+Z/Y (undo/redo), Ctrl+F search.
- **Nodes at a glance:** each scene shows a strip in its mood's colours, the first lines as
  the player reads them (speakers in their colour, no commands) and its size (lines, words,
  cues). Choice options carry their condition as a small purple field (**if…** adds one).
  Problems are written inside the node, in red. **▶** in a node's title bar plays the
  story from there.
- **Script view:** the **Script** button (or double-clicking a node) opens the whole story
  as text beside the graph, in the [text format](docs/TEXT_FORMAT.md), with colouring and
  autocomplete (commands, moods, variables, characters, node types). Writing updates the
  graph after a short pause, as one undoable step; changes made on the graph rewrite the
  text; moving the caret into a node selects it on the canvas. Line ids (translations)
  are kept for you.
- **Mood gallery:** every mood button opens a gallery of animated thumbnails, grouped
  (Feelings, Mind, Wonder, Action & fun, Places, then your own), with a search ("sea",
  "memories", "fight"…). With **Listen** on, resting the mouse on a mood plays it.
- **Chapters:** select nodes, then Add ▸ **Chapter**: a named, coloured frame around them.
  Double-click its title (or tick *Folded*) to fold it down to a single bar; its nodes and
  links are hidden until you open it again. Chapters are listed in the Node tab when nothing
  is selected (click one to go there), show in the minimap, and are written in the text
  format as `chapter: "Name"`.
- **Side panel, four areas:**
  - **Node:** the selected node. For a scene: its text, with colouring and autocomplete,
    word count, and its **Atmosphere**: start from a mood (or keep the previous scene's),
    override any setting (marked • with a ↺ reset), set the transition time, preview it
    with sound, and save it as a new mood. With nothing selected: an overview of the story,
    its chapters and the shortcuts.
  - **Story:** details (title, language, library cover and description, a shortcut to the
    credits), **Variables** (typed, with default values and how often each is used) and
    **Characters** (display name, colour and typing-sound pitch for each speaker).
  - **Atmosphere:** **Moods** (edit every setting of a mood, in sections, with a live
    preview and sound; built-in moods can be changed and reset, new ones start from any
    existing one) and **Sounds** (preview the 25 built-in sound effects and name your own
    audio files for `@sfx` and `@track`).
  - **Test:** **Preview** plays the story inside the editor (unsaved changes included),
    with a variable watch and start values; with **Live** on, editing the story replays the
    current scene with the same variables. **Problems** is the live validation (click to
    jump; the count shows on the tab). **Routes** tries every path and reports endings with
    their shortest route, unreachable endings, softlocks, options that never appear and
    unvisited nodes. Selecting a node brings the Node area forward, except while testing.
- **Story menu:**
  - **Save As…**, **Story Details** (opens the Story area), **Credits…** (the Start node).
  - **Import From Text / Export As Text:** the screenplay format.
  - **Export Translations (CSV):** see Localization below.
  - **Export Web Build.**

## Atmosphere: moods, music, tracks, ambience, effects and sounds
Each scene has an atmosphere that changes smoothly from scene to scene. Full guide:
**[docs/ATMOSPHERE.md](docs/ATMOSPHERE.md)**.

- **Background (25 styles).** Every built-in mood uses one of ten raymarched 3D scenes with
  ambient occlusion and volumetric lighting (the sun scatters through the fog and casts real
  light shafts between the shapes): peaks (mountains), monoliths (stone pillars), dunes
  (sand), sea (ocean with sky reflection and foam), metropolis (a skyline of lit towers),
  crystals (glowing shards), cloudscape (fully volumetric clouds), reef (a sea floor with
  caustics and light shafts) and grid (a neon plane running to a horizon sun). The forest,
  campfire and horror moods use **woods**, a real-3D grove: code-generated low-poly tree
  meshes scattered procedurally and rendered with a camera, a directional light and Godot's
  own ambient occlusion and depth fog (see `runtime/trama_woods3d.gd`). Fifteen flat 2D styles are also available to pick by hand:
  fog, gradient, geometric, waves, aurora, bokeh, plasma, cells (stained glass), tunnel, ink
  (watercolour), hills, city, sky, nebula and forest (layered trees).
  **Overlays (23), two slots that stack** (e.g. rain + lightning): rain, snow, stars,
  fireflies, dust, embers, bubbles, petals, lightning, mist, scanlines, glitch, sparkles,
  heartbeat, rays (light shafts), clouds, smoke, confetti, leaves, sand, shooting_stars,
  data (falling code), ripples.
- **Procedural music:** a small generated song, not a loop: sections with their own chords,
  bass and drum patterns, fills, breakdowns and a melody that develops a motif. Key, scale,
  octave, tempo, chord progression, density, brightness, variation, pad / arpeggio / bass /
  melody with 12 synthesized instruments (detuned pads and strings, FM electric piano, bell
  and glass, plucked string, breathy flute…), arpeggio patterns, drums, swing, reverb and
  echo, seed. Can be turned off per mood, per scene or with `@music off`.
- **Background track:** your own ogg/mp3/wav, with volume, loop, fade in/out and start
  position. The same track continues across scenes; a new one crossfades.
- **Ambience, two layers:** rain, wind, sea, fire, room, night, storm (with thunder), city,
  underwater, forest (leaves and birds), hum (machines, spaceships), crowd (people talking).
- **Audio effects**, like the video ones: low-pass, high-pass, reverb, echo, distortion,
  chorus, phaser, pitch, volume, with 11 presets (muffle, underwater, radio, telephone,
  dream, echo, cave, distant, slowmo, chipmunk, nightmare). Changes glide smoothly.
- **Sound effects:** 25 built-in generated sounds (thunder, door, phone, meow, purr, glass,
  heartbeat, stingers, …) or your own files, with `@sfx`.

**Built-in moods (31):** calm, joyful, sad, romantic, tense, dark, horror, dream, delirium,
nostalgia, mystery, eerie, magic, sacred, space, heroic, battle, whimsical, festive,
underwater, storm, winter, desert, forest, campfire, journey, dawn, noir, cyber, retro,
sterile. Each covers a different kind of scene; the table in the atmosphere guide says
which one is for what.
Project changes, new moods and sound names are saved in `res://trama_moods.json`.
No audio or image files are needed: everything except your own tracks and pictures is
generated in real time. On phones and in browsers the background is drawn at 75% resolution
and 30 fps (`background_quality` on the TramaPlayer node: Auto, Full, Balanced, Low). The
raymarched 3D styles (peaks, monoliths, dunes, sea, metropolis, crystals, cloudscape, woods,
reef, grid) are rendered into an off-screen buffer at 1.5× the chosen resolution and
downsampled, which antialiases their edges (supersampling); lower the TramaPlayer's
`background_quality` on weak devices. The generated music and ambience render in chunks with
a longer buffer there, so a slow frame doesn't make them crackle.

## Title screen and credits
- **Title screen atmosphere:** select the **Start** node and pick a mood (plus any setting)
  in its *Title screen atmosphere* panel, like a scene. Default: calm.
- **Credits:** written once, on the Start node (or **Story ▸ Credits…**): `# Big title`,
  `## Section`, `Role: Name` (two columns), plain lines. After an ending the player gets a
  **Credits** button that rolls them; the title screen has one too.
- **A different look for every ending:** each **Ending** node has its own atmosphere
  (*Ending & credits atmosphere*: mood, settings, transition), used by its ending screen and
  its credits; "keep the last scene's" by default. Untick *Roll the credits after this
  ending* for endings (dead ends, say) that shouldn't show them.

## Story library (several stories in one game)
`TramaLibrary` is a ready-made main menu for a game with more than one story: a digital
shelf of interactive stories. It is neutral on purpose: it doesn't use the stories' moods,
so it fits any game.

1. Put the stories in a folder, e.g. `res://stories/` (sub-folders are scanned too).
2. Add a `Control` scene with `runtime/trama_library.gd` (or copy `library.tscn`), set
   **Stories Folder**, make it the main scene.

Each story gets a card with its cover, title, language, number of endings, estimated length,
description, endings discovered and a *New* / *In progress* / *Completed* badge. Picking it
opens the story in a `TramaPlayer`, whose **Library** button (title screen, pause menu,
ending screen) comes back to the shelf. A **Continue reading** banner at the top reopens the
last story in progress exactly where the player left it.

- **Responsive:** a grid on wide screens (up to **Max Columns**), a one-column list on
  phones (below **List Breakpoint**), safe areas (notches) respected; the whole page
  scrolls. **Touch:** drag anywhere to scroll, a tap opens a story only if the finger didn't
  move. Mouse wheel, keyboard and gamepad (the focused card is scrolled into view) work too.
- Cards fade in and grow slightly on hover/focus (**Animations** off to disable).

- **Covers:** **Story ▸ Library Cover Image…** in the editor, or `cover: res://…` in the text
  format (about 3:2). Stories without one get a generated typographic cover whose colour
  comes from the title.
- **Descriptions:** **Story ▸ Library Description…**, or `description:` in the text format.
- **Look:** it follows your project's Theme (fonts, label and button colours), plus
  **Background Color / Image**, **Accent Color** (focus, badges, progress), **Card Color**
  and the generated covers' saturation and brightness. For full control, add a
  `LibraryCard` type to the Theme with `normal` / `hover` / `pressed` / `focus` styleboxes.
- **Music:** an optional audio file of your own (**Music**), paused while a story plays.
- Chapter files (reached by another story's Jump or Call node) are not listed on their own.
- Each story keeps its own autosave, save slots and endings, so players can have several
  stories in progress.
- **Player Scene:** open stories with your own `TramaPlayer` settings (theme, text speed…).

## Text format
Full guide, with every node type, workflows and troubleshooting: **[docs/TEXT_FORMAT.md](docs/TEXT_FORMAT.md)**.
```
title: My Story
var coins: int = 1
char K = "Old Keeper" #ffcc66 blip 60

=== start | start
-> hello

=== hello | scene | mood: joyful | "Scene title"
K: Hello! You have {coins} coins.
-> pick

=== pick | choice | "Well?" | timeout: 5 -> 2
* Spend one [if coins > 0] -> spend
* Leave -> bye

=== spend | set
coins -= 1
-> bye

=== bye | end | "Goodbye"
Epilogue text.
```
Other headers: `=== x | branch: cond` (then `true -> a` / `false -> b`),
`=== x | jump: res://file.json @ node`, `=== x | call: …` (then `-> next`), `=== x | return`.
Exports add `#id:` tags and `at: x,y` positions so a round trip keeps everything; new
nodes without a position are laid out automatically.

## Localization
Every line and option has a stable id. **Story ▸ Export Translations** writes
`<story>_translations.csv` (keys, source language, one column per target language) and
registers it in Project Settings. Re-exporting keeps existing translations and marks edited
lines as `changed` in the `_status` column. Players choose the language in Settings.

## Player features
Title screen (Continue / New / Load / Settings / Credits) with its own atmosphere (the
Start node's mood), rolling credits after the endings, typewriter text with character colours and
voice blips, rewind (wheel up / Backspace), history (H), auto (A), skip read text (Ctrl),
6 save slots + quick save (F5/F9) + autosave, settings (text speed/size, volumes, high-contrast
box, read aloud via text-to-speech, fullscreen, language), timed choices, ending screen and
"endings discovered" counter. Esc / gamepad B opens the menu. Set `custom_theme` on the
TramaPlayer node for your own fonts and button styles.

**Responsive layout:** the player adapts to any screen, from phones (portrait or landscape) to
ultrawide monitors. It sets the window to a base resolution of 720 px on the short side
(520 on phones, so text is bigger), lets the extra space go to the longer side, and re-lays
out on every resize. Choices wrap and scroll when they don't fit, menus scroll, settings and
save slots switch to one column on narrow screens, the quick menu spans the bottom on phones,
and phone notches are avoided. Set **Responsive** off on the TramaPlayer node if your project
manages the window itself; **Device Class** forces the phone layout for previewing on desktop.
The interface follows the story's language (English and Italian built in; add more in the
`UI` table of `trama_player.gd` or override single strings with `ui_strings`).

## Tests
`res://tests` holds headless tests: the scripting, the text format (round trips of every
story in `res://stories`), the runner, the route explorer (every ending reachable, no
softlocks) and the editor previews. Run them with
`godot --headless --path . -s res://tests/run_tests.gd` (after one `--import` on a fresh
checkout). `.github/workflows/tests.yml` runs them on every push and pull request, and the
web deploy runs them before publishing.

## Publishing on the web
`.github/workflows/deploy-web.yml` builds the game with Godot and publishes it on
**GitHub Pages** on every push to `master`/`main` (or by hand from the Actions tab).
1. Push the project to a GitHub repository.
2. On GitHub: **Settings ▸ Pages ▸ Source: GitHub Actions**.
3. Push. The game appears at `https://<user>.github.io/<repo>/` after a few minutes.

The workflow uses Godot 4.7.2 (change `GODOT_VERSION` to match your editor), caches the export
templates after the first run, and exports a **single-threaded** web build, which runs on
GitHub Pages and itch.io without special server headers. The game that opens is the project's
main scene. Trama's generated music and ambience are played in "Stream" mode, which the web
export needs for generated audio and reverb, so the procedural soundtrack works in the browser
too.

## Architecture
- `core/trama_story.gd`: graph model (format v2), stable ids, JSON, validation
- `core/trama_script.gd`: conditions, assignments, `{interpolation}`, typo checks
- `core/trama_moods.gd`: the atmosphere schema (every setting with range and help), mood
  presets, project moods and sound names, effect presets, validation
- `core/trama_text_format.gd`, `core/trama_i18n.gd`: text round trip, translation CSV
- `runtime/trama_runner.gd`: UI-free story engine (signals + `advance()` / `choose()`)
- `runtime/trama_explorer.gd`: exhaustive route explorer
- `runtime/trama_player.gd`: the ready-made front-end; its menus (pause, slots, settings,
  history) are in `runtime/player/trama_player_menus.gd`, the rolling credits in
  `runtime/player/trama_player_credits.gd`
- `runtime/trama_layout.gd`: the player's responsive layout as numbers, shared with the
  editor's screen previews so they always match the game
- `runtime/trama_saves.gd`: autosaves, slots, endings, read lines and settings in `user://`
  (atomic writes; saves carry a version and older ones still load)
- `runtime/trama_library.gd`: the story library (shelf of stories, main menu)
- `runtime/trama_background.gd` + `mood_background.gdshader`: procedural backgrounds
- `runtime/audio/`: `TramaAudioDirector` (plays an atmosphere: music, tracks, ambience,
  effects bus), the music/ambience synthesizers, `TramaSfx` and `TramaSoundLibrary`
  (generated sound effects). Real time, about 5–11% of one CPU core for the music
- `editor/`: the main-screen editor and its side panels; `trama_screen_preview.gd` draws the
  nodes' game-screen previews
- `res://tests`: headless tests (see Tests)
