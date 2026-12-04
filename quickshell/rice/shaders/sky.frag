#version 440
// Sky for the rice wallpaper: three-stop vertical gradient blended in OKLab (perceptually even,
// no muddy midpoints between forest and cream), a soft halo around the moon/sun, and triangular
// dither of ±1 shade so an 8-bit panel shows no banding.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o sky.frag.qsb sky.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 skyTop;       // sRGB colours
    vec4 skyMid;
    vec4 skyHorizon;
    vec4 orbColor;     // halo colour (opaque; Qt premultiplies alpha, so strength is separate)
    vec2 resolution;   // pixels
    vec2 orbPos;       // pixels
    float midPos;      // 0..1 down the screen
    float horizonPos;
    float orbRadius;   // pixels (halo extent)
    float orbStrength; // 0..1
};

vec3 toLinear(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 toSrgb(vec3 c)   { return mix(c * 12.92, 1.055 * pow(max(c, 0.0), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }

vec3 linToOklab(vec3 c) {
    float l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
    float m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
    float s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
    l = pow(max(l, 0.0), 1.0 / 3.0); m = pow(max(m, 0.0), 1.0 / 3.0); s = pow(max(s, 0.0), 1.0 / 3.0);
    return vec3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}
vec3 oklabToLin(vec3 c) {
    float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
    float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
    float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
    l = l * l * l; m = m * m * m; s = s * s * s;
    return vec3( 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}
vec3 lab(vec4 srgb) { return linToOklab(toLinear(srgb.rgb)); }

float hash(vec2 p) {
    p = fract(p * vec2(443.897, 441.423));
    p += dot(p, p.yx + 19.19);
    return fract((p.x + p.y) * p.x);
}

void main() {
    vec2 px = qt_TexCoord0 * resolution;
    float y = qt_TexCoord0.y;

    // smooth vertical blend in OKLab (smoothstep inside each band avoids visible kinks)
    vec3 c;
    if (y < midPos) {
        float k = smoothstep(0.0, 1.0, y / max(midPos, 1e-4));
        c = mix(lab(skyTop), lab(skyMid), k);
    } else {
        float k = smoothstep(0.0, 1.0, clamp((y - midPos) / max(horizonPos - midPos, 1e-4), 0.0, 1.0));
        c = mix(lab(skyMid), lab(skyHorizon), k);
    }
    vec3 lin = oklabToLin(c);

    // halo: soft exponential falloff, added in linear light
    float d = length(px - orbPos) / max(orbRadius, 1.0);
    float glow = orbStrength * exp(-d * d * 3.0);
    lin = mix(lin, toLinear(orbColor.rgb), clamp(glow, 0.0, 1.0));

    vec3 srgb = toSrgb(clamp(lin, 0.0, 1.0));

    // triangular-PDF dither, ±1 step of an 8-bit channel
    float n = hash(px) + hash(px + 17.31) - 1.0;
    srgb += n / 255.0;

    fragColor = vec4(srgb, 1.0) * qt_Opacity;
}
