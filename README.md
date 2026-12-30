# Vitriol

**Hold out for ten minutes. Then break what comes for you.**

<a href="https://emnetu.github.io/vitriol/"><img src="docs/play.png" width="560" alt="Play Vitriol now, in your browser, on a computer or phone. Nothing to install."></a>

### ▶ [emnetu.github.io/vitriol](https://emnetu.github.io/vitriol/)

You need a browser with WebGPU: a current Chrome or Edge, or Safari 26. On a phone, turn it sideways.

[![Gameplay: glass needles, circling blades and small black holes tear through a crowd of black oil creatures on a stone sundial. Click to play.](docs/loop.webp)](https://emnetu.github.io/vitriol/)

[Watch 38 seconds of it with sound](https://emnetu.github.io/vitriol/gameplay.mp4)

Vitriol is a survivor game for the browser. Hundreds, then thousands, of creatures made of black oil and
obsidian pour onto a giant stone sundial. You move, you aim, and you pick one of three upgrades each time
you level up. By the end you are carving holes in a crowd of nearly 2,000.

Nothing aims for you. If you stand still, you last about twenty seconds.

The game's rules, its 3D shapes and its sounds are all made in code, written in
[Blood](https://github.com/anomalyco/blood) and compiled to WebAssembly. WebGPU draws it. There are no
image, model or sound files.

## Controls

| | Computer | Phone |
| --- | --- | --- |
| Move | WASD or arrow keys | Left joystick |
| Aim | Point with the mouse or trackpad. Weapons fire by themselves | Right joystick, which also fires |
| Choose an upgrade | Click, or 1 2 3 | Tap |
| Pause | Esc or P | Pause button |
| Zoom | Two-finger scroll, or + and - | |
| Sound on or off | M | On the start and pause screens |
| Play again | R or Enter | Tap |

On a phone the game always plays sideways, even with rotation locked. "Less shake and flashing" is on the
start and pause screens.

## Weapons

| | |
| --- | --- |
| **Needles** | A stream of glass splinters that flies where you point |
| **Halo** | White crescents that circle you and lean toward your aim |
| **Arc** | Lightning that strikes in front of you and leaps from body to body |
| **Collapse** | Opens where you point, drags the crowd into one spot, then lets go |

Each has four levels. Seven passives and two one-off boosts fill the rest of the choices. Four kinds of
enemy lead up to the Vessel, the boss that arrives at ten minutes.

| | |
| --- | --- |
| ![The first minute: a small group closes in](docs/early.jpg) | ![Choosing between three upgrades](docs/upgrade.jpg) |
| ![Minute nine: the crowd fills the screen](docs/crowd.jpg) | ![The Vessel, the boss at ten minutes](docs/boss.jpg) |

![On a phone, with the two joysticks](docs/phone.jpg)

## Reading the screen

One low sun crosses the sky during a run, so the shadows turn and the light reddens as time runs out. Each
colour has one job:

| | |
| --- | --- |
| Bone white | You, your weapons and your health |
| Black | Them |
| Bright red with a white heart | A shot about to hit you |
| Orange | Heat inside a body: hurt, winding up, or breaking apart |
| Teal | Energy to collect |

## Run it on your own machine

    git clone https://github.com/emnetu/vitriol.git
    cd vitriol
    ./run.sh

This opens the game at http://localhost:8014, on your machine only. The whole game is one file, so you can
also download [`dist/index.html`](dist/index.html) and double-click it.

## Build

    ./build.sh      # compile and pack everything into dist/index.html
    blood test      # run the rules tests, no browser needed
    ./publish.sh    # put the built game online, for whoever can push to this repository

You need Python 3, Blood 0.0.26 (pinned in `package.blood`), and Clang 19 or newer with `wasm-ld`. Apple's
own Clang can't target WebAssembly, so on a Mac run `brew install llvm lld` first. `build.sh` finds the
Homebrew versions by itself.

## How it works

Everything that decides anything lives in `src/` and compiles to one WebAssembly module. The page in `web/`
passes in your input, plays the sounds and draws.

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

<details>
<summary>Address options for testing</summary>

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

</details>

## Speed

The targets are 60 frames a second with 2,000 enemies and 20,000 fragments. The frame rate has not been
measured on a real graphics chip yet. The simulation alone takes a median of 1.05 ms a frame at that load on
a Linux server. When frames slow down, the game lowers its resolution and effects by itself.

To measure it on your machine, open `https://emnetu.github.io/vitriol/?play&bot&crush=2000&arm=4&arm=14&arm=24&arm=34&meter`.
Add `&fixed` to turn automatic quality off.

The video above was drawn frame by frame, with a script at the controls, so it says nothing about speed.

## Known limits

- A strong run has every upgrade by about minute nine, so the late choices are only Mend and Overcharge.
- Enemies more than 62 metres away are moved back to the edge of the view, so you can't outrun the crowd.
- There is no gamepad support and no saved progress. Only the sound, effects and zoom settings are remembered.
- Oil and glass reflect a sky drawn in the shader and nearby flashes, not each other.

## Notes on writing a game in Blood

These are from version 0.0.26.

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

## Licence

MIT, see [LICENSE](LICENSE). The fonts, Bodoni Moda and Instrument Sans, are under the SIL Open Font
License. Their licence texts are in `web/fonts`.
