# Vitriol

A ten-minute survivor game written in [Blood](https://github.com/anomalyco/blood), compiled to
WebAssembly and drawn with WebGPU. Your weapons fire on their own. You steer, choose upgrades, hold out
for ten minutes and then break the Vessel.

## Play

    ./run.sh

This serves the built game at http://localhost:8014 on this machine only and opens it. The build is a
single file, so double-clicking `dist/index.html` works too. It needs a browser with WebGPU: a current
Chrome or Edge, or Safari 26.

| Key | |
| --- | --- |
| WASD or arrows | Move |
| 1 2 3, or arrows and Enter | Choose an upgrade |
| Esc or P | Pause |
| R or Enter | Go again after a run |
| Two-finger scroll, or + and - | Zoom |
| M | Sound on or off |
| Shift+F | Frame counter |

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
| `src/debris.blood` | Shards, fluid, embers, stains, light |
| `src/tick.blood` | One frame: time, player, camera, slow motion |
| `src/synth.blood` | Every sound, generated at start-up |
| `src/governor.blood` | Automatic quality |
| `src/web.blood`, `src/mesh.blood` | What the page can call, and the shapes |
| `src/rules_tests.blood` | Tests |
| `web/` | The page: input, playback, WebGPU and the shaders |

## Trying things out

Add these to the address, for example `?play&bot&meter`:

| | |
| --- | --- |
| `play` | Skip the start screen |
| `bot` | The game plays itself |
| `meter` | Show the frame counter |
| `clock=590` | Start at that second |
| `arm=2` | Add a weapon step: the last digit is the level, the one before it the weapon |
| `crush=2000` | Hold the crowd at 2,000 |
| `fixed` | Turn automatic quality off |
| `scale=.5`, `msaa=1` | Render smaller, or without smoothing |
| `seed=7` | Repeat a run |

The fonts are Bodoni Moda and Instrument Sans, both under the SIL Open Font License, included in
`web/fonts`.
