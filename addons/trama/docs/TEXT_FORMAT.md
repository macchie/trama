# Trama text format

Trama stories are stored as JSON graphs, but you can also write and edit them as **plain
text**: a screenplay-like format you can type in any text editor, keep under version
control, or send to a co-writer who doesn't use Godot.

- **Story ▸ Import From Text…** reads a `.txt` file and turns it into the node graph.
- **Story ▸ Export As Text…** writes the current graph as a `.txt` file.
- **Script** (toolbar), or double-clicking a node, opens the same text **beside the graph**,
  live: what you type reaches the graph after a short pause, graph changes rewrite the text.
  It leaves out the `#id:` tags and `at:` positions (Trama keeps them for you).

Exporting and importing again gives back the same story: nodes, links, positions, chapters,
variables, characters, moods, timed choices and the ids that keep translations working.

---

## Contents
1. [A complete example](#1-a-complete-example)
2. [The story header](#2-the-story-header)
3. [Nodes](#3-nodes)
4. [Node reference](#4-node-reference)
5. [Optional header fields](#5-optional-header-fields)
6. [Line and option ids (`#id:`)](#6-line-and-option-ids-id)
7. [Workflows](#7-workflows)
8. [What import does exactly](#8-what-import-does-exactly)
9. [Warnings and how to fix them](#9-warnings-and-how-to-fix-them)
10. [Gotchas](#10-gotchas)
11. [Using it from code](#11-using-it-from-code)
12. [Cheat sheet](#12-cheat-sheet)

---

## 1. A complete example

```
title: The Lighthouse
locale: en
var oil: int = 1
var has_key: bool = false
char K = "Old Keeper" #ffcc66 blip 60

=== start | start
-> arrival

=== arrival | scene | mood: mystery | "Gull Rock, dusk"
The ferry leaves you on the rocks. The lighthouse is dark.
K: You're the replacement? Took them long enough.
K: We have {oil} can of oil. We need three.
-> what_now

=== what_now | choice | "The tide is rising. What do you do?"
* Ask about the cellar [if not has_key] -> ask
* Climb to the lamp -> check_oil

=== ask | scene
K: The key? Behind the stove. There's oil down in the cellar.
@set has_key = true
@set oil += 2
You come back up with two more cans.
-> what_now

=== check_oil | branch: oil >= 3
true -> good_end
false -> dark_end

=== good_end | end | "The Light Holds"
The lamp roars to life. Far out at sea, a horn answers.

=== dark_end | end | "Darkness"
The flame sputters and dies.
```

Save this as `lighthouse.txt` anywhere in your project, open the Trama tab, choose
**Story ▸ Import From Text…** and pick the file. You get the connected nodes laid out
automatically (seven, counting the start), two variables and one character. Press **Play** or use the **Preview** tab.

A file has two parts:

1. **The story header** (everything before the first `===` line): title, language,
   variables, characters.
2. **Nodes**: each starts with a `=== id | type …` line, followed by its body.

---

## 2. The story header

All header lines are optional. Blank lines and lines starting with `//` are ignored.

| Line | Meaning | Example |
|---|---|---|
| `title: …` | Story title (shown on the title screen) | `title: Night Train` |
| `locale: …` | Language the story is written in (see Localization in the README) | `locale: it` |
| `description: …` | Short blurb for the story's card in a story library (`TramaLibrary`) | `description: A lighthouse, a storm, one night.` |
| `cover: …` | Cover image for the story's card in a story library (res:// path, about 3:2) | `cover: res://covers/lighthouse.png` |
| `var name: type = value` | Declares a variable with its type and starting value | `var gold: int = 10` |
| `var name = value` | Same, with the type worked out from the value | `var met_anna = false` |
| `char id = "Name" #rrggbb blip N` | Declares a character | `char K = "Old Keeper" #ffcc66 blip 60` |
| `portrait id [expression] = path` | A picture of a character, for `@show` (after its `char` line; no expression = `default`) | `portrait K tired = res://art/keeper_tired.png` |

**Variable types:** `bool` (`true`/`false`), `int` (`3`), `float` (`2.5`), `string`
(`"Ada"`, with quotes).

**Characters:**
- `id` is what you type before the colon in scene lines (`K: Hello`).
- `"Name"` is what the player sees.
- `#rrggbb` is the name colour.
- `blip N` is the typing-sound pitch as a MIDI note (60 = middle C, 0 = silent).

The colour and `blip` are optional; the defaults are white and 64.

```
char K = "Old Keeper" #ffcc66 blip 60
char W = "Woman in Grey" #c9a7ff
char Narrator = "Narrator" #ffffff blip 0
```

---

## 3. Nodes

Every node starts with a **header line**:

```
=== <id> | <type> | <field> | <field> …
```

- **id:** the node's name. Use letters, digits and `_` (`arrival`, `scene_3`, `end_good`).
  Ids must be unique within the file; links and jumps refer to them.
- **type:** one of `start`, `scene`, `choice`, `branch`, `set`, `jump`, `call`, `return`, `end`.
  Some types take an argument after a colon: `branch: oil >= 3`, `jump: res://ch2.json`.
- **fields** (optional, any order): a title in quotes, `mood:`, `transition:`, `timeout:`, `tweak:`, `at:`
  (see [§5](#5-optional-header-fields)).

Fields are separated by `|`. A `|` inside a "quoted title" or inside `{…}` doesn't count.

The **body** is every line after the header until the next `===` line. For most node types,
the **last** line of the body is the link to the next node:

```
-> next_node_id
```

A missing `->` line (or a bare `->`) means "no next node". For a scene, the story then ends
with a plain "The End" screen. **Check** and the Problems tab warn you about this.

---

## 4. Node reference

### `start`: where the story begins
```
=== start | start
-> first_scene
```
Exactly one per file. If your file has none, import creates one (and tells you), but its
link will be empty. The story `title:` from the header is stored on this node.

`mood:`, `tweak:` and `transition:` on the start node set the **title screen's** atmosphere
(calm when there is none):
```
=== start | start | mood: noir | tweak: {"bg.overlay": "rain", "bg.overlay_amount": 0.5}
-> first_scene
```

### `scene`: text shown line by line
```
=== cellar | scene | mood: dark | "The cellar"
The lock gives with a groan.
K: Careful on the stairs.
> Note: forced narration starts with ">" so the colon isn't read as a speaker
# a comment the player never sees
@set oil += 2
@wait 1.5
You found {oil} cans of oil.
-> what_now
```
The body is written exactly like the scene text in the editor's side panel:

| Line | Meaning |
|---|---|
| `Name: text` | A character speaks (a declared character id/name, or any name of up to 3 words) |
| `plain text` | Narration |
| `> text` | Forced narration (use when the line contains a colon) |
| `# …` | Comment, ignored |
| `@set …`, `@wait 1.5`, `@shake 12`, `@flash #fff`, `@fade out 1`, `@fade in 1`, `@chapter Title`, `@clear` | Commands |
| `@mood name`, `@tweak key value`, `@sfx name`, `@track file`, `@music …`, `@ambience …`, `@ambience2 …`, `@fx …` | Atmosphere and sound commands, see [ATMOSPHERE.md](ATMOSPHERE.md#4-commands) |
| `@bg res://pic.png [s]` / `@bg none` | A picture over the background (the `bg.image` setting) |
| `@show who [expression] [left\|center\|right]` / `@hide who` / `@hide` | Characters' portraits on screen (a new expression keeps the place) |
| `{expression}` | Replaced by its value: `{gold}`, `{gold * 2}`, `{name}`, `{pick(gold == 1, "coin", "coins")}` |
| `[if cond] line` | The line (text or `@command`) only when `cond` holds |
| `[elif cond] line` / `[else] line` | The rest of the chain started by the last `[if]` in the scene: the first line whose condition holds is shown, the others are skipped |
| `[b]…[/b]`, `[i]…[/i]`, `[color=#f88]…[/color]` | BBCode formatting |

Leading spaces are removed, so you can indent freely. Blank lines inside a scene are kept,
and the player skips them.

Header fields: a title in quotes (shown briefly on screen when the scene starts), `mood:`,
`transition:`, `tweak:`. Without `mood:` the scene keeps the previous scene's atmosphere
(adding its `tweak:` on top, if any).

### `choice`: the player picks one option
```
=== what_now | choice | "What do you do?" | timeout: 8 -> 2
* Ask about the cellar [if not has_key] -> ask
* Climb to the lamp -> check_oil
* Wait for dawn [if oil == 0 and turns > 3] -> dawn
```
- One option per line, starting with `*`.
- `[if condition]` (optional) hides the option unless the condition is true.
- `[once]` (optional, before the arrow) hides the option after the player has picked it, e.g.
  `* Visit the bar [once] -> bar` in a hub. Saves remember it.
- `-> target` is where the option leads. It must be the last thing on the line, apart from
  an optional `#id:` tag (an empty target is allowed but flagged by Check).
- Option text may contain `->`; only the **last** arrow counts as the link.
- The quoted field is the question shown above the options.
- `timeout: 8 -> 2` gives the player 8 seconds; when time runs out, option **2** (counting
  from 1) is picked. If that option is hidden by its condition, the first visible one is
  used.

A hub without bookkeeping variables:
```
=== hub | choice | "Saturday night"
* The bar [once] -> bar
* Grandpa [if not seen("grandpa")] -> grandpa
* Go home [if visits("hub") >= 3] -> home
```

Choices don't use a final `-> next` line; each option has its own link. Comments aren't
allowed in a choice body, and any line that isn't an option is reported as a warning.

### `branch`: silent if/else
```
=== check_oil | branch: oil >= 3 and has_key
true -> good_end
false -> dark_end
```
The condition goes after `branch:`. The body has a `true ->` line and a `false ->` line, in
any order.

### `set`: change variables silently
```
=== reward | set
gold += 10
met_anna = true
name = "Ada"
-> next_scene
```
One assignment per line (or several separated by `;`). Operators: `=`, `+=`, `-=`, `*=`, `/=`.
Variables must be declared in the header (`var …`), otherwise Check reports an unknown
variable.

### `jump`: continue somewhere else, no return
```
=== to_chapter_2 | jump: res://story/chapter2.json
=== to_cellar | jump: res://story/chapter2.json @ cellar
=== back_to_hub | jump: @ hub
```
- `jump: path` continues at the start of another story file.
- `jump: path @ node` continues at a specific node in that file.
- `jump: @ node` (no path) continues at a node of **this** file, handy instead of a long
  link across the canvas.

A jump has no body.

### `call` and `return`: run a chapter, then come back
```
=== letters | call: res://stories/chapter_two.json
-> what_now
```
The called file (or node, with `@ node`) plays until it reaches a `return` node; then the
story continues at the `-> next` line of the call. In the called file:
```
=== done | return
```
Variables are shared across files. Calls can be nested.

### `end`: an ending
```
=== good_end | end | "The Light Holds"
The lamp roars to life.
Far out at sea, a ship's horn answers.
```
The quoted field is the ending's title; the body (all lines, joined) is the epilogue shown
on the ending screen. Have as many endings as you like.

`mood:`, `tweak:` and `transition:` set the atmosphere of this ending's screen **and of its
credits** (without them the last scene's atmosphere stays). `credits: off` skips the credits
for this ending:
```
=== bad_end | end | "Lost at Sea" | mood: sad | transition: 4 | credits: off
The light goes out.
```

### `credits`: the story's credits, written once
```
=== credits
# The Last Light
A story in four endings

## Story
Writing: Ada Rossi
Music: generated by Trama

Thanks for playing.
```
Put it anywhere (usually at the end). Everything until the next `===` is the credits, line
by line: `# Big title`, `## Section` (small capitals), `Role: Name` (two columns), plain
text, or an empty line for space. After an ending, the player's **Credits** button rolls
them over that ending's atmosphere, so the credits are written once and every ending can
look and sound different. The title screen gets a **Credits** button too.

---

## 5. Optional header fields

| Field | Used on | Meaning | Example |
|---|---|---|---|
| `"text"` | scene, choice, end, start | Scene title / choice question / ending title / story title | `"Gull Rock, dusk"` |
| `mood: name` | scene, start, end | Mood to switch to (`calm`, `tense`, `storm`, or one of your own) | `mood: noir` |
| `timeout: S -> N` | choice | Time limit in seconds and the option picked when it runs out (1-based) | `timeout: 6 -> 2` |
| `transition: S` | scene, start, end | Seconds to change into this scene's atmosphere (`0` = cut; default about 1.5) | `transition: 3` |
| `tweak: {json}` | scene, start, end | Atmosphere overrides for this node only (any setting of the Atmosphere ▸ Moods tab) | `tweak: {"bg.overlay": "rain", "fx.reverb": 0.4}` |
| `credits: off` | end | Don't roll the credits after this ending | `credits: off` |
| `chapter: "Name"` | any | The chapter (named frame on the canvas) the node belongs to; nodes with the same name are grouped, chapters appear in the order they are first named | `chapter: "Act One"` |
| `at: x,y` | any | Position on the canvas | `at: 340,200` |

Quoted text uses JSON-style escaping: `\"` for a quote inside the title, `\n` for a new line.

`tweak:` keys are `section.setting`, for example `bg.speed`, `bg.overlay`, `music.tempo`,
`music.enabled`, `track.file`, `ambience2.type`, `fx.lowpass`. The full list, with ranges, is
in [ATMOSPHERE.md](ATMOSPHERE.md#7-every-setting). Colours are written as `"#rrggbb"`. The easiest way to get a valid tweak is to make it in the editor's scene panel
and **Export As Text**.

---

## 6. Line and option ids (`#id:`)

When you export, Trama adds a short tag to the end of every text line and option:

```
K: You're the replacement?  #id:bggaz2
* Ask about the cellar [if not has_key] -> ask  #id:o4k1xq
```

These ids are what translations, "already read" tracking (Skip) and save games use to
recognise a line. **They are optional**: lines without a tag get a fresh id on import.

- **Keep the tag** when you fix a typo or rewrite a line: translators see it as "changed"
  rather than a brand-new line, and players' read-tracking stays.
- **Copying a line?** Delete the tag on the copy (duplicates are detected and re-numbered
  anyway, but it's clearer).
- **Writing new text?** Don't invent tags; just leave them off.
- **Don't need translations?** Export, delete all tags, and nothing breaks.

Commands (`@…`), comments and blank lines never get tags.

---

## 7. Workflows

### Write a whole story in a text editor, then import it
1. Create `my_story.txt` in your project (any editor: VS Code, Kate, gedit, Notepad…).
2. Write the header and nodes. Leave out `#id:` tags and `at:` positions.
3. In the Trama tab: **New** (or open the story to replace), then **Story ▸ Import From Text…**.
4. Read the warnings, if any (see [§9](#9-warnings-and-how-to-fix-them)), and check the
   **Problems** tab. Nodes are laid out automatically, in columns by distance from the start.
5. **Save** to create the `.json` story file the game uses.

### Edit an existing story as text and bring the changes back
1. Open the story in Trama, **Story ▸ Export As Text…** (it suggests `<story>.txt` next to it).
2. Edit the text: rewrite lines, add nodes, reorder options, rename… Keep the `#id:` tags on
   lines you only modify.
3. **Story ▸ Import From Text…** with the same file. The graph is replaced by the text's
   version; nodes keep their positions, and new nodes are placed to the right of the
   existing ones.
4. Not happy? **Ctrl+Z** undoes the whole import in one step.
5. **Save.**

### Work with a co-writer who doesn't use Godot
Export, send the `.txt`, get it back, import. The `#id:` tags and `at:` fields can be left
alone. Tell your co-writer they're bookkeeping, or strip `at:` fields if you prefer a fresh
automatic layout.

### Keep stories readable in git
Commit the `.txt` next to the `.json` (export before each commit). Diffs of the text file read
like a script, which makes reviews easy. The `.json` remains the file the game loads.

### Big projects with several files
Write one `.txt` per chapter, import each into its own story file, and connect them with
`jump:` / `call:` / `return` (paths are the `.json` files, e.g. `res://story/ch2.json`).

---

## 8. What import does exactly

- **It replaces the open story completely** with what the text describes. Nodes that aren't
  in the text are removed. The story's file path, chapters (unless the text names some with
  `chapter:`, which then replace them; a chapter with the same name keeps its colour, place
  and folding) and (unless the text has a
  `locale:` line) language are kept from the open story.
- **Positions:** `at:` wins; otherwise a node whose id already exists in the open story keeps
  its position; anything else is laid out automatically to the right of the positioned nodes,
  in columns by distance from the start (one band per chapter, so their frames don't overlap).
- **Ids:** `#id:` tags are kept; missing or duplicate tags get new ids.
- **Missing start:** if there's no `start` node, one is created at the left, without a link.
- **It doesn't save.** The story is marked as changed; press **Save** when you're happy.
  **Ctrl+Z** undoes the import.
- **It never stops on problems.** Lines it can't understand are skipped and listed in the
  result dialog; everything else is imported.

Export writes nodes in reading order (start first, then following the links), followed by
nodes that can't be reached, sorted by id.

---

## 9. Warnings and how to fix them

| Warning | Cause | Fix |
|---|---|---|
| `Line N: a header needs '=== id \| type'.` | A `===` line without a type | Add `\| scene` (or another type) |
| `Line N: unknown node type 'sceen'.` | Typo in the type | Use one of the nine types in [§4](#4-node-reference) |
| `Line N: unknown header field '…'.` | A field that isn't a title/mood/transition/timeout/tweak/at | Check spelling; titles must be in `"quotes"` |
| `Line N: transition must be a number of seconds.` | `transition: soon` | Use a number: `transition: 2.5` |
| `Line N: tweak must be a JSON object…` | Broken JSON after `tweak:` | Keys and text in double quotes: `tweak: {"fx.reverb": 0.4}` |
| `Line N: duplicate node id 'x'.` | Two `=== x` headers | Rename one; the later one wins |
| `Line N: text before the first '=== node' header.` | Story text written before any node, or an unknown header line | Move it under a node, or fix the `title:/var/char` line |
| `Line N: can't read variable '…'.` | Bad `var` line | `var name: type = value` |
| `Line N: can't read character '…'.` | Bad `char` line | `char id = "Name" #rrggbb blip 60` (name in quotes) |
| `x: can't read option '…'` | A choice line that isn't `* text -> target` | Add the `*` and the `-> target` |
| `No start node: added 'start_1'.` | No `start` node in the file | Add `=== start \| start` with `-> first_node` |

After importing, the **Problems** tab also reports story-level issues: links to missing
nodes, unknown variables or moods, empty conditions, unreachable nodes. The **Routes** tab
finds endings that can never be reached and dead ends.

---

## 10. Gotchas

- **The `->` line must be last.** In scenes, `set`, `start` and `call`, only the final non-blank
  line is read as the link. A `-> x` in the middle of a scene is shown to the player as text.
- **Colons make speakers.** `Behind the door: a key.` would be a speaker called "Behind the
  door" if it had 3 words or fewer. Start such lines with `>`.
- **No `===` inside text.** A line starting with `=== ` always starts a new node.
- **Comments:** `# …` lines work inside scenes only. `// …` lines work only in the story header
  (before the first node). Choices, branches and `set` nodes don't take comments.
- **Option targets are single words** (node ids). A space after the target ends it, so
  `-> my node` doesn't work. Use `my_node`.
- **Titles need quotes**, and one title per node (if there are two, the last one wins).
- **Conditions and expressions** use Godot's Expression syntax: `and`, `or`, `not`, `==`, `!=`,
  `>=`, strings in double quotes. Godot's inline `a if cond else b` is broken (it always
  returns `a`): Trama refuses it, use `pick(cond, a, b)`.
- **`seen("id")` / `visits("id")`** count the visits to a node of the same file (the node being
  played included); for another file write `"res://path.json:id"`. Check flags ids that don't
  exist.
- **Line conditions** go at the very start of the line, before the speaker:
  `[if met] Anna: Hi again.`, not `Anna: [if met] Hi again.`
- **Encoding:** save files as UTF-8. Accents and emoji are fine.
- **`.txt` files aren't used by the game.** Only the `.json` is loaded; always **Save** after
  importing.

---

## 11. Using it from code

```gdscript
# story -> text
var story := TramaStory.load_file("res://stories/l_ultima_riga.json")
var text := TramaTextFormat.export_text(story)                   # with ids and positions
var clean := TramaTextFormat.export_text(story, false, false)    # without #id: and at:

# text -> story
var result := TramaTextFormat.import_text(FileAccess.get_file_as_string("res://my_story.txt"))
var imported: TramaStory = result["story"]
for warning in result["errors"]:
	push_warning(warning)
imported.save_file("res://my_story.json")

# re-import over an existing story (keeps its path, frames and node positions)
var updated: TramaStory = TramaTextFormat.import_text(text, story)["story"]
```

---

## 12. Cheat sheet

Every node type and field in one file that imports cleanly. Check will report two things,
both expected here: `res://chapter2.json` doesn't exist (point it at one of your files), and
the `return` node can't be reached (a `return` belongs in a file that is *called*).

```
title: Story title
locale: en
var gold: int = 0
var met: bool = false
char K = "Display Name" #ffcc66 blip 60

=== start | start
-> intro

=== intro | scene | mood: calm | "Scene title" | transition: 2 | tweak: {"bg.speed": 0.1, "fx.reverb": 0.3}
K: A character speaks.
Narration line, with {gold} interpolated and [b]bold[/b] text.
> Forced narration: with a colon
# a comment
@sfx thunder 0.8
@track res://music/theme.ogg 2
@ambience2 rain 0.4
@fx radio 1
@fx reset
@tweak bg.overlay snow
@music tempo 100
@mood tense
@set gold += 1
@wait 1
@shake 10
@flash #ffffff
@fade out 1
@fade in 1
@chapter Chapter One
@clear
-> ask

=== ask | choice | "A question?" | timeout: 5 -> 2
* First option [if gold > 0] -> check
* Second option -> reward

=== check | branch: gold >= 1 and not met
true -> reward
false -> ending

=== reward | set
gold += 5; met = true
-> chapter

=== chapter | call: res://chapter2.json @ some_node
-> hub_jump

=== hub_jump | jump: @ ending

=== back | return

=== ending | end | "Ending title"
Epilogue text, any number of lines.
```

Quick reference:
- `jump:` / `call:` take `res://file.json` (its start), `res://file.json @ node`, or `@ node`
  (this file).
- `timeout: S -> N` means S seconds, then option N (counting from 1).
- `at: x,y` (any node) sets the canvas position; export writes it for you.
- `#id:xxxxxx` at the end of a line or option keeps its identity (export writes it; optional).
