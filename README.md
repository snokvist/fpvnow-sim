# fpvNOW Sim

An FPV quad to race through gates, seen as real analog video and flown with your own radio. It is a game for
[fpvNOW](https://github.com/snokvist/fpvNOW): fpvNOW listens to your ExpressLRS radio, over the air or by a receiver on USB, and hands on its sticks, the game flies and sends
its camera's picture as NTSC or PAL, and fpvNOW decodes that as it would a real quad's. So behind a hill the picture breaks up as it does outside, and it tears where the signal meets its own reflections.

```
git clone https://github.com/snokvist/fpvnow-sim && cd fpvnow-sim
./run.sh
```

Then pick **Sim** in fpvNOW's menu (or start it with `--sim`); which of the two starts first does not matter. It needs Linux on x86-64, cmake, a C++20 compiler,
python3, curl and the headers of EGL, OpenGL ES and GBM (Debian, Ubuntu: libegl-dev, libgles-dev, libgbm-dev); `run.sh` gets Godot 4.5.1 by itself. Until your radio is heard, the game flies by itself.

Where fpvNOW hears your radio, you pick there, under **Radio** (in fpvNOW 0.3.0 and older: only by a receiver on USB):

- **UART:** an ExpressLRS receiver on USB.
- **USB:** an RTL8812BU or RTL8812CU adapter listens over the air, no receiver needed.
- **Built-in:** the computer's own Wi-Fi card does, if fpvNOW can use it, as the Steam Deck LCD's. There is no Wi-Fi meanwhile.

With other radios about, click yours in the list there, or theirs may fly. [More about it](https://github.com/snokvist/fpvNOW/blob/main/docs/simulator.md#the-sticks)

**Take the battery out of your real quad first:** bound to the same radio, it arms with this one.

Where the game is installed beside fpvNOW (its folder `game/`, made by `release/build.sh`), Sim starts it by itself, without a window of its own.

## Flying

- Acro only. Channel 5 arms, with the throttle down. **Channel 6 puts you back at the start** (another one can be set); after a crash too. So does R in the game's window (*Start again* in the menu, too).
- The next gate is **orange**, the one after it yellow. Of two openings on top of each other, the orange one counts. A lap goes from the chequered gate to the chequered gate.
- **A track is its code:** `K7F2` is the same field, gates and trees on every computer. Pick one in the menu, or *Another track*. Your best lap is kept for each.
- **By night** (*Time* in the menu's *Track*, or `--night`) the gates are lit tubes in the same colours, and the ones still to come glow blue. It is the same track, with the same best lap.

## The menu

It is in the picture, and your radio moves it. While you are disarmed: **throttle in the middle, yaw left and pitch up** opens it, as Betaflight's. Pitch goes up and
down, roll goes in and changes what is chosen (hold it to go on), yaw left goes back; arming closes it. The picture shows where the sticks go. (fpvNOW's own menu opens with the throttle low, so the two are not in each
other's way.) With a keyboard, in the game's window: M, the arrows, Enter, Escape, and a track's code can be typed.

- **Track**: its code, another one, day or night, start again, the channel that puts you back, and a **fly line**: the racing line in dots, orange to the next gate and yellow on to
  the one after it. Off as it comes.
- **Camera**: its angle, the lens in degrees, how much it bends, 4:3 or 16:9 (fpvNOW follows).
- **Rates**: as Betaflight's *Actual* rates.
- **Flight**: **Hover at**, the throttle at which it hangs in still air: take the figure from your own quad's OSD, and it weighs as much for its thrust as yours (30 % is 700 g); a heavy one yaws more slowly.
  **Wind**, in metres a second, up to 12; 0 is none, as it comes. It is gusty, weaker near the ground, and blows the same way for everyone on the same track: the pink flags point there.
  **Prop wash**: how much it shakes in its own, as when you catch a fall; 0 is none. Best laps are kept by the track alone, whatever the wind and the weight.
- **Video**: NTSC (as it comes) or PAL, and how far the signal reaches: more than 1 for a cleaner picture, less for a worse one.
- **Sound**: how loud; 0 is off. What you record in fpvNOW has it all the same, as loud as it is made.

All of it is kept, with your best laps, in `~/.local/share/godot/app_userdata/fpvNOW Sim/settings.cfg`. What the command line says (`--track CODE --wide --pal`) is for that time only.

The game's window has the picture, and under it how long a frame takes. The shorter, the sooner your sticks are seen: each frame is begun as late as can be for the
field it is for. NTSC is quicker than PAL, by about 4 to 6 ms from the stick to the picture.

## Inside

- `game/flight.gd`: the quad, 1200 steps a second, 24 for each field of PAL and 20 of NTSC (half as many on a small board): four motors, a rate controller with airmode, thrust, drag, prop wash and wind. A 5 inch on 6S, 700 g unless it is to hover elsewhere.
- `game/main.gd`: a frame for each field of video. The steps since the last one each take the stick of their own moment; the camera shows the quad half a field on.
- `game/track.gd`: field and course from the code. It throws away what cannot be flown: turns too tight, gates in each other's way.
- `game/pilot.gd`: flies the racing line by the sticks alone, for the demo and the tests.
- `game/world.gd`: what is seen of it, by day or night; `game/glow.gdshader`: the gates' light at night. What is in the way of the signal takes its share: a gate's side little, a tree by how much of it there is, and several of them add up.
- `game/lens.gdshader`: the lens, and the two propellers in the picture's corners.
- `game/sounds.gd`: the motors, the air, knocks and gates, made at the start; from the speakers, not by the video's sound carrier. fpvNOW gets it from the mixer, for its recordings.
- `game/menu.gd`: the menu, by sticks or keys; `game/osd.gd` writes it.
- `native/`: fpvNOW's `sim/link.h` for Godot, and `fading.h`: the signal and its reflections, some thousand times a second.

`godot --headless --path game --script tests/run.gd` runs the tests.

### For a small board

With `--plain` (fpvNOW starts it so on a board without a desktop, such as a Radxa Zero 3W) the game sends its camera's picture as it is, with no radio signal: no breaking up, no
tearing. It also draws the same world with far less: the light at the corners of things, shadows drawn once into the ground, motors and arms drawn once, a coarse grid for the lens, larger triangles. The course is the same; only the hills around it, with their trees, are up to some metres higher or lower. `--small`
shows that on a PC. The sun itself is not in its sky, and *Signal range* in the menu does nothing there; `--speed` measures how fast a computer draws, with one thing less after the other. PAL is the default there: 50 pictures a second, not 60. Godot itself needs a small
addition, to draw without a desktop: `release/radxa/build.sh` builds it and the game for the board, on a PC.

## Licence

GPL-2.0-only, as fpvNOW, whose code it uses; with the permission to combine it with the Godot engine ([LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md)).
