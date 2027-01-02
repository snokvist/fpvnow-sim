# fpvnow-sim

A Godot 4.5.1 game that sends its FPV camera as analog video (FM, 20 MS/s, shared memory) to [fpvNOW](https://github.com/snokvist/fpvNOW), which decodes it as a real
quad's and hands back the sticks of an ExpressLRS radio, heard over the air or by a receiver on UART. README.md: how it is played. fpvNOW's `docs/simulator.md`: the link, and the delay.

## Build, run, test

- `./run.sh [--demo] [--track CODE] [--wide] [--pal]` gets Godot, builds the extension, imports, starts. `GODOT=/path/to/godot` takes another one.
- Tests: `$GODOT --headless --path game --script tests/run.gd` prints `ok` (20 s). The `custom_samplers` error with `--headless` is harmless.
- After a new `class_name`: `$GODOT --headless --path game --import`. After a change in `native/` or `external/fpvnow`: `cmake --build build`.
- Pictures without fpvNOW: `./run.sh --demo --shots /tmp/x.png 1,5` writes x-1.png and x-5.png, and ends.
- `release/build.sh [DIR]`: the game without the editor, for `game/` beside an installed fpvNOW, which starts it with Sim (`--by-fpvnow`: no window). For its
  package: `GAME=DIR release/build.sh VERSION` there. Needs the build folder that script makes.
- fpvNOW: `build/fpvnow --sim` in its own repository. Without a radio: `tools/fake_radio.py`.

## How it hangs together

- `external/fpvnow` is a submodule: the game compiles `sim/link.cpp` and `sim/transmitter.cpp` from there. Both sides must agree on `sim/protocol.h` (`kVersion`).
  A change to the link goes into fpvNOW first; then move the submodule.
- A frame (`main.gd`): `wait_field` waits for a field of video to begin, then until there is just time to draw (`native/fpv_link.cpp`); the world does the
  steps of that field (1200 a second: 20 NTSC, 24 PAL; a small board half as many), **each with the stick of its own moment**; the camera shows it half a field further on.
  One stick value for all steps of a frame made the same flick turn 53 to 66 degrees: do not go back to that.
- `track.gd` must give the same track for the same code for ever: no engine randomness in it. The test has a checksum (`KNOWN`).
- Rates, thrust, drag, prop wash: the constants on top of `flight.gd`. More `GAIN` alone swings past; it goes with `DAMP`. The wash is random, but each `Flight` has
  the same, and `like` copies it: what the camera shows ahead is what comes.
- Wind: `Flight.blow`, each time `main.gd` looks at the ground; drag and the propellers' pull go by the speed through the air, not over the ground. What is new in `Flight` has to go into `like` too, or the camera
  shows another flight. `hover_at` sets the weight; the turning inertia goes with it, and the controller knows it, so roll and pitch feel alike. Yaw does not: the propellers
  turn a heavy one more slowly.
- The signal: `main.gd` `_radio` says each frame what comes straight and what is thrown back; `native/fading.h` adds them each 0.4 ms, asked by the
  link's thread, as a fade lasts a few ms: bands in the picture. Set once a frame, it only flickered as a whole.
- What is in the way of the signal: `World.in_the_way`; each solid thing has its dB as `meta` (`_solid`), so a new one needs them too.
- The fly line: `World.show_line`, `dots.gdshader` for both renderers. Under the racing line, and its dots as large near as far: on it and of one size, they filled the picture.
- Sound (`sounds.gd`): loops made at the start, played faster and slower by the engine. Nothing is made in a frame: that would be delay. `main.gd` hands what the mixer made since the last frame to fpvNOW, which records it.
- A small board (`World.small`, by `--plain` or `--small`): the same look from other shaders (`flat`, `ground`, `sky`, `lens_*`) and meshes. What costs there, measured on a Mali-G52:
  triangles, and not how they are coloured: for each tile of 16 x 16 pixels it goes through all those near it (plain green grass saved 0.2 ms, fewer triangles 6), a picture over some 1010 wide
  (three times as long), each thing drawn (0.1 ms of the processor), any 2D drawing without "unshaded", fetching a picture (28 ms: so `native/gpu_pictures.h`). In Godot's OpenGL renderer ALBEDO is as
  on the screen, not linear. After a change to the scene's look, change both, and compare `--shots` of both.
- What a picture costs on a PC (Radeon 760M, 2 ms of the graphics chip): pixels with their smoothed edges, hardly triangles, shadows or trees. Each thing drawn costs the
  processor: what never changes is joined (`world.gd`, `_put_boxes`). `--speed` before and after a change to the scene; `--shots` of both for its look.
- Night (`world.gd`, `BY_NIGHT`): no lamps of the engine's, each gate's light is added by `glow.gdshader`. How dark it may be is seen only through fpvNOW: what looks right in
  `--shots` drowned in the noise.
- Style: as fpvNOW. Short, comments in plain English that say why, SPDX header, no abstraction with one user.

## Where it stands

fpvNOW has its half since v0.3.0 (snokvist/fpvNOW#68), and its package has the game.

Flown on a PC (Radeon 760M: a frame takes 6 to 10 ms) with a real receiver on ttyACM. Still to be tried, in this order:

1. "A frame takes .. ms" under the game's picture, with both programs running. Over about 10 ms on a Steam Deck: draw the world smaller (`wide_most` in `camera.gd`: 1440 saves 0.9 ms of 2.5 on a 760M, edges a little rougher).
   Well under: the 3 ms of margin in `wait_field` can shrink to 1.5.
2. The radio: arming, reset on channel 6, the menu (throttle mid, yaw left, pitch up), and whether held values run too fast (`menu.gd`, `sticks`).
3. How it flies. Top speed is about 170 km/h. Yaw is mostly the propellers spinning up (`KICK`): by drag alone it held the quad up with the throttle down.
4. A receiver on an FTDI chip: fpvNOW asks it for low latency (`src/crsf_serial.cpp`), never tried.
5. A Deck that slept, and Game Mode with tearing allowed and the performance overlay off.

Known, and left: a new track stops the picture for some 0.16 s; with all cores busy the delay goes from 38 to 48 ms on average, up to 90 (no real-time priority for
ordinary users). Not begun: digital video. Not wanted: a battery, a ghost of the best lap.
