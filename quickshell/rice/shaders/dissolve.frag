#version 440
// Pixel-art dissolve between two synchronised wallpaper loops. Each ART pixel (not screen pixel) flips from A to
// B when `progress` passes its 8x8 Bayer threshold, so the change spreads as an ordered pattern over the whole
// picture: never a blend, never a hard cut. Both sources are sampled nearest (ShaderEffectSource smooth:false).
// `crop` (x, y, w, h in 0..1 of the clip) picks the part a screen shows: all of it on 16:9, a centred column on a
// vertical monitor. WallpaperLoop sizes it so every art pixel covers a whole number of screen pixels.
// Compile: /usr/lib/qt6/bin/qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o dissolve.frag.qsb dissolve.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;   // 0 = all A, 1 = all B
    vec2 grid;        // art-pixel grid, e.g. 512x288
    vec4 crop;        // shown part of the clip: x, y, w, h
};
layout(binding = 1) uniform sampler2D srcA;
layout(binding = 2) uniform sampler2D srcB;

float bayer8(ivec2 p) {
    int x = p.x & 7, y = p.y & 7, xy = x ^ y;
    int v = ((xy & 1) << 5) | ((x & 1) << 4) | ((xy & 2) << 2) | ((x & 2) << 1) | ((xy & 4) >> 1) | ((x & 4) >> 2);
    return (float(v) + 0.5) / 64.0;
}

void main() {
    vec2 uv = crop.xy + qt_TexCoord0 * crop.zw;
    ivec2 cell = ivec2(floor(uv * grid));
    vec2 st = (vec2(cell) + 0.25) / grid;  // inside the art pixel's first decoded texel (clip is 2x the grid), never on a seam
    vec4 a = texture(srcA, st);
    vec4 b = texture(srcB, st);
    fragColor = (progress > bayer8(cell) ? b : a) * qt_Opacity;
}
