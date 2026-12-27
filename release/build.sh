#!/bin/bash
# release/build.sh [OUTDIR]: the game as fpvNOW starts it, without Godot's editor: OUTDIR/fpvnow-sim and its extension.
# For fpvNOW's package: GAME=OUTDIR release/build.sh VERSION, there.
#
# The extension is built in the Ubuntu 24.04 folder that fpvNOW's release/build.sh made (~/.cache/fpvnow-release), so that it
# runs there and on the Steam Deck too. The checkout's committed state is what is built. Godot's export templates: 1.3 GB, once.
set -euo pipefail
TOP=$(git -C "$(dirname "$0")" rev-parse --show-toplevel); OUT=$(realpath -m "${1:-$TOP/build/release}")
C=${XDG_CACHE_HOME:-$HOME/.cache}/fpvnow-sim-build; R=${XDG_CACHE_HOME:-$HOME/.cache}/fpvnow-release/root
V=4.5.1-stable # (as in run.sh; with it, its SHA512-SUMS.txt's line for the export templates)
SUM=8a65c73541184fbcf1a7afedb37c9c15ed0f3babdaafe36ff47ccc515548ac84bc7563ba5b94c253e6085b121ac608b7e03d35dfc0b2c8c690a646a8755b57e5
URL=https://github.com/godotengine/godot/releases/download/$V
GODOT=${GODOT:-$TOP/.godot-bin/Godot_v${V}_linux.x86_64}
[ -z "$(git -C "$TOP" status --porcelain)" ] || { echo "there are changes that are not committed: a release is built from a commit" >&2; exit 1; }
if git -C "$TOP" submodule status | grep -q '^[-+]'; then echo "the submodules are missing or of another version: git submodule update --init" >&2; exit 1; fi
[ -x "$R/usr/bin/g++-14" ] || { echo "run fpvNOW's release/build.sh first: its build folder is used" >&2; exit 1; }
[ -x "$GODOT" ] || { echo "no Godot at $GODOT: ./run.sh gets it" >&2; exit 1; }
T=$C/linux_release-$V.x86_64; Z=$C/templates-$V.tpz; mkdir -p "$C"
if [ ! -f "$T" ]; then
  [ -f "$Z" ] || { curl -fL "$URL/Godot_v${V}_export_templates.tpz" -o "$C/t.part" && mv "$C/t.part" "$Z"; }
  echo "$SUM  $Z" | sha512sum -c --quiet || { rm -f "$Z"; exit 1; }
  python3 -c 'import sys, zipfile; open(sys.argv[2] + ".part", "wb").write(zipfile.ZipFile(sys.argv[1]).read("templates/linux_release.x86_64"))' "$Z" "$T"
  mv "$T.part" "$T"
fi
rm -rf "$C/src" "$C/build"; mkdir -p "$C/src" "$C/build" "$OUT"
for m in . external/godot-cpp external/fpvnow; do mkdir -p "$C/src/$m"; git -C "$TOP/$m" archive HEAD | tar x -C "$C/src/$m"; done
bwrap --unshare-user --uid 0 --gid 0 --unshare-pid --die-with-parent --bind "$R" / --dev /dev --proc /proc --tmpfs /tmp --bind "$C/src" /src --bind "$C/build" /build \
  --clearenv --setenv PATH /usr/sbin:/usr/bin --setenv HOME /root --setenv LC_ALL C.UTF-8 bash -ec "
  cmake -S /src -B /build -DCMAKE_BUILD_TYPE=Release -DGODOTCPP_TARGET=template_release -DCMAKE_C_COMPILER=gcc-14 -DCMAKE_CXX_COMPILER=g++-14 -DCMAKE_SHARED_LINKER_FLAGS='-static-libstdc++ -static-libgcc'
  nice cmake --build /build -j $(nproc)" > "$C/build.log" 2>&1 || { tail -30 "$C/build.log"; exit 1; }
G=$C/src/game; strip "$G/bin/libfpvnow_link.so"
need=$(objdump -T "$G/bin/libfpvnow_link.so" | grep -oE 'GLIBC_[0-9.]+' | sort -uV | tail -1)
[ "$(printf '%s\n' GLIBC_2.39 "$need" | sort -V | tail -1)" = GLIBC_2.39 ] || { echo "the extension needs $need" >&2; exit 1; }
sed -i "s|^binary_format/embed_pck|custom_template/release=\"$T\"\n&|" "$G/export_presets.cfg"
mkdir -p "$G/.godot"; echo "res://fpvnow_link.gdextension" > "$G/.godot/extension_list.cfg" # (as in run.sh)
"$GODOT" --headless --path "$G" --import > "$C/import.log" 2>&1 || { tail "$C/import.log"; exit 1; }
rm -f "$OUT"/fpvnow-sim "$OUT"/*.so
"$GODOT" --headless --path "$G" --export-release Linux "$OUT/fpvnow-sim" > "$C/export.log" 2>&1 || { tail "$C/export.log"; exit 1; }
[ -x "$OUT/fpvnow-sim" ] && [ -f "$OUT/libfpvnow_link.so" ] || { tail "$C/export.log"; exit 1; }
cp "$TOP/LICENSE" "$OUT/LICENSE.txt"; cp "$TOP/LICENSE-EXCEPTION.md" "$OUT/"
"$GODOT" --headless --no-header --script "$TOP/release/licences.gd" > "$OUT/GODOT.txt" && grep -q FreeType "$OUT/GODOT.txt" || { echo "no licences from Godot" >&2; exit 1; }
git -C "$TOP" describe --always > "$OUT/VERSION"
ls -l "$OUT" | awk 'NR > 1 {print $5, $9}'
