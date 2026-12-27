#!/bin/sh
# Builds what is not built, gets Godot where there is none (into .godot-bin/), and starts the game. What follows goes to the game: ./run.sh --track K7F2
set -e
cd "$(dirname "$0")"
V=4.5.1-stable
G=${GODOT:-.godot-bin/Godot_v${V}_linux.x86_64}
[ -e external/fpvnow/sim/link.h ] && [ -e external/godot-cpp/CMakeLists.txt ] || git submodule update --init
if [ ! -x "$G" ]; then
  mkdir -p .godot-bin
  curl -fL -o .godot-bin/godot.zip "https://github.com/godotengine/godot/releases/download/$V/Godot_v${V}_linux.x86_64.zip"
  python3 -m zipfile -e .godot-bin/godot.zip .godot-bin
  chmod +x "$G"
fi
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release > build.log || { cat build.log; exit 1; }
cmake --build build -j"$(nproc)"
if [ ! -d game/.godot ]; then # (Godot 4.5 falls over at the end of its first look where it finds an extension only then: it is told before)
  mkdir game/.godot
  echo "res://fpvnow_link.gdextension" > game/.godot/extension_list.cfg
  "$G" --headless --path game --import || { rm -rf game/.godot; exit 1; }
fi
exec "$G" --path game -- "$@"
