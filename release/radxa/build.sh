#!/bin/bash
# release/radxa/build.sh [OUTDIR]: the game for a small board with no desktop (arm64), as fpvNOW starts it there: OUTDIR/fpvnow-sim, its data and its extension.
# For fpvNOW's package: GAME=OUTDIR release/build-radxa.sh VERSION, there.
#
# Godot itself is built too, from its source, with godot-offscreen.patch: off-screen, OpenGL ES, the modules the game needs. All in the folder that
# fpvNOW's release/build-radxa.sh made (~/.cache/fpvnow-release-radxa). The checkout's committed state is what is built. JOBS: so many at once.
set -euo pipefail
TOP=$(git -C "$(dirname "$0")" rev-parse --show-toplevel); OUT=$(realpath -m "${1:-$TOP/build/release-radxa}"); JOBS=${JOBS:-$(nproc)}
C=${XDG_CACHE_HOME:-$HOME/.cache}/fpvnow-sim-build/radxa; R=${XDG_CACHE_HOME:-$HOME/.cache}/fpvnow-release-radxa/root
V=4.5.1-stable # (as in run.sh; with it, its SHA512-SUMS.txt's line for the source)
SUM=963d811f29fc01b8bf95d11a521f0759fffb8d0e8d2eb4bb64f95be3408a18f4e020211913dba7f1dd39c7ec2c535f4bbfbde65c65b5af48323c5feb91685af2
GODOT=${GODOT:-$TOP/.godot-bin/Godot_v${V}_linux.x86_64}
[ -z "$(git -C "$TOP" status --porcelain)" ] || { echo "there are changes that are not committed: a release is built from a commit" >&2; exit 1; }
if git -C "$TOP" submodule status | grep -q '^[-+]'; then echo "the submodules are missing or of another version: git submodule update --init" >&2; exit 1; fi
[ -f "$R/arm64.cmake" ] || { echo "run fpvNOW's release/build-radxa.sh first: its build folder is used" >&2; exit 1; }
[ -x "$GODOT" ] && [ -f "$TOP/game/bin/libfpvnow_link.so" ] || { echo "no Godot at $GODOT, or the PC's extension is not built: ./run.sh does both" >&2; exit 1; }
mkdir -p "$C" "$OUT"
in_root() { # [bwrap options] -- COMMAND...
  local o=(); while [ "$1" != -- ]; do o+=("$1"); shift; done; shift
  bwrap --unshare-user --uid 0 --gid 0 --unshare-pid --die-with-parent --bind "$R" / --dev /dev --proc /proc --tmpfs /tmp "${o[@]}" \
    --clearenv --setenv PATH /usr/sbin:/usr/bin --setenv HOME /root --setenv LC_ALL C.UTF-8 "$@"
}

PATCH=$TOP/release/radxa/godot-offscreen.patch; T=$C/template.arm64; OPTIONS="platform=linuxbsd target=template_release arch=arm64 x11=no wayland=no vulkan=no dbus=no speechd=no fontconfig=yes
 modules_enabled_by_default=no module_gdscript_enabled=yes module_freetype_enabled=yes module_text_server_fb_enabled=yes module_godot_physics_3d_enabled=yes module_godot_physics_2d_enabled=yes
 debug_symbols=no lto=none CC=aarch64-linux-gnu-gcc-14 CXX=aarch64-linux-gnu-g++-14 AR=aarch64-linux-gnu-ar RANLIB=aarch64-linux-gnu-ranlib import_env_vars=PATH"
made=$({ echo "$V $OPTIONS"; cat "$PATCH"; } | sha256sum)
if [ "$(cat "$T.of" 2>/dev/null)" != "$made" ]; then # (once: it takes long)
  S=$C/godot-$V.tar.xz; [ -f "$S" ] || { curl -fL "https://github.com/godotengine/godot/releases/download/$V/godot-$V.tar.xz" -o "$S.part" && mv "$S.part" "$S"; }
  echo "$SUM  $S" | sha512sum -c --quiet || { rm -f "$S"; exit 1; }
  rm -rf "$C/godot"; mkdir "$C/godot"; tar xJf "$S" -C "$C/godot" --strip-components=1; patch -s -p1 -d "$C/godot" < "$PATCH"
  # shellcheck disable=SC2086
  in_root --bind "$C/godot" /godot -- nice scons -C /godot -j"$JOBS" $OPTIONS > "$C/godot.log" 2>&1 || { tail -30 "$C/godot.log"; exit 1; }
  in_root --bind "$C" /c -- aarch64-linux-gnu-strip -o /c/template.arm64 /c/godot/bin/godot.linuxbsd.template_release.arm64
  echo "$made" > "$T.of"
fi

rm -rf "$C/src" "$C/build"; mkdir -p "$C/src" "$C/build"
for m in . external/godot-cpp external/fpvnow; do mkdir -p "$C/src/$m"; git -C "$TOP/$m" archive HEAD | tar x -C "$C/src/$m"; done
G=$C/src/game
in_root --bind "$C/src" /src --bind "$C/build" /build -- bash -ec "
  cmake -S /src -B /build -DCMAKE_BUILD_TYPE=Release -DGODOTCPP_TARGET=template_release -DCMAKE_TOOLCHAIN_FILE=/arm64.cmake
  nice cmake --build /build -j $JOBS; aarch64-linux-gnu-strip /src/game/bin/libfpvnow_link.arm64.so" > "$C/build.log" 2>&1 || { tail -30 "$C/build.log"; exit 1; }
cp "$TOP/game/bin/libfpvnow_link.so" "$G/bin/" # (for the editor alone, which runs here and has to know the game's own class)
sed -i 's|^binary_format/embed_pck=true|binary_format/embed_pck=false|; s|^binary_format/architecture=.*|binary_format/architecture="arm64"|; s|^texture_format/s3tc_bptc|custom_template/release="'"$T"'"\n&|' "$G/export_presets.cfg"
mkdir -p "$G/.godot"; echo "res://fpvnow_link.gdextension" > "$G/.godot/extension_list.cfg" # (as in run.sh)
"$GODOT" --headless --path "$G" --import > "$C/import.log" 2>&1 || { tail "$C/import.log"; exit 1; }
rm -f "$OUT"/fpvnow-sim* "$OUT"/*.so
"$GODOT" --headless --path "$G" --export-release Linux "$OUT/fpvnow-sim" > "$C/export.log" 2>&1 || { tail "$C/export.log"; exit 1; }
! grep -h 'SCRIPT ERROR' "$C/import.log" "$C/export.log" || exit 1
[ -x "$OUT/fpvnow-sim" ] && [ -f "$OUT/fpvnow-sim.pck" ] && [ -f "$OUT/libfpvnow_link.arm64.so" ] || { tail "$C/export.log"; exit 1; }
cp "$R/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf" "$OUT/mono.ttf"; cp "$R/usr/share/doc/fonts-dejavu-mono/copyright" "$OUT/mono.ttf.txt"
cp "$TOP/LICENSE" "$OUT/LICENSE.txt"; cp "$TOP/LICENSE-EXCEPTION.md" "$OUT/"
"$GODOT" --headless --no-header --script "$TOP/release/licences.gd" > "$OUT/GODOT.txt" && grep -q FreeType "$OUT/GODOT.txt" || { echo "no licences from Godot" >&2; exit 1; }
git -C "$TOP" describe --always > "$OUT/VERSION"
ls -l "$OUT" | awk 'NR > 1 {print $5, $9}'
