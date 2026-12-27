#!/bin/sh
# Builds what is not built, gets Godot where there is none (into .godot-bin/), and starts the game. What follows goes to the game: ./run.sh --track K7F2
set -e
cd "$(dirname "$0")"
V=4.5.1-stable
SUM=5bccbed65a94b82c7c319fdb15719ee8113a6e503976cc54e16f1c61fe95f3d74e5e40b8449b5bb89ff7f424574c20af01a4f5ef08b389e4dc338b245185b0b9 # (its SHA512-SUMS.txt)
G=${GODOT:-.godot-bin/Godot_v${V}_linux.x86_64}
if git submodule status | grep -q '^[-+]'; then git submodule update --init; fi # (missing, or of another version of the game)
if [ ! -x "$G" ]; then
  mkdir -p .godot-bin
  curl -fL -o .godot-bin/godot.zip "https://github.com/godotengine/godot/releases/download/$V/Godot_v${V}_linux.x86_64.zip"
  echo "$SUM  .godot-bin/godot.zip" | sha512sum -c --quiet || { rm .godot-bin/godot.zip; exit 1; }
  python3 -m zipfile -e .godot-bin/godot.zip .godot-bin
  chmod +x "$G"
fi
[ -e build/Makefile ] || [ -e build/build.ninja ] || cmake -S . -B build -DCMAKE_BUILD_TYPE=Release > build.log || { cat build.log; exit 1; }
cmake --build build -j"$(nproc)"
C=game/.godot/global_script_class_cache.cfg
if [ ! -f $C ]; then # (Godot 4.5 falls over at the end of its first look where it finds an extension only then: it is told before)
  rm -rf game/.godot && mkdir game/.godot # (one that was broken off)
  echo "res://fpvnow_link.gdextension" > game/.godot/extension_list.cfg
  "$G" --headless --path game --import || { rm -rf game/.godot; exit 1; }
elif [ -n "$(find game -path game/.godot -prune -o -path game/bin -prune -o -type f -newer $C -print)" ]; then # (another version of the game: its new scripts are not known yet)
  "$G" --headless --path game --import && touch $C
fi
exec "$G" --path game -- "$@"
