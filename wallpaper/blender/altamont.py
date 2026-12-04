# Altamont Pass wallpaper: Hwy 205 heading west into the wind-turbine hills. Built procedurally in Blender (EEVEE).
# Run through render.sh (GPU pinned, 7 GB cap):
#   render.sh --season gold --elev 8 --az 250 --weather clear --out x.png [--res 2560x1440] [--samples 64] [--phase 0]
# World axes: camera looks +Y = WEST, +X = NORTH (to the camera's right), +Z up. Units: metres.
import bpy, bmesh, math, random, sys, argparse
from mathutils import Vector, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ap = argparse.ArgumentParser()
ap.add_argument("--season", default="gold", choices=["green", "turning", "gold"])   # Dec-Apr / May / Jun-Nov
ap.add_argument("--elev", type=float, default=8)
ap.add_argument("--az", type=float, default=250)
ap.add_argument("--weather", default="clear")
ap.add_argument("--out", default="/tmp/altamont.png")
ap.add_argument("--res", default="2560x1440")
ap.add_argument("--samples", type=int, default=64)
ap.add_argument("--seed", type=int, default=7)
ap.add_argument("--phase", type=float, default=0.0, help="rotor angle in degrees (animation)")
ap.add_argument("--pixel", type=int, default=5, help="8-bit look: render at res/N, small palette, NxN pixels (0 = off)")
ap.add_argument("--colors", type=int, default=40, help="palette size for the pixel look")
ap.add_argument("--dither", type=float, default=0.0, help="ordered-dither strength (0 = flat colour bands, 8-bit style)")
ap.add_argument("--clouds-t", type=float, default=0.0, help="cloud drift time in seconds (animation)")
ap.add_argument("--bands", type=int, default=12, help="light levels per surface (stepped pixel-art shading)")
ap.add_argument("--frames", type=int, default=1, help="frames to render (1 = still); >1 renders a seamless loop into --outdir")
ap.add_argument("--fps", type=int, default=12)
ap.add_argument("--loop", type=float, default=48.0, help="loop length in seconds")
ap.add_argument("--outdir", default="")
ap.add_argument("--traffic", type=float, default=0.0, help="traffic time offset in seconds (animation)")
ap.add_argument("--key", default="", help="time-of-day keyframe: dawn morning day afternoon golden dusk night (sets --elev/--az)")
ap.add_argument("--dim", type=float, default=0.8, help="overall brightness (eye comfort)")
A = ap.parse_args(argv)
# Keyframes along a Central California day (sun elevation, azimuth). Camera looks west, so morning sun is behind it.
KEYS = {"dawn": (-2.5, 112), "morning": (13, 125), "day": (30, 185), "afternoon": (18, 225),
        "golden": (9, 238), "dusk": (-2.5, 248), "night": (-25, 250)}
if A.key:
    A.elev, A.az = KEYS[A.key]
NIGHT = A.elev < -6
WEATHER = {"partly": "clear", "cloudy": "overcast", "drizzle": "rain", "storm": "rain", "snow": "overcast"}.get(A.weather, A.weather)
A.weather = WEATHER
random.seed(A.seed)

def hexc(h, a=1.0):
    h = h.lstrip("#"); c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple((x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c) + (a,)

SEASON = {
    "green":   dict(median="#4b6534", grass="#5f7f3e", grass2="#86a052", slope="#6b6a3c", oak="#2f4527", oak2="#3f5a30"),
    "turning": dict(median="#6b6c3a", grass="#8d9650", grass2="#b9ad62", slope="#8a6f45", oak="#33482a", oak2="#465c33"),
    "gold":    dict(near="#557a36", near2="#7d9a4a", median="#5a7238", grass="#a88a52", grass2="#cdb27c", slope="#7d6a4c", oak="#34452b", oak2="#4a5a36"),
}
S = SEASON[A.season]

# ------------------------------------------------------------------ scene + render settings
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
    try: sc.render.engine = eng; break
    except TypeError: pass
w, h = map(int, A.res.split("x"))
FULL_W, FULL_H = w, h
if A.pixel > 1:
    w, h = w // A.pixel, h // A.pixel
    sc.render.filter_size = 0.9          # smooth at low res; the palette pass makes edges crisp (filter 0 broke thin lines into dots)
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, 100
sc.render.image_settings.file_format = "PNG"
RAW = A.out[:-4] + ".raw.png" if A.pixel > 1 else A.out
sc.render.filepath = RAW
sc.render.film_transparent = A.pixel > 1     # sky is painted in the pixel pass
sc.render.image_settings.color_mode = "RGBA"
sc.eevee.taa_render_samples = A.samples
for attr, val in (("use_shadows", True), ("use_raytracing", True), ("shadow_ray_count", 2), ("shadow_step_count", 8)):
    try: setattr(sc.eevee, attr, val)
    except AttributeError: pass
try: sc.view_settings.view_transform = "AgX"; sc.view_settings.look = "AgX - Medium High Contrast"
except TypeError: pass
sc.view_settings.exposure = -1.2          # keep gold grass gold (AgX desaturates bright values toward cream)

def nodes_mat(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear(); return m, nt

def setin(node, names, val):
    for n in names if isinstance(names, (list, tuple)) else [names]:
        if n in node.inputs: node.inputs[n].default_value = val; return

HAZE_D = {"clear": 9000, "partly": 7000, "overcast": 4000, "fog": 500, "rain": 2500}.get(A.weather, 8000)
def aerial(nt, shader_out, haze_rgba, dist=None):
    cam = nt.nodes.new("ShaderNodeCameraData")
    div = nt.nodes.new("ShaderNodeMath"); div.operation = "DIVIDE"; div.inputs[1].default_value = -(dist or HAZE_D)
    nt.links.new(cam.outputs["View Distance"], div.inputs[0])
    ex = nt.nodes.new("ShaderNodeMath"); ex.operation = "EXPONENT"; nt.links.new(div.outputs[0], ex.inputs[0])
    inv = nt.nodes.new("ShaderNodeMath"); inv.operation = "SUBTRACT"; inv.inputs[0].default_value = 1.0; nt.links.new(ex.outputs[0], inv.inputs[1])
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Color"].default_value = haze_rgba
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(inv.outputs[0], mix.inputs[0]); nt.links.new(shader_out, mix.inputs[1]); nt.links.new(em.outputs[0], mix.inputs[2])
    return mix.outputs[0]

# ------------------------------------------------------------------ sun + sky
el, azr = math.radians(A.elev), math.radians(A.az)
# azimuth from north, clockwise: north = +X, east = -Y, west = +Y
sun_vec = Vector((math.cos(azr) * math.cos(el), -math.sin(azr) * math.cos(el), math.sin(el)))
sund = bpy.data.lights.new("Sun", "SUN")
sund.angle = math.radians(10 if A.weather in ("clear", "partly") else 25)   # feathered shadow edges
day = max(0.0, min(1.0, (A.elev + 4) / 14))
warm = max(0.0, min(1.0, 1 - (A.elev - 2) / 22))
sund.color = tuple(a * (1 - warm) + b * warm for a, b in zip((1.0, 0.97, 0.92), (1.0, 0.70, 0.45)))
sund.energy = 4.0 * day * {"clear": 1, "partly": 0.85, "overcast": 0.25, "fog": 0.3, "rain": 0.18}.get(A.weather, 1)
so = bpy.data.objects.new("Sun", sund); sc.collection.objects.link(so)
MOON_VEC = Vector((math.cos(math.radians(150)) * math.cos(math.radians(38)), -math.sin(math.radians(150)) * math.cos(math.radians(38)), math.sin(math.radians(38))))
if NIGHT:
    ml = bpy.data.lights.new("Moon", "SUN"); ml.angle = math.radians(3); ml.color = (0.62, 0.72, 1.0)
    ml.energy = 1.4 * {"clear": 1, "overcast": 0.35, "fog": 0.5, "rain": 0.25}.get(A.weather, 1)
    mo = bpy.data.objects.new("Moon", ml); sc.collection.objects.link(mo)
    mo.rotation_euler = (-MOON_VEC).to_track_quat("-Z", "Y").to_euler()
so.rotation_euler = (-sun_vec).to_track_quat("-Z", "Y").to_euler()

wd = bpy.data.worlds.new("World"); sc.world = wd; wd.use_nodes = True
wn = wd.node_tree; wn.nodes.clear()
sky = wn.nodes.new("ShaderNodeTexSky")
for t in ("MULTIPLE_SCATTERING", "NISHITA"):
    try: sky.sky_type = t; break
    except TypeError: pass
sky.sun_elevation = max(el, math.radians(-8))
# Blender's sky: sun_rotation 0 points the sun along +X... rotate so it matches sun_vec in the XY plane
sky.sun_rotation = math.atan2(sun_vec.y, sun_vec.x) % (2 * math.pi)
try: sky.sun_disc = A.weather in ("clear", "partly")
except AttributeError: pass
for attr, v in (("air_density", 1.0), ("dust_density", 1.8 if A.season == "gold" else 1.0), ("ozone_density", 1.0), ("altitude", 150)):
    try: setattr(sky, attr, v)
    except AttributeError: pass
bg = wn.nodes.new("ShaderNodeBackground")
grey = {"clear": 0, "partly": 0.15, "overcast": 0.75, "fog": 0.7, "rain": 0.85}.get(A.weather, 0)
mixc = wn.nodes.new("ShaderNodeMix"); mixc.data_type = "RGBA"; mixc.inputs[0].default_value = grey
wn.links.new(sky.outputs["Color"], mixc.inputs[6]); mixc.inputs[7].default_value = hexc("#9aa3a6") if day > 0.3 else hexc("#2a3040")
# camera sees a painted sunset gradient (8-bit references); lighting still comes from the physical sky
lp = wn.nodes.new("ShaderNodeLightPath")
tcw = wn.nodes.new("ShaderNodeTexCoord"); sepw = wn.nodes.new("ShaderNodeSeparateXYZ"); wn.links.new(tcw.outputs["Generated"], sepw.inputs[0])
grad = wn.nodes.new("ShaderNodeValToRGB"); gr_ = grad.color_ramp
SKY_STOPS = {"day":  [(0.0, "#f4d29a"), (0.06, "#f2b880"), (0.16, "#c9a6b8"), (0.35, "#7f95c0"), (1.0, "#5b6fa8")],
             "dusk": [(0.0, "#ffe19a"), (0.05, "#fbbf6e"), (0.13, "#f19478"), (0.24, "#d77b95"), (0.4, "#9d73ab"), (0.75, "#5d5490"), (1.0, "#3a3670")]}["dusk" if A.elev < 14 else "day"]
gr_.elements[0].position, gr_.elements[0].color = SKY_STOPS[0][0], hexc(SKY_STOPS[0][1])
gr_.elements[1].position, gr_.elements[1].color = SKY_STOPS[-1][0], hexc(SKY_STOPS[-1][1])
for pos, col in SKY_STOPS[1:-1]:
    e = gr_.elements.new(pos); e.color = hexc(col)
wn.links.new(sepw.outputs["Z"], grad.inputs[0])
camsky = wn.nodes.new("ShaderNodeMix"); camsky.data_type = "RGBA"
wn.links.new(lp.outputs["Is Camera Ray"], camsky.inputs[0])
wn.links.new(mixc.outputs[2], camsky.inputs[6]); wn.links.new(grad.outputs[0], camsky.inputs[7])
wn.links.new(camsky.outputs[2], bg.inputs["Color"])
strength_mix = wn.nodes.new("ShaderNodeMix"); strength_mix.data_type = "FLOAT"
wn.links.new(lp.outputs["Is Camera Ray"], strength_mix.inputs[0])
strength_mix.inputs[2].default_value = 0.42 * (0.25 + 0.75 * day) + 0.02     # lighting
strength_mix.inputs[3].default_value = 2.1                                  # what the camera sees
wn.links.new(strength_mix.outputs[0], bg.inputs["Strength"])
# per-keyframe exposure (golden hour was the reference; midday is far brighter, twilight far darker)
KEY_NOW = A.key or ("night" if NIGHT else "dusk" if A.elev < 1 else "golden" if A.elev < 16 else "day")
sc.view_settings.exposure = {"day": -1.8, "afternoon": -1.65, "morning": -1.5, "golden": -1.2,
                             "dawn": -0.2, "dusk": -0.2, "night": 0.3}[KEY_NOW] + (0.35 if A.weather in ("overcast", "rain") else 0)
# after sunset the physical sky goes black: light the land with a soft sky-coloured fill instead
if A.elev < 1:
    fill = {"dawn": "#7f88a8", "dusk": "#8a8299", "night": "#33405e"}.get(KEY_NOW, "#7f88a8")
    mixc.inputs[0].default_value = 1.0; mixc.inputs[7].default_value = hexc(fill)
    strength_mix.inputs[2].default_value = 0.55 if not NIGHT else 0.4
out = wn.nodes.new("ShaderNodeOutputWorld"); wn.links.new(bg.outputs[0], out.inputs["Surface"])
haze = [0.66 * (1 - warm) + 0.90 * warm, 0.72 * (1 - warm) + 0.72 * warm, 0.82 * (1 - warm) + 0.66 * warm]
haze = [c * (0.25 + 0.75 * day) for c in haze]
if A.weather == "fog": haze = [0.80 * (0.4 + 0.6 * day)] * 3
HAZE = tuple(haze) + (1.0,)
if A.pixel > 1 and A.weather != "fog":
    HAZE = tuple(c * 1.5 * (0.35 + 0.65 * day) for c in hexc("#f3cf9c")[:3]) + (1.0,)
if NIGHT:
    HAZE = (0.018, 0.024, 0.045, 1.0)   # cool night air
elif A.pixel > 1 and A.weather == "clear" and A.key in ("day", "morning", "afternoon"):
    HAZE = tuple(c * 1.5 for c in hexc("#c4d3dc")[:3]) + (1.0,)   # cool daytime haze (warm only near sunset)

# ------------------------------------------------------------------ the road (defined first: the land is shaped around it)
# Hwy 205: a modern divided freeway. Starts at the camera's feet, S-curves along the valley floor,
# then climbs into the pass left of centre. Centreline = Catmull-Rom through these (x, y) points.
ROAD_PTS = [(0, -200), (0, -40), (-3, 110), (-22, 300), (-70, 520), (-150, 760), (-190, 1050),
            (-150, 1350), (-190, 1750), (-330, 2300), (-560, 3300), (-760, 4600), (-860, 5600)]
def road_x(y):
    P = ROAD_PTS
    if y <= P[1][1]: return P[1][0]
    for i in range(1, len(P) - 2):
        (x0, y0), (x1, y1), (x2, y2), (x3, y3) = P[i - 1], P[i], P[i + 1], P[i + 2]
        if y1 <= y <= y2:
            t = (y - y1) / (y2 - y1)
            return 0.5 * ((2 * x1) + (-x0 + x2) * t + (2 * x0 - 5 * x1 + 4 * x2 - x3) * t * t + (-x0 + 3 * x1 - 3 * x2 + x3) * t ** 3)
    return P[-2][0]
ROAD_HALF = 18.0          # 2 x (shoulder + 2 lanes + shoulder) around a 14 m planted median
MEDIAN_HALF = 7.0
PASS = Vector((road_x(4600), 4600))

# ------------------------------------------------------------------ terrain height field
def fbm(x, y, oct=5, scale=1 / 900.0, seed=0.0):
    s, amp, f = 0.0, 1.0, scale
    for _ in range(oct):
        s += amp * noise.noise(Vector((x * f, y * f, seed))); amp *= 0.5; f *= 2.03
    return s

def smooth(e0, e1, v):
    t = max(0.0, min(1.0, (v - e0) / (e1 - e0))); return t * t * (3 - 2 * t)

def billow(x, y, oct=4, scale=1 / 520.0, seed=5.0):
    s, amp, f, tot = 0.0, 1.0, scale, 0.0
    for o in range(oct):
        s += amp * abs(noise.noise(Vector((x * f, y * f, seed + o * 1.7)))); tot += amp; amp *= 0.5; f *= 2.1
    return s / tot

def raw_h(x, y):
    """Knolls everywhere (rounded tops, creased gullies), growing into the Altamont ridges with distance;
    a saddle where the freeway crosses."""
    rise = smooth(120, 2600, y)
    knolls = billow(x, y)                                         # 0 in the creases, ~0.6 on the domes
    ridge = 170 + 140 * fbm(x, y, 2, 1 / 3200.0, 3.0)
    hgt = (28 + rise * 230) * knolls * 1.6 + rise * ridge
    dpass = math.hypot(x - PASS.x, (y - PASS.y) * 0.6)
    hgt -= 200 * math.exp(-(dpass / 1200) ** 2) * rise
    return max(hgt, 0.0)

def road_z(y):
    # gentle grade: low-pass of the land along the centreline (freeways cut and fill)
    return sum(raw_h(road_x(y + d), y + d) for d in (-160, -60, 0, 60, 160)) / 5 * 0.7

def land_h(x, y):
    hgt = raw_h(x, y)
    dx = abs(x - road_x(y))
    if dx < ROAD_HALF + 60 and y > -50:
        k = smooth(ROAD_HALF + 60, ROAD_HALF + 4, dx)            # cut/fill embankment
        hgt = hgt * (1 - k) + (road_z(y) - 0.3) * k
    # cut bank on the right of the near road (photo 1): a steep shaded face with the fence on top
    ds = x - road_x(y)
    if ds > 0 and -60 < y < 260:
        hgt += 9 * smooth(ROAD_HALF + 4, ROAD_HALF + 26, ds) * (1 - smooth(90, 260, y)) * smooth(-60, -20, y)
    return hgt

# grid: rows spaced densely near the camera, sparse far; columns widen with distance (only what the lens sees)
def build_land(name, mat, nrows=420, ncols=320, ymax=14000):
    bm = bmesh.new(); rows = []
    for i in range(nrows):
        y = -40 + (i / (nrows - 1)) ** 2.2 * ymax
        half = 120 + y * 1.25
        row = []
        for j in range(ncols):
            x = -half + 2 * half * j / (ncols - 1)
            row.append(bm.verts.new((x, y, land_h(x, y))))
        rows.append(row)
    for i in range(nrows - 1):
        for j in range(ncols - 1):
            bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = True
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob); return ob

def mat_grass(name):
    """Hillside grass: broad patches, cattle-trail/darker folds via slope, warm on sun-facing slopes."""
    m, nt = nodes_mat(name)
    tc = nt.nodes.new("ShaderNodeTexCoord"); geo = nt.nodes.new("ShaderNodeNewGeometry")
    big = nt.nodes.new("ShaderNodeTexNoise"); big.inputs["Scale"].default_value = 0.0015; setin(big, "Detail", 5)
    fine = nt.nodes.new("ShaderNodeTexNoise"); fine.inputs["Scale"].default_value = 0.025; setin(fine, "Detail", 8)
    for n in (big, fine): nt.links.new(tc.outputs["Object"], n.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB"); cr = ramp.color_ramp; cr.interpolation = "EASE"
    cr.elements[0].position = 0.38; cr.elements[0].color = hexc(S["grass"])
    cr.elements[1].position = 0.64; cr.elements[1].color = hexc(S["grass2"])
    nt.links.new(big.outputs["Fac"], ramp.inputs[0])
    gramp = nt.nodes.new("ShaderNodeValToRGB"); gc = gramp.color_ramp; gc.interpolation = "EASE"
    gc.elements[0].position = 0.38; gc.elements[0].color = hexc(S.get("near", "#557a36"))
    gc.elements[1].position = 0.64; gc.elements[1].color = hexc(S.get("near2", "#7a9a48"))
    nt.links.new(big.outputs["Fac"], gramp.inputs[0])
    camd = nt.nodes.new("ShaderNodeCameraData")
    dfac = nt.nodes.new("ShaderNodeMapRange"); dfac.interpolation_type = "SMOOTHSTEP"
    dfac.inputs["From Min"].default_value = 40; dfac.inputs["From Max"].default_value = 1400
    nt.links.new(camd.outputs["View Distance"], dfac.inputs["Value"])
    dmix = nt.nodes.new("ShaderNodeMix"); dmix.data_type = "RGBA"
    nt.links.new(dfac.outputs["Result"], dmix.inputs[0]); nt.links.new(gramp.outputs[0], dmix.inputs[6]); nt.links.new(ramp.outputs[0], dmix.inputs[7])
    ramp = dmix
    # steeper ground -> slope colour
    sep = nt.nodes.new("ShaderNodeSeparateXYZ"); nt.links.new(geo.outputs["Normal"], sep.inputs[0])
    st = nt.nodes.new("ShaderNodeMapRange"); st.inputs["From Min"].default_value = 0.97; st.inputs["From Max"].default_value = 0.82
    nt.links.new(sep.outputs["Z"], st.inputs["Value"])
    ms = nt.nodes.new("ShaderNodeMix"); ms.data_type = "RGBA"
    nt.links.new(st.outputs["Result"], ms.inputs[0]); nt.links.new(ramp.outputs[2], ms.inputs[6]); ms.inputs[7].default_value = hexc(S["slope"])
    # cattle trails: faint level contour lines on the slopes (the Altamont hills are terraced by them)
    sepo = nt.nodes.new("ShaderNodeSeparateXYZ"); nt.links.new(tc.outputs["Object"], sepo.inputs[0])
    wob = nt.nodes.new("ShaderNodeTexNoise"); wob.inputs["Scale"].default_value = 0.004
    nt.links.new(tc.outputs["Object"], wob.inputs["Vector"])
    zw = nt.nodes.new("ShaderNodeMath"); zw.operation = "MULTIPLY_ADD"; zw.inputs[1].default_value = 9.0
    nt.links.new(wob.outputs["Fac"], zw.inputs[0]); nt.links.new(sepo.outputs["Z"], zw.inputs[2])
    stripe = nt.nodes.new("ShaderNodeMath"); stripe.operation = "PINGPONG"; stripe.inputs[1].default_value = 3.5
    nt.links.new(zw.outputs[0], stripe.inputs[0])
    sline = nt.nodes.new("ShaderNodeMath"); sline.operation = "LESS_THAN"; sline.inputs[1].default_value = 0.45
    nt.links.new(stripe.outputs[0], sline.inputs[0])
    slope_m = nt.nodes.new("ShaderNodeMapRange"); slope_m.inputs["From Min"].default_value = 0.985; slope_m.inputs["From Max"].default_value = 0.9
    nt.links.new(sep.outputs["Z"], slope_m.inputs["Value"])
    trail = nt.nodes.new("ShaderNodeMath"); trail.operation = "MULTIPLY"
    nt.links.new(sline.outputs[0], trail.inputs[0]); nt.links.new(slope_m.outputs["Result"], trail.inputs[1])
    trail_s = nt.nodes.new("ShaderNodeMath"); trail_s.operation = "MULTIPLY"; trail_s.inputs[1].default_value = 0.22
    nt.links.new(trail.outputs[0], trail_s.inputs[0])
    mott = nt.nodes.new("ShaderNodeMix"); mott.data_type = "RGBA"; mott.blend_type = "MULTIPLY"; mott.inputs[0].default_value = 0.25
    gr = nt.nodes.new("ShaderNodeMapRange"); gr.inputs["To Min"].default_value = 0.8; gr.inputs["To Max"].default_value = 1.12
    nt.links.new(fine.outputs["Fac"], gr.inputs["Value"])
    dark = nt.nodes.new("ShaderNodeMix"); dark.data_type = "RGBA"; dark.blend_type = "MULTIPLY"
    nt.links.new(trail_s.outputs[0], dark.inputs[0]); nt.links.new(ms.outputs[2], dark.inputs[6]); dark.inputs[7].default_value = (0.55, 0.5, 0.45, 1)
    nt.links.new(dark.outputs[2], mott.inputs[6]); nt.links.new(gr.outputs["Result"], mott.inputs[7])
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled"); setin(bs, "Roughness", 0.95); setin(bs, ["Specular IOR Level", "Specular"], 0.08)
    nt.links.new(mott.outputs[2], bs.inputs["Base Color"])
    o = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(aerial(nt, bs.outputs[0], HAZE), o.inputs["Surface"])
    return m

def mat_basic(name, col, rough=0.9, metal=0.0, haze_d=None):
    m, nt = nodes_mat(name)
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled"); bs.inputs["Base Color"].default_value = hexc(col)
    setin(bs, "Roughness", rough); setin(bs, "Metallic", metal)
    o = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(aerial(nt, bs.outputs[0], HAZE, haze_d), o.inputs["Surface"])
    return m

build_land("land", mat_grass("grass"))

# far ridge behind the pass (Diablo Range / Mt Diablo direction): soft blue silhouette
def far_ridge(name, dist, height, mat, seed):
    bm = bmesh.new(); top, bot = [], []; n = 200; L = dist * 3.2
    for i in range(n + 1):
        x = -L / 2 + L * i / n
        hh = height * (0.6 + 0.4 * noise.noise(Vector((x / 9000, seed, 0)))) * (0.8 + 0.2 * math.sin(i / n * 3 + seed))
        top.append(bm.verts.new((x, dist, hh))); bot.append(bm.verts.new((x, dist, -100)))
    for i in range(n): bm.faces.new((bot[i], bot[i + 1], top[i + 1], top[i]))
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(mat)
    sc.collection.objects.link(bpy.data.objects.new(name, me))
far_ridge("diablo", 30000, 1250, mat_basic("farblue", "#6c7898", 1.0, haze_d=HAZE_D * 4), 2.0)

# ------------------------------------------------------------------ highway ribbon with markings
def mat_road(name):
    m, nt = nodes_mat(name)
    uv = nt.nodes.new("ShaderNodeUVMap"); sep = nt.nodes.new("ShaderNodeSeparateXYZ"); nt.links.new(uv.outputs[0], sep.inputs[0])
    def band(c, hw):
        d = nt.nodes.new("ShaderNodeMath"); d.operation = "SUBTRACT"; d.inputs[1].default_value = c
        nt.links.new(sep.outputs["X"], d.inputs[0])
        a = nt.nodes.new("ShaderNodeMath"); a.operation = "ABSOLUTE"; nt.links.new(d.outputs[0], a.inputs[0])
        lt = nt.nodes.new("ShaderNodeMath"); lt.operation = "LESS_THAN"; lt.inputs[1].default_value = hw
        nt.links.new(a.outputs[0], lt.inputs[0]); return lt.outputs[0]
    def add(a, b):
        n = nt.nodes.new("ShaderNodeMath"); n.operation = "MAXIMUM"; nt.links.new(a, n.inputs[0]); nt.links.new(b, n.inputs[1]); return n.outputs[0]
    def mul(a, b):
        n = nt.nodes.new("ShaderNodeMath"); n.operation = "MULTIPLY"; nt.links.new(a, n.inputs[0]); nt.links.new(b, n.inputs[1]); return n.outputs[0]
    # dashes every 12 m (v is in metres)
    md = nt.nodes.new("ShaderNodeMath"); md.operation = "MODULO"; md.inputs[1].default_value = 12.0; nt.links.new(sep.outputs["Y"], md.inputs[0])
    dash = nt.nodes.new("ShaderNodeMath"); dash.operation = "LESS_THAN"; dash.inputs[1].default_value = 3.0; nt.links.new(md.outputs[0], dash.inputs[0])
    # u across the 36 m ribbon. Each carriageway: white solid outer edge, dashed white lane line,
    # yellow solid inner (median-side) edge -- the US freeway standard.
    W = 2 * ROAD_HALF; u = lambda off: (off + ROAD_HALF) / W; lw = 0.16 / W
    white = add(add(band(u(-17.2), lw), band(u(17.2), lw)), mul(add(band(u(-12.4), lw), band(u(12.4), lw)), dash.outputs[0]))
    yellow = add(band(u(-7.6), lw), band(u(7.6), lw))
    median = band(0.5, MEDIAN_HALF / W)
    asphalt = nt.nodes.new("ShaderNodeTexNoise"); asphalt.inputs["Scale"].default_value = 0.5
    ar = nt.nodes.new("ShaderNodeValToRGB"); ar.color_ramp.elements[0].color = hexc("#2f3134"); ar.color_ramp.elements[1].color = hexc("#3c3e42")
    nt.links.new(asphalt.outputs["Fac"], ar.inputs[0])
    m1 = nt.nodes.new("ShaderNodeMix"); m1.data_type = "RGBA"; nt.links.new(median, m1.inputs[0])
    nt.links.new(ar.outputs[0], m1.inputs[6]); m1.inputs[7].default_value = hexc(S["median"])
    m2 = nt.nodes.new("ShaderNodeMix"); m2.data_type = "RGBA"; nt.links.new(white, m2.inputs[0])
    nt.links.new(m1.outputs[2], m2.inputs[6]); m2.inputs[7].default_value = hexc("#f2f0ea")
    m3 = nt.nodes.new("ShaderNodeMix"); m3.data_type = "RGBA"; nt.links.new(yellow, m3.inputs[0])
    nt.links.new(m2.outputs[2], m3.inputs[6]); m3.inputs[7].default_value = hexc("#e8b830")
    m2 = m3
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled"); setin(bs, "Roughness", 0.8)
    nt.links.new(m2.outputs[2], bs.inputs["Base Color"])
    o = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(aerial(nt, bs.outputs[0], HAZE), o.inputs["Surface"])
    return m

def build_road():
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new(); pts = []; ys = []
    y = -60.0
    while y < 5500:
        ys.append(y); y += 1.5 if y < 300 else (6.0 if y < 1500 else 25.0)
    vdist = 0.0; prev = None
    for y in ys:
        x = road_x(y); z = road_z(y) + 0.05
        nx = road_x(y + 1) - x; tang = Vector((nx, 1, 0)).normalized(); side = Vector((tang.y, -tang.x, 0))
        c = Vector((x, y, z))
        if prev is not None: vdist += (c - prev).length
        prev = c
        pts.append((bm.verts.new(c - side * ROAD_HALF), bm.verts.new(c + side * ROAD_HALF), vdist))
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        f = bm.faces.new((a[0], a[1], b[1], b[0]))
        for l, uvc in zip(f.loops, ((0, a[2]), (1, a[2]), (1, b[2]), (0, b[2]))): l[uvl].uv = uvc
    me = bpy.data.meshes.new("road"); bm.to_mesh(me); bm.free(); me.materials.append(mat_road("road"))
    sc.collection.objects.link(bpy.data.objects.new("road", me))
build_road()

M_POST = mat_basic("post", "#4e3f31", 0.9)
M_WIRE = mat_basic("wire", "#2a2622", 0.6)
bm_all = bmesh.new(); prev = None; wire_pts = []
y = -40.0
while y < 900:
    side = Vector((1, -(road_x(y + 1) - road_x(y)), 0)).normalized()
    p = Vector((road_x(y), y, 0)) + side * (ROAD_HALF + 22)
    z = land_h(p.x, p.y)
    bmesh.ops.create_cube(bm_all, size=1.0, matrix=__import__("mathutils").Matrix.LocRotScale(Vector((p.x, p.y, z + 0.6)), None, Vector((0.12, 0.12, 1.2))))
    wire_pts.append(Vector((p.x, p.y, z + 1.05)))
    y += 5.0 + y * 0.01
me = bpy.data.meshes.new("fence"); bm_all.to_mesh(me); bm_all.free(); me.materials.append(M_POST)
sc.collection.objects.link(bpy.data.objects.new("fence", me))
cu = bpy.data.curves.new("wire", "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = 0.035
for dz in (0.0, -0.4):
    spl = cu.splines.new("POLY"); spl.points.add(len(wire_pts) - 1)
    for i, wp in enumerate(wire_pts): spl.points[i].co = (wp.x, wp.y, wp.z + dz, 1)
cu.materials.append(M_WIRE); sc.collection.objects.link(bpy.data.objects.new("wire", cu))

# ------------------------------------------------------------------ power line: lattice pylons across the hills (photo 2)
M_STEEL = mat_basic("steel", "#8e9398", 0.5, 0.6)
def pylon_mesh():
    bm = bmesh.new(); H = 42.0
    for sx in (-1, 1):
        for sy in (-1, 1):
            a = Vector((sx * 5.0, sy * 5.0, 0)); b = Vector((sx * 0.9, sy * 0.9, H))
            v = b - a; mid = (a + b) / 2
            bmesh.ops.create_cube(bm, size=1.0, matrix=__import__("mathutils").Matrix.LocRotScale(mid, v.to_track_quat("Z", "Y"), Vector((0.35, 0.35, v.length))))
    for z, half in ((H * 0.72, 9.0), (H * 0.9, 6.5)):
        bmesh.ops.create_cube(bm, size=1.0, matrix=__import__("mathutils").Matrix.LocRotScale(Vector((0, 0, z)), None, Vector((half * 2, 0.6, 0.6))))
    for z in (H * 0.25, H * 0.5):       # bracing bands
        bmesh.ops.create_cube(bm, size=1.0, matrix=__import__("mathutils").Matrix.LocRotScale(Vector((0, 0, z)), None, Vector((8.0 - z / H * 7, 8.0 - z / H * 7, 0.3))))
    me = bpy.data.meshes.new("pylon"); bm.to_mesh(me); bm.free(); me.materials.append(M_STEEL); return me, H
PYLON, PY_H = pylon_mesh()
line_a, line_b = Vector((-1500, 700)), Vector((900, 2300))
tops = []
for i in range(9):
    q = line_a.lerp(line_b, i / 8)
    z = land_h(q.x, q.y)
    ob = bpy.data.objects.new("pylon", PYLON); ob.location = (q.x, q.y, z - 0.5)
    d = line_b - line_a; ob.rotation_euler = (0, 0, math.atan2(-d.x, d.y)); sc.collection.objects.link(ob)
    ob.scale = (1.6, 1.6, 1.6)          # read as a pylon at 320 px wide
    tops.append((Vector((q.x, q.y, z)), ob.rotation_euler.z))
cu = bpy.data.curves.new("lines", "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = 0.6
for arm in (-9.0, -6.5, 6.5, 9.0):
    zarm = PY_H * 1.6 * (0.72 if abs(arm) > 8 else 0.9); arm *= 1.6
    for (p0, r0), (p1, r1) in zip(tops, tops[1:]):
        spl = cu.splines.new("POLY"); n = 16; spl.points.add(n)
        for k in range(n + 1):
            t = k / n
            a0 = p0 + Vector((math.cos(r0) * arm, math.sin(r0) * arm, zarm)); a1 = p1 + Vector((math.cos(r1) * arm, math.sin(r1) * arm, zarm))
            pt = a0.lerp(a1, t); pt.z -= 9.0 * 4 * t * (1 - t)          # catenary sag
            spl.points[k].co = (pt.x, pt.y, pt.z, 1)
cu.materials.append(mat_basic("cable", "#2b2e31", 0.5)); sc.collection.objects.link(bpy.data.objects.new("lines", cu))

# ------------------------------------------------------------------ wind turbines# ------------------------------------------------------------------ wind turbines on the ridgelines
M_WHITE = mat_basic("turbine", "#f4f1ea", 0.45, haze_d=HAZE_D * 1.4)  # far turbines fade a little: depth cue
def add_mesh(name, bm, mat, loc=(0, 0, 0)):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(mat)
    for p in me.polygons: p.use_smooth = True
    ob = bpy.data.objects.new(name, me); ob.location = loc; return ob

HFOV = 2 * math.atan(18 / 26.0)
def px_metres(dist): return dist * 2 * math.tan(HFOV / 2) / max(1, (FULL_W // A.pixel if A.pixel > 1 else FULL_W))
ROTORS = []          # (rotor object, start angle, whole turns per loop)
def make_turbine(dist, rr):
    """Modern 3-blade turbine, hub 80 m, rotor radius 46 m. Blades/tower thicken only as much as needed to stay
    >= ~1 px at this distance (uniform chunkiness made far turbines look too big)."""
    pm = px_metres(dist) if A.pixel > 1 else 0
    k_bl = max(1.0, 1.5 * pm / 2.0); k_tw = max(1.0, 1.2 * pm / 4.6)   # mean blade width ~1.5 px at any distance
    parts = []
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=2.3 * k_tw, radius2=1.4 * k_tw, depth=80)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, 40)); parts.append(add_mesh("tower", bm, M_WHITE))
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, verts=bm.verts, vec=(3.2 * k_tw, 11, 3.6 * k_tw)); bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 3, 81.5))
    parts.append(add_mesh("nacelle", bm, M_WHITE))
    rotor = bpy.data.objects.new("rotor", None); rotor.location = (0, -3.0, 81.5)
    phase0 = rr.uniform(0, 2 * math.pi / 3); turns = max(1, round(A.loop / rr.uniform(3.6, 5.6)))
    rotor.rotation_euler = (0, phase0 + math.radians(A.phase), 0); parts.append(rotor)
    ROTORS.append((rotor, phase0, turns))
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=2.0 * k_tw)
    bmesh.ops.scale(bm, verts=bm.verts, vec=(1, 1.6, 1))
    hub = add_mesh("hub", bm, M_WHITE); hub.parent = rotor; parts.append(hub)
    for k in range(3):
        bm = bmesh.new(); n = 10; vs = []
        for i in range(n + 1):
            t = i / n; r = 2 + 44 * t; chord = (3.2 * (1 - t) ** 0.8 + 0.5 if t > 0.12 else 1.6 + 12 * t) * k_bl
            tw = math.radians(14 * (1 - t))
            a = Vector((-chord * 0.3 * math.cos(tw), -chord * 0.3 * math.sin(tw), r))
            b = Vector((chord * 0.7 * math.cos(tw), chord * 0.7 * math.sin(tw), r))
            vs.append((bm.verts.new(a), bm.verts.new(b)))
        for i in range(n): bm.faces.new((vs[i][0], vs[i][1], vs[i + 1][1], vs[i + 1][0]))
        bl = add_mesh(f"blade{k}", bm, M_WHITE); bl.parent = rotor
        bl.rotation_euler = (0, math.radians(120 * k), 0); parts.append(bl)
    return parts
holder = bpy.data.collections.new("lib")

CAM_XY = (road_x(-30) + 2.0, -30.0); CAM_Z = road_z(-30) + 3.4   # on the median, looking up the freeway
CAM_YAW = math.atan2(-(road_x(1400) - CAM_XY[0]), 1400 - CAM_XY[1]) - math.radians(3)
def visible(x, y, z):
    """True if the point (x, y, z) is not hidden by the land between it and the camera."""
    for i in range(1, 60):
        t = i / 60
        px, py = CAM_XY[0] + (x - CAM_XY[0]) * t, CAM_XY[1] + (y - CAM_XY[1]) * t
        if land_h(px, py) > CAM_Z + (z - CAM_Z) * t + 1: return False
    return True

# crests: sample the land and keep local maxima across a 120 m neighbourhood, spaced >= 280 m apart
cands = []
for _ in range(20000):
    y = random.uniform(380, 6000); half = 60 + y * 0.9
    x = random.uniform(-half, half)
    if abs(x - road_x(y)) < 220: continue
    hh = land_h(x, y)
    if hh < 40: continue
    ang = math.atan2(-(x - CAM_XY[0]), y - CAM_XY[1]) - CAM_YAW
    if abs(ang) > math.radians(31): continue          # inside the frame (26 mm lens: +-34 deg)
    if not visible(x, y, hh + 45): continue          # at least the upper tower and rotor show
    if all(hh >= land_h(x + dx, y + dy) - 2 for dx, dy in ((120, 0), (-120, 0), (0, 120), (0, -120), (85, 85), (-85, -85))):
        cands.append((hh, x, y))
cands.sort(reverse=True)
placed = []
for hh, x, y in cands:
    if all((x - px) ** 2 + (y - py) ** 2 > 200 ** 2 for px, py in placed):
        placed.append((x, y))
    if len(placed) >= 60: break
wind_from = math.radians(random.uniform(-15, 15))     # prevailing westerly: rotors face the camera-ish
rt = random.Random(A.seed + 77)
NACELLES = [(x, y, land_h(x, y) - 1 + 81.5) for x, y in placed]
for x, y in placed:
    root = bpy.data.objects.new("wt", None); sc.collection.objects.link(root)
    root.location = (x, y, land_h(x, y) - 1); root.rotation_euler = (0, 0, wind_from + rt.uniform(-0.08, 0.08))
    for p_ in make_turbine(math.hypot(x - CAM_XY[0], y - CAM_XY[1]), rt):
        sc.collection.objects.link(p_)
        if p_.parent is None: p_.parent = root
print("turbines:", len(placed))

# ------------------------------------------------------------------ valley oaks: a few dark, soft clumps in the folds
def mat_oak():
    m, nt = nodes_mat("oak")
    oi = nt.nodes.new("ShaderNodeObjectInfo")
    ramp = nt.nodes.new("ShaderNodeValToRGB"); ramp.color_ramp.elements[0].color = hexc(S["oak"]); ramp.color_ramp.elements[1].color = hexc(S["oak2"])
    nt.links.new(oi.outputs["Random"], ramp.inputs[0])
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled"); setin(bs, "Roughness", 0.9)
    nt.links.new(ramp.outputs[0], bs.inputs["Base Color"])
    o = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(aerial(nt, bs.outputs[0], HAZE), o.inputs["Surface"])
    return m
M_OAK = mat_oak()
M_BARK = mat_basic("bark", "#3a2f27")
OAK_TYPES = [   # canopy radius, canopy height above ground, canopy depth, lobes, trunk height
    dict(name="shrub",  r=2.6, top=3.4, depth=2.0, lobes=6,  trunk=0.9),
    dict(name="round",  r=4.8, top=8.0, depth=4.2, lobes=12, trunk=3.0),
    dict(name="spread", r=8.5, top=8.5, depth=3.8, lobes=18, trunk=2.8),
    dict(name="tall",   r=4.2, top=11.0, depth=6.0, lobes=13, trunk=4.8),
]
OAKS = []
for i, T in enumerate(OAK_TYPES):
    rr = random.Random(200 + i)
    coll = bpy.data.collections.new(f"oak_{T['name']}"); holder.children.link(coll)
    base_z = T["top"] - T["depth"]
    for b in range(T["lobes"]):
        # lobes sit on a dome: bigger and lower toward the rim, smaller on top -> clean rounded silhouette
        a = rr.uniform(0, 2 * math.pi); rad = T["r"] * math.sqrt(rr.uniform(0.05, 1.0))
        rim = rad / T["r"]
        z = base_z + T["depth"] * (0.95 - 0.55 * rim * rim) + rr.uniform(-0.3, 0.3)
        lr = T["r"] * (0.34 + 0.22 * rim) * rr.uniform(0.85, 1.15)
        bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=2, radius=lr)
        bmesh.ops.scale(bm, verts=bm.verts, vec=(1, 1, 0.72))
        coll.objects.link(add_mesh(f"lobe_{T['name']}_{b}", bm, M_OAK, (math.cos(a) * rad, math.sin(a) * rad, z)))
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.12 * T["r"] ** 0.8, radius2=0.08 * T["r"] ** 0.8, depth=T["trunk"] + 0.6)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, (T["trunk"] + 0.6) / 2 - 0.4)); coll.objects.link(add_mesh("trunk", bm, M_BARK))
    for k in range(2 if T["name"] != "shrub" else 0):     # two limbs splaying into the canopy
        a = k * math.pi + rr.uniform(-0.4, 0.4); tip = Vector((math.cos(a) * T["r"] * 0.45, math.sin(a) * T["r"] * 0.45, base_z + T["depth"] * 0.4))
        root = Vector((0, 0, T["trunk"])); v = tip - root
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.09 * T["r"] ** 0.8, radius2=0.04 * T["r"] ** 0.8, depth=v.length)
        ob = add_mesh("limb", bm, M_BARK, (root + tip) / 2); ob.rotation_euler = v.to_track_quat("Z", "Y").to_euler(); coll.objects.link(ob)
    OAKS.append(coll)
n_oak = 0
for _ in range(4000):
    if n_oak >= 180: break
    y = random.uniform(40, 3200); half = 60 + y * 0.7; x = random.uniform(-half, half)
    if abs(x - road_x(y)) < ROAD_HALF + 25: continue
    # oaks gather in the low folds: below the local average
    hh = land_h(x, y); avg = sum(land_h(x + dx, y + dy) for dx, dy in ((60, 0), (-60, 0), (0, 60), (0, -60))) / 4
    if hh > avg - 0.5: continue
    for _k in range(random.choice((1, 2, 3, 5))):      # sometimes a small grove
        s = random.uniform(0.85, 1.2)
        ox, oy = x + random.uniform(-14, 14), y + random.uniform(-14, 14)
        ob = bpy.data.objects.new("oak", None); ob.instance_type = "COLLECTION"; ob.instance_collection = random.choices(OAKS, [0.3, 0.35, 0.2, 0.15])[0]
        ob.location = (ox, oy, land_h(ox, oy) - 0.4); ob.scale = (s, s, s)
        ob.rotation_euler = (0, 0, random.uniform(0, 6.28)); sc.collection.objects.link(ob); n_oak += 1

# ------------------------------------------------------------------ passing cars on 205
CAR_COLS = ["#c8452f", "#e9e4d8", "#2f4a6b", "#d8a63a", "#3d5e3a", "#8a8f96", "#1f2226", "#b9c4c9", "#7a2f3a"]
M_GLASS = mat_basic("glass", "#262c33", 0.95)     # matte: a glossy window caught the sun as glare
def mat_lamp(name, col, strength):
    m, nt = nodes_mat(name)
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Color"].default_value = hexc(col); em.inputs["Strength"].default_value = strength
    o = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(em.outputs[0], o.inputs["Surface"]); return m
LAMP_ON = NIGHT or A.elev < 1 or A.weather in ("fog", "rain")
M_HEAD = mat_lamp("headlamp", "#fff2c8", 6.0) if LAMP_ON else mat_basic("headlamp_off", "#d9d6cc", 0.4)
M_TAIL = mat_lamp("taillamp", "#ff3b2a", 5.0) if LAMP_ON else mat_basic("taillamp_off", "#7a2420", 0.4)
def add_lamps(coll, W, L, z, front_y=None, rear_y=None):
    for sx in (-1, 1):
        for y_, m_ in ((front_y if front_y is not None else L / 2, M_HEAD), (rear_y if rear_y is not None else -L / 2, M_TAIL)):
            bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.scale(bm, verts=bm.verts, vec=(0.35, 0.08, 0.18))
            bmesh.ops.translate(bm, verts=bm.verts, vec=(sx * (W / 2 - 0.25), y_ + (0.03 if y_ > 0 else -0.03), z))
            coll.objects.link(add_mesh("lamp", bm, m_))
M_TYRE = mat_basic("tyre", "#151515", 0.9)
CAR_MATS = [mat_basic(f"paint{i}", c, 0.35) for i, c in enumerate(CAR_COLS)]
def make_semi(mat):
    coll = bpy.data.collections.new("car_semi"); holder.children.link(coll)
    def box(name, size, loc, m):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.scale(bm, verts=bm.verts, vec=size)
        bmesh.ops.translate(bm, verts=bm.verts, vec=loc); coll.objects.link(add_mesh(name, bm, m))
    box("trailer", (2.6, 13.6, 2.9), (0, -2.4, 1.25 + 1.45), CAR_MATS[1])
    box("skirt", (2.4, 13.0, 0.5), (0, -2.4, 1.0), M_TYRE)
    box("cab", (2.5, 2.6, 2.7), (0, 6.2, 0.6 + 1.35), mat)
    box("hood", (2.3, 1.6, 1.4), (0, 8.2, 0.6 + 0.7), mat)
    box("windshield", (2.2, 0.08, 1.0), (0, 7.52, 2.55), M_GLASS)
    add_lamps(coll, 2.4, 0, 1.0, front_y=9.0, rear_y=-9.2)
    for sy in (8.3, 5.6, 4.2, -6.5, -7.9):
        for sx in (-1, 1):
            bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.5, radius2=0.5, depth=0.35)
            bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=__import__("mathutils").Matrix.Rotation(math.pi / 2, 3, "Y"))
            bmesh.ops.translate(bm, verts=bm.verts, vec=(sx * 1.2, sy, 0.5)); coll.objects.link(add_mesh("tyre", bm, M_TYRE))
    return coll

def make_car(kind, mat):
    if kind == "semi": return make_semi(rng.choice([CAR_MATS[0], CAR_MATS[2], CAR_MATS[8], CAR_MATS[3]]))
    coll = bpy.data.collections.new(f"car_{kind}"); holder.children.link(coll)
    L, W, H, cab = {"sedan": (4.7, 1.85, 0.75, (2.5, 1.6, 0.55, -0.2)), "suv": (4.9, 1.95, 1.0, (3.2, 1.75, 0.7, -0.4)),
                    "truck": (5.6, 2.0, 0.95, (2.2, 1.8, 0.75, 0.9)), "semi": (16.5, 2.55, 3.2, (2.4, 2.4, 1.0, 7.0))}[kind]
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.scale(bm, verts=bm.verts, vec=(W, L, H))
    bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, 0.35 + H / 2))
    body = mat if kind != "semi" else CAR_MATS[1]
    coll.objects.link(add_mesh("body", bm, body))
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.scale(bm, verts=bm.verts, vec=(cab[1], cab[0], cab[2]))
    bmesh.ops.translate(bm, verts=bm.verts, vec=(0, cab[3], 0.35 + H + cab[2] / 2 - (0 if kind != "semi" else H)))
    coll.objects.link(add_mesh("cab", bm, M_GLASS if kind != "semi" else mat))
    for sx in (-1, 1):
        for sy in (-1, 1):
            bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.36, radius2=0.36, depth=0.25)
            bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=__import__("mathutils").Matrix.Rotation(math.pi / 2, 3, "Y"))
            bmesh.ops.translate(bm, verts=bm.verts, vec=(sx * W / 2, sy * L * 0.33, 0.36))
            coll.objects.link(add_mesh("tyre", bm, M_TYRE))
    add_lamps(coll, W, L, 0.35 + H * 0.6)
    return coll
LANES = [(-14.2, -1), (-10.6, -1), (10.6, 1), (14.2, 1)]   # offset from centre (m), direction (+1 = westbound, away)
def road_frame(y):
    x = road_x(y); tang = Vector((road_x(y + 1) - x, 1, road_z(y + 1) - road_z(y))).normalized()
    side = Vector((tang.y, -tang.x, 0)).normalized(); return Vector((x, y, road_z(y))), tang, side
rng = random.Random(A.seed + 99)
# where does the road vanish behind the hills? first stretch past 700 m whose centreline stays hidden
ROUTE_Y0 = -90.0
ROUTE_Y1 = 2600.0
_hid = 0
for yy in range(700, 4000, 20):
    _hid = _hid + 1 if not visible(road_x(yy), yy, road_z(yy) + 3.0) else 0
    if _hid >= 4: ROUTE_Y1 = yy + 40; break
ROUTE_L = ROUTE_Y1 - ROUTE_Y0
CARS = []            # (object, lane offset, direction, start arc position)
n_cars = 0
for lane_off, dirn in LANES:
    s0 = rng.uniform(0, 120)
    while s0 < ROUTE_L:
        kind = rng.choices(["sedan", "suv", "truck", "semi"], [0.45, 0.3, 0.12, 0.13])[0]
        ob = bpy.data.objects.new("car", None); ob.instance_type = "COLLECTION"
        ob.instance_collection = make_car(kind, rng.choice(CAR_MATS))
        sc.collection.objects.link(ob); CARS.append((ob, lane_off, dirn, s0)); n_cars += 1
        s0 += rng.uniform(90, 260)
def place_cars(t):
    """Every lane moves exactly one route length per loop: each car drives the whole way and the loop is seamless."""
    v = ROUTE_L / A.loop
    for ob, lane_off, dirn, s0 in CARS:
        sp = (s0 + v * t) % ROUTE_L
        yy = ROUTE_Y0 + sp if dirn > 0 else ROUTE_Y1 - sp
        c, tang, side = road_frame(yy)
        ob.location = c + side * lane_off; ob.location.z += 0.05
        ob.rotation_euler = (0, 0, math.atan2(-tang.x, tang.y) + (0 if dirn > 0 else math.pi))
place_cars(A.traffic)
print("route end y:", ROUTE_Y1)
print("cars:", n_cars)

# ------------------------------------------------------------------ foreground grass: dense upright blades (wheat-field style)
# Blades are built straight into one mesh (no particles): base sunk below the ground so no root shows,
# dark at the base and bright at the tip, and they cast no shadow (a shadow made them look like floating twigs).
def mat_blades():
    m, nt = nodes_mat("blades")
    oi = nt.nodes.new("ShaderNodeAttribute"); oi.attribute_name = "tip"
    ramp = nt.nodes.new("ShaderNodeValToRGB"); cr = ramp.color_ramp
    cr.elements[0].color = hexc("#3a5429"); cr.elements[1].position = 1.0; cr.elements[1].color = hexc("#9aa65a")
    e = cr.elements.new(0.45); e.color = hexc("#5c7c3a"); e = cr.elements.new(0.75); e.color = hexc("#7d944a")
    nt.links.new(oi.outputs["Fac"], ramp.inputs[0])
    bs = nt.nodes.new("ShaderNodeBsdfDiffuse"); nt.links.new(ramp.outputs[0], bs.inputs["Color"])
    o = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(aerial(nt, bs.outputs[0], HAZE), o.inputs["Surface"])
    return m
BLADE_SETS = []      # (mesh, base coords, tip indices, tip phases, tip heights)
def grass_patch(name, region, density, hmin, hmax, fade=None, near_boost=0.0, overhang=0.0):
    """region: (x0, x1, y0, y1) offsets from the road centreline. fade=(inner_x, width): density falls off away from
    inner_x (no hard end). near_boost: taller blades close to the camera. overhang: lean toward the asphalt."""
    bm = bmesh.new(); tip = bm.verts.layers.float.new("tip"); rr = random.Random(sum(map(ord, name)))
    for (x0, x1, y0, y1) in region:
        n = int(abs(x1 - x0) * abs(y1 - y0) * density)
        for _ in range(n):
            y = rr.uniform(y0, y1); ox = rr.uniform(x0, x1)
            if fade and rr.random() > math.exp(-abs(ox - fade[0]) / fade[1]): continue
            cx = road_x(y); x = cx + ox
            z = land_h(x, y) - 0.12
            boost = 1 + near_boost * math.exp(-(y - CAM_XY[1]) / 45)
            hgt = rr.uniform(hmin, hmax) * boost
            lean = Vector((rr.uniform(-0.18, 0.18) + overhang, rr.uniform(-0.18, 0.18), 0))
            a = rr.uniform(0, math.pi); d = Vector((math.cos(a), math.sin(a), 0)) * 0.06 * (1 + 0.5 * (boost - 1))
            v0 = bm.verts.new((x - d.x, y - d.y, z)); v1 = bm.verts.new((x + d.x, y + d.y, z))
            v2 = bm.verts.new(Vector((x, y, z + hgt)) + lean * hgt)
            v0[tip] = 0.0; v1[tip] = 0.0; v2[tip] = 1.0
            bm.faces.new((v0, v1, v2))
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(M_BLADES)
    ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob)
    ob.visible_shadow = False
    import numpy as np
    co_ = np.empty(len(me.vertices) * 3, dtype=np.float32); me.vertices.foreach_get("co", co_); co_ = co_.reshape(-1, 3)
    tips = np.arange(2, len(me.vertices), 3)
    ph = (co_[tips, 1] * 0.09 + co_[tips, 0] * 0.03).astype(np.float32)        # gusts roll down the road
    hg = (co_[tips, 2] - co_[tips - 2, 2]).astype(np.float32)
    BLADE_SETS.append((me, co_.copy(), tips, ph, hg))
    return ob
def sway_grass(t):
    """Wind sway, periodic with a period that divides the loop (seamless)."""
    import numpy as np
    per = A.loop / max(1, round(A.loop / 3.0))
    w = 2 * np.pi * t / per
    for me, base, tips, ph, hg in BLADE_SETS:
        co_ = base.copy()
        amp = 0.10 * hg * (0.6 + 0.4 * np.sin(w * 0.5 + ph * 0.3) ** 2)
        co_[tips, 0] += amp * np.sin(w + ph); co_[tips, 1] += 0.4 * amp * np.cos(w + ph)
        me.vertices.foreach_set("co", co_.ravel()); me.update()
M_BLADES = mat_blades()
EDGE = ROAD_HALF + 0.6
MH = MEDIAN_HALF
# median: body + dense edge rows that lean over the asphalt and grow taller toward the camera
grass_patch("blades_median", [(-MH + 0.8, MH - 0.8, -32, 170)], 12, 0.35, 0.85)
grass_patch("blades_medL", [(-MH - 0.3, -MH + 0.9, -32, 170)], 30, 0.3, 0.75, near_boost=0.7, overhang=-0.1)
grass_patch("blades_medR", [(MH - 0.9, MH + 0.3, -32, 170)], 30, 0.3, 0.75, near_boost=0.7, overhang=0.1)
# left verge: dense at the shoulder, thinning out over ~10 m (no hard end), edge row breaking the road line
grass_patch("blades_verge", [(-EDGE - 14, -EDGE + 0.2, -32, 140)], 14, 0.3, 0.8, fade=(-EDGE, 4.0))
grass_patch("blades_vergeEdge", [(-EDGE - 0.6, -EDGE + 0.5, -32, 140)], 28, 0.3, 0.75, near_boost=0.7, overhang=0.1)
# right shoulder at the foot of the cut bank
grass_patch("blades_right", [(EDGE - 0.4, EDGE + 6, -32, 140)], 12, 0.3, 0.7, fade=(EDGE, 2.5), near_boost=0.5)

def sky_sprite(name, direction, dist, sx, sz, col, strength=2.1):
    m, nt = nodes_mat(name)
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Color"].default_value = hexc(col); em.inputs["Strength"].default_value = strength
    o = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(em.outputs[0], o.inputs["Surface"])
    bm = bmesh.new(); bmesh.ops.create_circle(bm, cap_ends=True, segments=40, radius=1.0)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(m)
    ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob)
    c = Vector((CAM_XY[0], CAM_XY[1], CAM_Z)) + direction.normalized() * dist
    ob.location = c; ob.scale = (sx, sz, 1)
    ob.rotation_euler = (-direction).to_track_quat("Z", "Y").to_euler()
    ob.visible_shadow = False
    for attr in ("visible_diffuse", "visible_glossy", "visible_volume_scatter", "visible_transmission"):
        try: setattr(ob, attr, False)
        except AttributeError: pass
    return ob
# ------------------------------------------------------------------ camera: on a rise beside 205, looking west to the pass
cam = bpy.data.cameras.new("Cam"); cam.lens = 26; cam.clip_end = 120000
co = bpy.data.objects.new("Cam", cam); sc.collection.objects.link(co); sc.camera = co
co.location = (CAM_XY[0], CAM_XY[1], CAM_Z)
aim = Vector((road_x(1400), 1400))
co.rotation_euler = (math.radians(89.0), 0, math.atan2(-(aim.x - CAM_XY[0]), aim.y - CAM_XY[1]) - math.radians(3))   # slight pan toward the pass (left)

import numpy as np
from bpy_extras.object_utils import world_to_camera_view
def srgb(hx): return np.array([int(hx[i:i + 2], 16) / 255 for i in (1, 3, 5)], dtype=np.float32)

def paint_sky():
    """Sky painted at pixel resolution: smooth stepped bands (no checker rows), sun disc with halo, thin wisps
    that feather into the sky. Stationary, so the loop stays seamless."""
    vfov = 2 * math.atan(math.tan(cam.angle / 2) * h / w)
    pitch = co.rotation_euler.x - math.pi / 2
    rows = np.arange(h, dtype=np.float32)
    elev_deg = np.degrees(np.arctan((1 - 2 * (rows + 0.5) / h) * math.tan(vfov / 2)) + pitch)
    dusk = -6 <= A.elev < 16
    SKIES = {
        "golden":  [(0, "#ffe2a8"), (1.5, "#fbcf8e"), (4, "#f2bc86"), (7, "#e3b18e"), (11, "#c9ad9c"), (16, "#9fb0b0"), (23, "#78a0b0"), (32, "#5a8aa6"), (50, "#3f6f8f")],
        "day":     [(0, "#f4e7c8"), (3, "#d9e2dc"), (8, "#b5d1dc"), (16, "#8dbcd3"), (28, "#68a3c6"), (50, "#4a86b4")],
        "morning": [(0, "#f7e3c0"), (3, "#e6dccb"), (8, "#c3d3d6"), (16, "#9cc0d2"), (28, "#74a6c4"), (50, "#5288b2")],
        "dusk":    [(0, "#f2b583"), (2, "#d99a82"), (5, "#a98a95"), (10, "#7a7896"), (18, "#535b82"), (30, "#363f66"), (50, "#232a4a")],
        "dawn":    [(0, "#f0c7a0"), (2, "#d6aaa0"), (5, "#a99aa8"), (10, "#7f88a4"), (18, "#5a6d93"), (30, "#3f5378"), (50, "#2b3a5c")],
        "night":   [(0, "#28324a"), (4, "#1f2840"), (12, "#182036"), (25, "#121a2c"), (50, "#0c1222")],
    }
    k_ = A.key or ("night" if NIGHT else "dusk" if A.elev < 1 else "golden" if A.elev < 16 else "day")
    k_ = {"afternoon": "day"}.get(k_, k_)
    STOPS = SKIES[k_]
    if A.weather in ("overcast", "rain", "fog"):
        # grey sky keeping a hint of the time of day; rain darker, fog pale and nearly flat
        tint = srgb(STOPS[0][1])
        base = {"overcast": ["#c9c9c4", "#b4b6b6", "#9da2a6", "#868d94"], "rain": ["#9ea1a2", "#888c90", "#73787e", "#5f656c"],
                "fog": ["#dcd8cf", "#d2d0ca", "#c8c8c4", "#bfc0be"]}[A.weather]
        if NIGHT: base = {"overcast": ["#2a2f38", "#232831", "#1d212a", "#171b23"], "rain": ["#22262e", "#1c2028", "#171a21", "#12151b"],
                          "fog": ["#3a3d42", "#34373c", "#2e3136", "#292c31"]}[A.weather]
        mixk = 0.0 if NIGHT else 0.22
        STOPS = [(e, "#%02x%02x%02x" % tuple(int(255 * (srgb(c) * (1 - mixk) + tint * mixk)[i]) for i in range(3)))
                 for e, c in zip((0, 8, 20, 50), base)]
    se = np.array([e for e, _ in STOPS], dtype=np.float32); sc_ = np.stack([srgb(c) for _, c in STOPS])
    NB = 30
    t = np.clip(np.interp(elev_deg, se, np.linspace(0, 1, len(se))), 0, 1)
    tq = (np.floor(t * NB) + 0.5) / NB
    sky_row = np.stack([np.interp(tq, np.linspace(0, 1, len(se)), sc_[:, c]) for c in range(3)], -1)
    sky = np.repeat(sky_row[:, None, :], w, axis=1)
    sun_px = world_to_camera_view(sc, co, Vector((CAM_XY[0], CAM_XY[1], CAM_Z)) + sun_vec * 50000)
    sx_, sy_ = sun_px.x * w, (1 - sun_px.y) * h
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    # warm glow on the sun's side near the horizon: only with the sun up and in front of the camera; it falls off
    # with height too, so its steps are soft arcs (a horizontal-only step drew boxes, visible at night)
    if not NIGHT and A.elev > -4 and sun_px.z > 0 and A.weather == "clear":
        warmth = np.clip(1 - np.abs(xx - sx_) / (w * 0.9), 0, 1) ** 2 * np.clip(1 - elev_deg[:, None] / 14, 0, 1)
        sky = np.clip(sky + (np.floor(warmth * 4) / 4 * 0.10)[:, :, None] * (srgb("#ffd08a") - sky), 0, 1)
    if NIGHT and A.weather in ("clear",):
        rst = random.Random(A.seed + 3)
        horizon_r = int(np.searchsorted(-elev_deg, 0))
        for _ in range(140):
            sy0 = rst.randint(0, max(1, int(horizon_r * 0.85))); sx0 = rst.randint(0, w - 1)
            b_ = rst.choice((0.35, 0.5, 0.5, 0.75, 1.0))
            sky[sy0, sx0] = sky[sy0, sx0] + b_ * (srgb("#e8ecff") - sky[sy0, sx0])
        mp = world_to_camera_view(sc, co, Vector((CAM_XY[0], CAM_XY[1], CAM_Z)) + Vector((-0.55, 0.62, 0.56)).normalized() * 50000)
        mx_, my_ = mp.x * w, (1 - mp.y) * h
        dist = np.hypot(xx - mx_, yy - my_)
        for rad, kk, col in ((20, 0.05, "#cdd6f0"), (12, 0.10, "#dfe5f7")):
            sky = np.where((dist < rad)[:, :, None], sky + kk * (srgb(col) - sky), sky)
        moon = dist < 6.5
        lit_side = (xx - mx_) > -2.5 + 0 * yy                           # waxing gibbous-ish: shade the left limb
        sky = np.where((moon & lit_side)[:, :, None], srgb("#f1f0e6"), np.where(moon[:, :, None], srgb("#a9adbd"), sky))
    if dusk and sun_px.z > 0 and A.weather == "clear" and A.elev > -1:
        dist = np.hypot(xx - sx_, yy - sy_)
        for rad, k_, col in ((34, 0.06, "#ffe6b0"), (24, 0.12, "#ffe6b0"), (16, 0.25, "#fff0c8")):
            sky = np.where((dist < rad)[:, :, None], sky + k_ * (srgb(col) - sky), sky)
        sky = np.where((dist < 8.5)[:, :, None], srgb("#fff7e0"), sky)
    # wisps: long, thin, gently bent; opacity tapers along and across in 4 steps into the sky tone
    rcl = random.Random(A.seed + 21)
    horizon_row = int(np.searchsorted(-elev_deg, 0))
    lit, shade = (srgb("#fff0d4"), srgb("#c7a8a6")) if dusk else (srgb("#ffffff"), srgb("#c3cfdb"))
    if NIGHT: lit, shade = srgb("#4a5470"), srgb("#2c3348")
    if A.weather in ("overcast", "rain"): lit, shade = sky[2, 0] * 1.12, sky[2, 0] * 0.82
    n_wisps = {"clear": 11, "overcast": 22, "rain": 26, "fog": 0}.get(A.weather, 11)
    for k in range(n_wisps):
        cy = rcl.uniform(0.06, 0.8) * horizon_row; cx = rcl.uniform(-0.1, 1.1) * w
        L_ = rcl.uniform(90, 260) * (0.6 + 0.4 * cy / max(horizon_row, 1)) ** -0.3
        th = rcl.uniform(1.6, 4.0) * (0.5 + cy / max(horizon_row, 1))
        bend = rcl.uniform(-10, 10); tilt = rcl.uniform(-0.06, 0.06)
        u = (xx - cx) / (L_ / 2)                                       # -1..1 along the wisp
        centre = cy + bend * (u ** 2) + tilt * (xx - cx)
        v = (yy - centre) / th
        along = np.clip(1 - u ** 2, 0, 1) ** 0.8
        alpha = along * np.exp(-v ** 2) * rcl.uniform(0.55, 0.8)
        alpha = np.floor(alpha * 4) / 4                                 # 4 crisp steps of opacity
        col = np.where((v < 0)[:, :, None], lit, shade * 0.5 + lit * 0.5)
        sky = sky + alpha[:, :, None] * (col - sky)
    return np.clip(sky, 0, 1)

PALETTE = None
SKY = None
def pixelize(raw, out_path, t=0.0):
    global PALETTE, SKY
    img = bpy.data.images.load(raw, check_existing=False); img.colorspace_settings.name = "Non-Color"
    px = np.empty(w * h * 4, dtype=np.float32); img.pixels.foreach_get(px); bpy.data.images.remove(img)
    px = px.reshape(h, w, 4)[::-1]
    rgb, land = px[:, :, :3].copy(), px[:, :, 3] > 0.5
    rgb = np.clip((rgb - 0.025) / 0.95, 0, 1) ** 1.06                # deeper black point, cohesive contrast
    L = (rgb * np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)).sum(-1, keepdims=True)
    Lq = np.round(L * A.bands) / A.bands
    rgb = np.clip(rgb * (Lq / np.maximum(L, 1e-4)), 0, 1)
    if PALETTE is None:      # palette from the first frame, then fixed (no colour flicker in the loop)
        flat = rgb[land]; r = np.random.default_rng(A.seed)
        keys = np.clip((flat * 31).round().astype(np.int32), 0, 31)
        uniq, cnt = np.unique(keys[:, 0] * 1024 + keys[:, 1] * 32 + keys[:, 2], return_counts=True)
        cols = np.stack([uniq // 1024, (uniq // 32) % 32, uniq % 32], 1).astype(np.float32) / 31
        wts = np.sqrt(cnt).astype(np.float32)
        cent = cols[r.choice(len(cols), min(A.colors, len(cols)), replace=False, p=wts / wts.sum())].copy()
        for _ in range(25):
            lab = np.argmin(((cols[:, None, :] - cent[None, :, :]) ** 2).sum(-1), axis=1)
            for k in range(len(cent)):
                sel = lab == k
                if sel.any(): cent[k] = (cols[sel] * wts[sel, None]).sum(0) / wts[sel].sum()
        PALETTE = cent
        SKY = paint_sky()
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], dtype=np.float32) / 16 - 0.5
    th = np.tile(bayer, (h // 4 + 1, w // 4 + 1))[:h, :w, None] * A.dither
    d = (rgb + th).reshape(-1, 3)
    lab = np.argmin(((d[:, None, :] - PALETTE[None, :, :]) ** 2).sum(-1), axis=1)
    out = np.where(land[:, :, None], PALETTE[lab].reshape(h, w, 3), SKY)
    if NIGHT:      # FAA red lights on the nacelles, all flashing together (2 s period divides the loop)
        if (t % 2.0) < 0.8:
            for nx, ny, nz in NACELLES:
                pv = world_to_camera_view(sc, co, Vector((nx, ny, nz + 3.5)))
                ix, iy = int(pv.x * w), int((1 - pv.y) * h)
                if pv.z > 0 and 0 <= ix < w and 0 <= iy < h:
                    out[iy, ix] = srgb("#ff4a3a")
    if A.weather == "rain":    # 1-px streaks; each falls an exact multiple of the frame height per loop (seamless)
        rr_ = random.Random(A.seed + 9)
        streak = srgb("#c9d3dc") if not NIGHT else srgb("#5a6478")
        for _ in range(260):
            x0 = rr_.uniform(0, w); y0 = rr_.uniform(0, h); laps = rr_.choice((10, 12, 14))
            yy0 = (y0 + laps * (h + 8) * t / A.loop) % (h + 8) - 4
            for k in range(4):
                ix, iy = int(x0 - 0.35 * (yy0 + k)) % w, int(yy0 + k)
                if 0 <= iy < h: out[iy, ix] = out[iy, ix] * 0.45 + streak * 0.55
    out = np.clip(out * A.dim, 0, 1)
    big = np.repeat(np.repeat(out, A.pixel, axis=0), A.pixel, axis=1)[::-1]
    H2, W2 = big.shape[:2]
    outp = np.ones((H2, W2, 4), dtype=np.float32); outp[:, :, :3] = big
    oimg = bpy.data.images.new("pix", W2, H2, alpha=False); oimg.colorspace_settings.name = "Non-Color"
    oimg.pixels.foreach_set(outp.ravel()); oimg.filepath_raw = out_path; oimg.file_format = "PNG"; oimg.save()
    bpy.data.images.remove(oimg)

def set_time(t):
    for rotor, phase0, turns in ROTORS:
        rotor.rotation_euler = (0, phase0 + 2 * math.pi * turns * t / A.loop + math.radians(A.phase), 0)
    place_cars(t + A.traffic)
    sway_grass(t)

import os
if A.frames <= 1:
    set_time(0.0)
    bpy.ops.render.render(write_still=True)
    if A.pixel > 1: pixelize(RAW, A.out, 0.0)
else:
    os.makedirs(A.outdir, exist_ok=True)
    for f in range(A.frames):
        t = A.loop * f / A.frames                     # frame N == frame 0: seamless
        set_time(t)
        sc.render.filepath = os.path.join(A.outdir, "raw.png")
        bpy.ops.render.render(write_still=True)
        pixelize(sc.render.filepath, os.path.join(A.outdir, f"f{f:04d}.png"), t)
        print(f"frame {f + 1}/{A.frames}", flush=True)
print("RENDERED", A.out)
