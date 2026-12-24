# Storyboard Studio

A native Mac app for the planner in this repository. You talk through an idea and a landscape
moves with your voice. Your answers become a map and three illustrated scenes, you fix what it
got wrong, and it writes `keyframes.md` when you say so.

![Eight states of the Trail Journal example, from the opening question to the written plan](states.jpg)

The app asks the planner's own questions and shows its own words. It plans nothing itself.
[The design](../../docs/specs/native_studio.md) says how it should look and behave, and
[the main README](../../README.md) covers the planner.

## Build it and open it

It needs macOS 26, Swift 6.2 or later (Xcode 26, or only its Command Line Tools), Node 24 or
later, and pnpm.

```bash
apps/StoryboardStudio/scripts/build
open "apps/StoryboardStudio/dist/Storyboard Studio.app"
```

The planner goes inside the app, so the app can be moved. It still runs on your Node.

It's signed for this Mac only. macOS ties microphone permission to the signature, so it asks
again after each build. To sign with a certificate of your own, set `SIGN_IDENTITY` to its name.

## Use it

1. **Watch the example.** The first time, the Trail Journal demo plays by itself. It uses no
   microphone, model or network, and writes only to a temporary folder. It stays in the File menu.
2. **Talk.** Choose **New idea**, then press Space. Or choose **Type**, at any point. Skip what
   you can't answer yet.
3. **Look at what it heard.** The map and the three scenes show your own words. Select a colored
   phrase to correct it, by voice or keyboard.
4. **Send it.** Choose **Draft plan** and a project folder. You see exactly what will be sent, and
   to which models, before anything goes.
5. **Read the plan.** Go through what the planner understood, then the exact file.
   **Write keyframes.md** publishes it once the planner's check has passed.

The session is kept in `.storyboard/` in the project, as it is from the terminal, so you can start
in one and finish in the other. Answers you haven't sent are only kept while the app is open, and it
warns you before you lose them. If the session moves on from the terminal while you're still talking,
your words stay on hand to copy.

**Your voice stays here.** Apple's speech recognition turns it into words on this Mac, and no audio
is kept or sent. macOS may first download the speech model for your language.

**The models are the planner's.** The app reads [the same settings](../../README.md#running-an-interview)
from your shell profile, and you can change them in **Settings** (⌘,). What's missing there is filled
in from this Mac, when Ollama has a small model and your shell has the `claude` command. Nothing uses
it until you save. API keys stay in your profile. The app only checks that one is there.

### Keys

| Keys | What they do |
| --- | --- |
| Space | Talk, or stop. In a scene, read it aloud |
| ⌘E | Type the answer |
| ⌘↩ | Go on to the next question, scene or part. It never sends, writes or searches |
| ⇧⌘[ | Go back |
| 1 to 9 | Choose an answer the question suggests |
| ⌘1, ⌘2, ⌘3 | Capture, the map, the brief |
| ⌥⌘L | Show the map as a list |
| ← and → | The scene before or after |
| ⌘[ and ⌘] | The phrase before or after |
| ⌘K | Correct the selected phrase, or the plan |
| ⌥⌘↩ | Use the correction, or send it |
| ⇧⌘↩ | Send the answers |
| ⇧⌘S | Write `keyframes.md` |
| ⌘Z | Undo |
| ⌘. | Stop the planner |
| Esc | Leave whatever is open |
| ⌘+, ⌘−, ⌘0 | Bigger, smaller or normal text |

Every action is in the menus too. Tab reaches the buttons when **Keyboard navigation** is on in
System Settings, under Keyboard.

## How it's put together

It's a Swift package of its own, outside the planner's `src/` and its rings.

| Target | What it owns |
| --- | --- |
| `StudioCore` | The answers and their revisions, phrases, corrections, undo, and what would be sent. It has no effects |
| `StudioEngine` | The planner, as one `storyboard` command for each step |
| `StudioVoice` | The microphone, speech recognition, the meter and reading aloud |
| `StudioArt` | The land, drawn in Metal, and the shapes of the scenes |
| `StudioUI` | The screens, the window and the menus |

- **The planner decides.** Questions, review chunks, the check and the plan come from
  [its JSON](../../README.md#one-turn-a-call-with-json-on-stdin). The app reads no session file and
  writes nothing in a project.
- **Nothing goes twice.** One command runs at a time. After a failure the app reads the session again
  before it offers to go on, and it accepts a plan only by [the revision it
  showed](../../README.md#read-the-exact-plan-before-accepting-it).
- **Late words can't undo a correction.** Every take and every answer has a number, and anything
  worked out from an older one is dropped.
- **The land doesn't wait.** The audio thread writes the voice's level and each frame reads the
  latest. The land draws only while something moves and the window can be seen.

## Check it

```bash
scripts/test                        # no windows
scripts/test --filter Correcting    # a focused run
RUN_GUI_TESTS=1 scripts/test --filter InTheWindow
RUN_GUI_TESTS=1 scripts/shots       # visible captures in dist/shots
RUN_GUI_TESTS=1 scripts/bench       # visible dictation benchmark in dist/bench.json
```

The tests run the real planner on scripted models, in temporary folders. They reach no real model and
nothing outside this Mac, and never open the microphone. The window suite, including Settings, is skipped by default even in
`swift test`. To include it in a full run, use `RUN_GUI_TESTS=1 scripts/test` when
the display is available. The screenshot and benchmark commands also need a real window. `pnpm check` doesn't build the app, so run both after changing what the planner
prints.

The first eight pictures have the names and size of
[the approved drawings](../../docs/specs/studio), to hold side by side.

## How fast it is

On an M1 Pro with a 120 Hz display, in a window of 1200 × 820 at 2x, while a minute of speech is
recognized and the planner works:

| | Typical | 95% within | Longest |
| --- | --- | --- | --- |
| From a sound to the screen | 46 ms | 49 ms | 59 ms |
| The work in one frame | 4.4 ms | 4.8 ms | 9.3 ms |
| From one frame to the next | 8.3 ms | 8.3 ms | 25.0 ms |

It missed 34 of 7,200 frames, used 24% of one processor core and heard 229 words. Going round the
screens costs 4.9 ms a frame. It missed 33 frames in those seven seconds, and the longest wait
between two was 92 ms. At rest it draws nothing.

## What it leaves out

- It starts Quick interviews. A full interview started at the terminal opens here and can be
  finished here.
- Surveying an existing project, and the behavior spec and part plans that can follow an accepted
  plan, are only at the terminal.
- The example speaks English, and pins and pictures are only found in English. Dictation works in
  any language macOS can recognize on the device, and an answer in one of those shows as you said it,
  over plain hills.
