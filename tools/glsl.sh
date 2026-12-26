#!/bin/sh
# Turns cat.metal into the GLSL that Linux and Windows use, so the drawing code exists only once.
set -e
cd "$(dirname "$0")/.."
{
cat <<'H'
#version 330 core
// Generated from cat.metal by tools/glsl.sh. Edit that file instead.
#define saturate(x) clamp(x, 0.0, 1.0)
#define atan2 atan
#define fmod mod
uniform vec4 u[64];
uniform int toys;
in vec2 spot;
out vec4 ink_out;
H
sed -E \
  -e '/^#include|^using namespace|^typedef|^struct Quad/d' \
  -e '/^vertex Quad/,/^}/d' \
  -e 's/^fragment float4 (cat|toy)\(.*\{/vec4 paint_\1() {/' \
  -e 's/in\.at/spot/' \
  -e 's/, Uniforms u\)/)/; s/, Uniforms u, /, /; s/, u, /, /g; s/, u\)/)/g' \
  -e 's/thread ([A-Za-z0-9]+)&/inout \1/g' \
  -e 's/^constant /const /' \
  -e 's/^( *)(const )?(float3?) ([a-z]+)\[([0-9])\] = \{(.*)\};/\1\3 \4[\5] = \3[\5](\6);/' \
  -e 's/float([234])x[234]/mat\1/g; s/float([234])/vec\1/g' cat.metal
echo 'void main() { ink_out = toys != 0 ? paint_toy() : paint_cat(); }'
} > assets/cat.glsl
