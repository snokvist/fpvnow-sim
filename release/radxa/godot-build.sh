#!/bin/bash
# godot-build.sh x86_64|arm64 JOBS: Godot 4.5.1's release template for a board without a desktop: off-screen, OpenGL ES, the modules the game needs.
# As it is used on the PC that builds it, so far: this file in a folder with godot-4.5.1-stable/ (Godot's own source archive, godot-offscreen.patch
# applied with patch -p1), venv/ (SCons) and, for arm64, Arm's compiler (T, below).
A=$1; cd "$(dirname "$0")/godot-4.5.1-stable"; export TMPDIR=$HOME/.cache/fpvnow-tmp
X=(); [ "$A" = arm64 ] && { T=$HOME/.cache/aic8800-port/tc/bin/aarch64-none-linux-gnu-; X=(CC=${T}gcc CXX=${T}g++ AR=${T}ar RANLIB=${T}ranlib import_env_vars=PATH); }
M=(); for m in gdscript freetype text_server_fb godot_physics_3d godot_physics_2d; do M+=(module_${m}_enabled=yes); done
nice -n 19 ../venv/bin/scons platform=linuxbsd target=template_release arch=$A -j$2 x11=no wayland=no vulkan=no dbus=no speechd=no fontconfig=yes \
  modules_enabled_by_default=no "${M[@]}" debug_symbols=no lto=none "${X[@]}" > ../build-$A.log 2>&1; r=$?
echo "godot $A: $r"; grep -E 'error:|Error ' ../build-$A.log | head -8 | cut -c1-220; ls -l bin/*$A* 2>/dev/null
