# fpvNOW Sim

An FPV quad to race through gates, seen as real analog video and flown with your own radio. It is a game for
[fpvNOW](https://github.com/snokvist/fpvNOW): fpvNOW listens to your ExpressLRS receiver on USB and hands on its sticks, the game flies and sends
its camera's picture as PAL or NTSC, and fpvNOW decodes that as it would a real quad's. So behind a hill the picture breaks up as it does outside.

```
git clone --recursive https://github.com/snokvist/fpvnow-sim && cd fpvnow-sim
./run.sh
```

Then pick **Sim** in fpvNOW's menu (or start it with `--sim`); which of the two starts first does not matter. It needs Linux on x86-64, cmake, a C++20 compiler,
python3 and curl; `run.sh` gets Godot 4.5.1 by itself. Until your radio is heard, the game flies by itself.

**Take the battery out of your real quad first:** bound to the same radio, it arms with this one.

## Flying

- Acro only. Channel 5 arms, with the throttle down. **Channel 6 puts you back at the start** (another one can be set); after a crash too. So does R in the game's window.
- The next gate is **orange**, the one after it yellow. Of two openings on top of each other, the orange one counts. A lap goes from the chequered gate to the chequered gate.
- **A track is its code:** `K7F2` is the same field, gates and trees on every computer. Type one, or press *Another track*. Your best lap is kept for each.

The game's window has the settings: the camera's shape (4:3 or 16:9: fpvNOW follows), PAL or NTSC, the lens and how much it bends, the camera's angle, your rates (as Betaflight's
*Actual* rates), and how far the video signal reaches.

It also says how long a frame takes. The shorter, the sooner your sticks are seen: each frame is begun as late as can be for the field it is for. NTSC is
quicker than PAL, by about 4 to 6 ms from the stick to the picture.

## Inside

- `game/flight.gd`: the quad, 1000 steps a second: four motors, a rate controller with airmode, thrust and drag. A 5 inch on 6S, 680 g.
- `game/main.gd`: a frame for each field of video. The steps since the last one each take the stick of their own moment; the camera shows the quad half a field on.
- `game/track.gd`: field and course from the code. It throws away what cannot be flown: turns too tight, gates in each other's way.
- `game/pilot.gd`: flies the racing line by the sticks alone, for the demo and the tests.
- `game/lens.gdshader`: the lens, and the two propellers in the picture's corners.
- `native/`: fpvNOW's `sim/link.h` for Godot.

`godot --headless --path game --script tests/run.gd` runs the tests.

Not there yet: sound, a ghost of your best lap, a battery. GPL-2.0-only, as fpvNOW, whose code it uses.
