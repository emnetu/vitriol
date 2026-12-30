# Vitriol

A ten-minute survivor game written in [Blood](https://github.com/anomalyco/blood), compiled to
WebAssembly and drawn with WebGPU. You move and you aim: nothing looks for
a target on its own. Choose upgrades, hold out for ten minutes and then break the Vessel.

## Play

    ./run.sh

This serves the built game at http://localhost:8014 on this machine only and opens it. The build is a
single file, so double-clicking `dist/index.html` works too. It needs a browser with WebGPU: a current
Chrome or Edge, or Safari 26.

| Computer | |
| --- | --- |
| WASD or arrows | Move |
| Mouse or trackpad pointer | Aim. Weapons fire at it for as long as you play, with nothing to hold down |
| 1 2 3, or arrows and Enter | Choose an upgrade |
| Esc or P | Pause |
| R or Enter | Go again after a run |
| Two-finger scroll, or + and - | Zoom |
| M | Sound on or off |
| Shift+F | Frame counter |

| Phone | |
| --- | --- |
| Left joystick | Move |
| Right joystick | Aim and fire. Let go to stop firing |
| Tap | Choose an upgrade, pause |

The game is always played sideways on a phone. If the phone is held upright, or its rotation is locked, the
picture is turned a quarter, so just turn the phone.

A joystick takes any touch on its half of the screen and jumps to where your thumb lands. It follows a thumb
that travels far, so turning round is always one short stroke.

"Less shake and flashing" is on the start and pause screens. It follows your system's reduced motion
setting the first time.

## Build

    ./build.sh

This compiles `src/` to `build/vitriol.wasm` and packs everything into `dist/index.html`. It needs
Python 3, Blood 0.0.26 (pinned in `package.blood`), and Clang 19 or newer with `wasm-ld`. Apple's own
Clang can't target WebAssembly, so on a Mac:

    brew install llvm lld

`build.sh` finds the Homebrew versions by itself. Run the rules tests with `blood test`.

## Where things are

| | |
| --- | --- |
| `src/world.blood` | The state of a run and the tables that shape it |
| `src/director.blood` | Waves, energy, levels, upgrade offers, danger, the boss |
| `src/crowd.blood` | How enemies move, crowd, take hits and burst |
| `src/arsenal.blood` | The four weapons |
| `src/debris.blood` | Shards, fluid, embers, dust, stains, light |
| `src/tick.blood` | One frame: time, player, camera, slow motion |
| `src/synth.blood` | Every sound, generated at start-up |
| `src/governor.blood` | Automatic quality |
| `src/sculpt.blood`, `src/mesh.blood` | Every shape in the game, sculpted in code: fluid bodies, cut glass, the figure, the stones |
| `src/web.blood` | What the page can call |
| `src/rules_tests.blood` | Tests |
| `web/scene.wgsl` | Surfaces and light: oil, glass, stone, blades, danger, dust |
| `web/maps.wgsl`, `web/post.wgsl` | Ground light, contact shade and stains; textures baked at the start, bloom and colour |
| `web/` | The rest of the page: input, screens, playback, WebGPU |

## The look

The arena is a great stone sundial in daylight. The enemies are black oil and obsidian. One low sun
crosses the sky during the ten minutes, so the shadows turn and the light reddens as time runs out.
Each colour has one job, and the interface keeps to the same rule:

| | |
| --- | --- |
| Bone white | You, your weapons and your health |
| Black | Them |
| Bright red with a white heart | Something about to hit you |
| Orange | Heat inside a body: hurt, winding up, or breaking apart |
| Teal | Energy to collect |

Kills soak the stone. Fluid lands wet, sinks in within seconds and leaves a stain that fades over about
half a minute, so the floor never goes black.

## Aiming

Needles fly where you point. Arc needs someone roughly in front of you for its first leap and then finds
its own way. Collapse opens where you point. Halo circles you and leans toward your aim. A notch on the ring round
your feet shows the direction. Standing still without aiming loses in about twenty seconds.

## Trying things out

Add these to the address, for example `?play&bot&meter`:

| | |
| --- | --- |
| `play` | Skip the start screen |
| `bot` | The game plays itself |
| `meter` | Show the frame counter |
| `clock=590` | Start at that second |
| `arm=24` | Set a weapon's level: here weapon 2 (Arc) at level 4. Weapons count from 0 |
| `crush=2000` | Hold the crowd at 2,000 |
| `fixed` | Turn automatic quality off |
| `scale=.5`, `msaa=1` | Render smaller, or without smoothing |
| `seed=7` | Repeat a run |

The fonts are Bodoni Moda and Instrument Sans, both under the SIL Open Font License, included in
`web/fonts`.

## Speed

Not measured on a real graphics chip yet. The targets are 60 frames a second with 2,000 enemies and
20,000 fragments. To measure, open `?play&bot&crush=2000&arm=4&arm=14&arm=24&arm=34&meter`, and add
`&fixed` to see it without automatic quality.

What is known: the simulation alone, with 2,000 enemies and 20,000 fragments, takes a median of 1.05 ms
a frame and 1.6 ms at the 99th percentile on a Linux server. A full run played by key presses in Chrome,
with software graphics, peaked at 1,924 enemies.

## What was cut

- Everything the brief ruled out: multiplayer, accounts, saved progress, story, extra maps. Only the
  sound, effects and zoom settings are remembered.
- Pulse. The page needs one canvas and five small screens, so plain HTML did the job.
- Gamepad controls.
- Weapon evolutions and a second boss phase. The boss has three attacks and speeds up as it weakens.
- True reflections. Oil and glass reflect a sky drawn in the shader and nearby flashes, not each other.

## What is known to be weak

- By about minute nine a strong run has every upgrade, so late choices are only Mend and
  Overcharge.
- Enemies further than 62 metres away are moved back to the edge of the view, so running in a straight
  line never shakes off the crowd.
- Without a graphics chip Chrome's software WebGPU crashes when it shows the canvas. This was seen in
  a test container, not on a real machine.

## Where Blood got in the way

- Whole numbers have no `.min()` and `.max()`, though decimals do. It is `std.num.min(a, b)`.
- A bare number inside a tuple or a mixed expression often needs its type spelled out, and ranges
  such as `4..13` count in `u64` unless told otherwise.
- A changeable argument can't be read again in the same call, so `f(mut r, r.next())` has to be split
  over two lines. That comes up constantly with a random number generator.
- A closure that captures something can't be kept in a variable, only passed straight into a call.
- There is no shader or canvas support to build on, so the WebGPU half is JavaScript and WGSL.
- Apple's Clang can't build for WebAssembly, so a Mac needs Homebrew's LLVM as well as Blood.

What went well: whole-program builds in seconds, `blood test` running the rules without a browser,
reusable buffers with no garbage collector pauses, and 2,000 enemies with 20,000 fragments simulated in
about a millisecond.
