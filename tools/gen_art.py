#!/usr/bin/env python3
"""Paints the mods' stylized art: an ignited photon sword, drawn flat with a glowing blade.

    python3 tools/gen_art.py

Writes, for every mod in the repo:
  <Mod>/preview.png                     256x256 Workshop thumbnail (the poster, titled)
  <Mod>/Contents/mods/<Mod>/42/poster.png   256x256 mod list poster
  <Mod>/Contents/mods/<Mod>/42/icon.png     32x32 mod list icon (transparent)
  PhotonSword/.../42/media/textures/Item_PS_Holo*.png  the holos' icons (they teach the photon powers)

Each mod has its own blade color.
The hilt is the model's own silhouette (gen_models.hilt_profile) and paint bands, widened so it
reads at icon size. Everything is drawn upright at 4x, turned 45 degrees, and downscaled for clean
edges. Needs Pillow, numpy (for gen_models), and the DejaVu fonts (for the preview titles).
"""

import argparse
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_models import BLADE_PROFILE, BLADE_RADIUS, PALETTE, hilt_profile, mix  # noqa: E402

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "common"))
import pzart  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SS = 4  # supersampling
POMMEL_Y = hilt_profile()[0][0]
TIP_Y = BLADE_PROFILE[-1][0]
EMITTER_Y = BLADE_PROFILE[0][0]
OUTLINE = (8, 10, 18)


def render_sword(size, color, radial, glow, fill=0.9):
    """The sword upright (tip up) on a transparent square canvas size*SS wide, then turned 45
    degrees so the tip points to the top right. radial widens the hilt and blade; glow scales the
    blade's halo."""
    side = size * SS
    k = fill * side * math.sqrt(2) / (TIP_Y - POMMEL_Y)  # px per meter along the blade
    mid = (POMMEL_Y + TIP_Y) / 2
    big = int(side * math.sqrt(2)) + 2  # room to turn without clipping
    cx = big / 2

    def row(y):
        return big / 2 - (y - mid) * k

    def across(r):
        return r * k * radial

    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))

    # Blade: a soft halo in the blade color, the blade itself lifted toward white, and a white core.
    blade_w = across(BLADE_RADIUS) * 2
    top, bottom = row(TIP_Y) + blade_w / 2, row(EMITTER_Y)

    def capsule(draw, width, fill_color):
        draw.line([(cx, top), (cx, bottom)], fill=fill_color, width=int(width))
        draw.ellipse([cx - width / 2, top - width / 2, cx + width / 2, top + width / 2], fill=fill_color)

    for width, blur, alpha in ((3.2, 0.9, 150), (1.9, 0.45, 210), (1.25, 0.18, 255)):
        halo = Image.new("RGBA", img.size, color + (0,))
        mask = Image.new("L", img.size, 0)
        capsule(ImageDraw.Draw(mask), blade_w * width * glow, alpha)
        mask = mask.filter(ImageFilter.GaussianBlur(blade_w * blur * glow))
        halo.putalpha(mask)
        img = Image.alpha_composite(img, halo)
    draw = ImageDraw.Draw(img)
    capsule(draw, blade_w, mix(color, (255, 255, 255), 0.45) + (255,))
    capsule(draw, blade_w * 0.5, (255, 255, 255, 255))

    # Hilt: the lathe profile as a silhouette, outlined, filled with the model's paint bands.
    profile = hilt_profile()
    outline_pts = [(cx + across(r), row(y)) for y, r in profile]
    outline_pts += [(cx - across(r), row(y)) for y, r in reversed(profile)]
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).polygon(outline_pts, fill=255)
    edge = max(3, int(across(0.0035)))
    ring = mask.filter(ImageFilter.MaxFilter(edge * 2 + 1))
    img.paste(Image.new("RGBA", img.size, OUTLINE + (255,)), (0, 0), ring)

    paint = Image.new("RGBA", img.size, (0, 0, 0, 255))
    pd = ImageDraw.Draw(paint)
    wide = across(0.03)

    def band(y0, y1, c, x0=-wide, x1=wide):
        pd.rectangle([cx + x0, row(y1), cx + x1, row(y0)], fill=c)

    band(POMMEL_Y, -0.048, (78, 80, 88))  # pommel steel
    band(-0.048, 0.058, (26, 26, 30))  # rubber grip
    y = -0.045
    while y < 0.055:
        band(y + 0.003, y + 0.007, (58, 58, 64))  # grip ridges
        y += 0.010
    band(0.058, 0.090, (166, 169, 176))  # body
    band(0.0635, 0.0645, (60, 60, 66))  # seam
    band(0.067, 0.085, (34, 34, 40), -across(0.007), across(0.007))  # control plate
    band(0.071, 0.081, (200, 35, 35), -across(0.0038), across(0.0038))  # activation button
    band(0.090, EMITTER_Y, (206, 208, 214))  # emitter shroud
    for i in range(-2, 3):
        x = across(0.0062) * i
        band(0.097, 0.115, (40, 40, 46), x - across(0.0016), x + across(0.0016))  # vent slots

    # Round shading: a highlight down the lit side, a shadow down the other, following the radius.
    shade = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    for (y0, r0), (y1, r1) in zip(profile, profile[1:]):
        if y0 == y1:
            continue
        sd.polygon([(cx - across(r0) * 0.62, row(y0)), (cx - across(r0) * 0.28, row(y0)),
                    (cx - across(r1) * 0.28, row(y1)), (cx - across(r1) * 0.62, row(y1))],
                   fill=(255, 255, 255, 70))
        sd.polygon([(cx + across(r0) * 0.45, row(y0)), (cx + across(r0), row(y0)),
                    (cx + across(r1), row(y1)), (cx + across(r1) * 0.45, row(y1))],
                   fill=(0, 0, 0, 95))
    paint = Image.alpha_composite(paint, shade)
    img.paste(paint, (0, 0), mask)

    # A bloom where the blade leaves the emitter.
    bloom = Image.new("RGBA", img.size, (255, 255, 255, 0))
    bm = Image.new("L", img.size, 0)
    r = blade_w * 1.1 * glow
    ImageDraw.Draw(bm).ellipse([cx - r, bottom - r, cx + r, bottom + r], fill=150)
    bloom.putalpha(bm.filter(ImageFilter.GaussianBlur(r * 0.7)))
    img = Image.alpha_composite(img, bloom)

    img = img.rotate(-45, resample=Image.BICUBIC)
    off = (big - side) // 2
    return img.crop((off, off, off + side, off + side))


def background(size, color):
    """Deep navy, lighter at the center, tinted toward the blade color."""
    side = size * SS
    grad = Image.radial_gradient("L").resize((side, side), Image.BICUBIC)  # 0 center, 255 edge
    inner = mix((22, 28, 52), color, 0.18)
    outer = (5, 6, 12)
    return Image.composite(Image.new("RGBA", (side, side), outer + (255,)),
                           Image.new("RGBA", (side, side), inner + (255,)), grad)



# Mod -> (blade color, emblem drawn behind the sword or None, preview title lines).
MODS = {
    "PhotonSword": (PALETTE["Blue"], None, ("PHOTON SWORD",)),
}


def framed(size, color, emblem):
    img = background(size, color)
    if emblem:
        emblem(img, color, size * SS)
    img = Image.alpha_composite(img, render_sword(size, color, radial=1.9, glow=1.0, fill=0.8))
    return img.resize((size, size), Image.LANCZOS)


def icon(color):
    # Chunkier and with a tighter halo than the poster, so it reads at 32 pixels.
    return render_sword(32, color, radial=3.2, glow=0.55, fill=0.86).resize((32, 32), Image.LANCZOS)


# Holos (they teach the photon powers): a glowing glass cube seen corner-on, in the power's colour, its sign floating
# inside. 32x32 like the game's item icons, drawn at 8x.
HOLOS = [
    ("Item_PS_HoloPush.png", (90, 170, 255), "push"),
    ("Item_PS_HoloPull.png", (120, 255, 200), "pull"),
    ("Item_PS_HoloThrow.png", (255, 200, 110), "throw"),
    ("Item_PS_HoloGrip.png", (200, 120, 255), "grip"),
    ("Item_PS_HoloMeditate.png", (150, 230, 255), "meditate"),
    ("Item_PS_HoloReflect.png", (120, 170, 255), "reflect"),
    ("Item_PS_HoloLeap.png", (140, 220, 255), "leap"),
    ("Item_PS_HoloRush.png", (255, 230, 120), "rush"),
    ("Item_PS_HoloSuggestion.png", (220, 200, 255), "suggestion"),
    ("Item_PS_HoloSense.png", (200, 190, 255), "sense"),
    ("Item_PS_HoloStorm.png", (150, 180, 255), "storm"),
    ("Item_PS_HoloDrain.png", (220, 70, 90), "drain"),
    ("Item_PS_HoloFear.png", (180, 120, 200), "fear"),
]
HOLO_DIR = os.path.join(ROOT, "PhotonSword", "Contents", "mods", "PhotonSwordSF", "42", "media", "textures")


_WHITE = (255, 255, 255, 255)


def _draw_sign_push(g, c, my, k, sw):
    for off in (-0.35, 0.05, 0.45):
        x = c + off * k
        g.line([(x - k * 0.25, my - k * 0.5), (x + k * 0.15, my), (x - k * 0.25, my + k * 0.5)],
               fill=_WHITE, width=sw)


def _draw_sign_pull(g, c, my, k, sw):
    g.line([(c - k * 0.7, my), (c + k * 0.4, my)], fill=_WHITE, width=sw)
    g.line([(c - k * 0.3, my - k * 0.4), (c - k * 0.7, my), (c - k * 0.3, my + k * 0.4)], fill=_WHITE, width=sw)
    g.ellipse([c + k * 0.4, my - k * 0.22, c + k * 0.84, my + k * 0.22], outline=_WHITE, width=sw)


def _draw_sign_grip(g, c, my, k, sw):
    # An open hand's fingers closing on a point: four short arcs around a dot.
    g.ellipse([c - k * 0.15, my - k * 0.15, c + k * 0.15, my + k * 0.15], fill=_WHITE)
    for a0 in (200, 250, 300, 350):
        g.arc([c - k * 0.7, my - k * 0.7, c + k * 0.7, my + k * 0.7], a0, a0 + 28, fill=_WHITE, width=sw)
    g.arc([c - k * 0.7, my - k * 0.7, c + k * 0.7, my + k * 0.7], 60, 120, fill=_WHITE, width=sw)


def _draw_sign_reflect(g, c, my, k, sw):
    g.line([(c - k * 0.7, my + k * 0.5), (c, my - k * 0.2), (c + k * 0.7, my + k * 0.5)], fill=_WHITE, width=sw)
    g.line([(c - k * 0.6, my - k * 0.6), (c + k * 0.6, my - k * 0.6)], fill=_WHITE, width=sw)


def _draw_sign_leap(g, c, my, k, sw):
    g.arc([c - k * 0.8, my - k * 0.6, c + k * 0.8, my + k * 0.8], 200, 340, fill=_WHITE, width=sw)
    g.line([(c - k * 0.3, my + k * 0.75), (c + k * 0.3, my + k * 0.75)], fill=_WHITE, width=sw)


def _draw_sign_rush(g, c, my, k, sw):
    for dy in (-0.4, 0.0, 0.4):
        g.line([(c - k * 0.8, my + k * dy), (c + k * 0.4, my + k * dy)], fill=_WHITE, width=sw)
    g.line([(c + k * 0.2, my - k * 0.6), (c + k * 0.7, my), (c + k * 0.2, my + k * 0.6)], fill=_WHITE, width=sw)


def _draw_sign_suggestion(g, c, my, k, sw):
    g.arc([c - k * 0.8, my - k * 0.8, c + k * 0.8, my + k * 0.8], 30, 330, fill=_WHITE, width=sw)
    g.arc([c - k * 0.4, my - k * 0.4, c + k * 0.4, my + k * 0.4], 30, 330, fill=_WHITE, width=sw)


def _draw_sign_sense(g, c, my, k, sw):
    g.arc([c - k * 0.9, my - k * 0.6, c + k * 0.9, my + k * 0.9], 200, 340, fill=_WHITE, width=sw)
    g.arc([c - k * 0.9, my - k * 0.9, c + k * 0.9, my + k * 0.6], 20, 160, fill=_WHITE, width=sw)
    g.ellipse([c - k * 0.2, my - k * 0.2, c + k * 0.2, my + k * 0.2], fill=_WHITE)


def _draw_sign_storm(g, c, my, k, sw):
    g.line([(c + k * 0.3, my - k * 0.9), (c - k * 0.3, my), (c + k * 0.3, my), (c - k * 0.3, my + k * 0.9)],
           fill=_WHITE, width=sw)


def _draw_sign_drain(g, c, my, k, sw):
    g.polygon([(c, my - k * 0.8), (c + k * 0.5, my + k * 0.2), (c, my + k * 0.7), (c - k * 0.5, my + k * 0.2)],
              outline=_WHITE, width=sw)
    g.line([(c, my + k * 0.7), (c, my + k * 1.0)], fill=_WHITE, width=sw)


def _draw_sign_fear(g, c, my, k, sw):
    g.arc([c - k * 0.7, my - k * 0.7, c + k * 0.7, my + k * 0.7], 0, 360, fill=_WHITE, width=sw)
    g.ellipse([c - k * 0.35, my - k * 0.3, c - k * 0.1, my - k * 0.05], fill=_WHITE)
    g.ellipse([c + k * 0.1, my - k * 0.3, c + k * 0.35, my - k * 0.05], fill=_WHITE)
    g.ellipse([c - k * 0.15, my + k * 0.15, c + k * 0.15, my + k * 0.45], outline=_WHITE, width=int(sw * 0.7))


def _draw_sign_meditate(g, c, my, k, sw):
    # A still flame over a level line.
    g.line([(c - k * 0.7, my + k * 0.6), (c + k * 0.7, my + k * 0.6)], fill=_WHITE, width=sw)
    g.polygon([(c, my - k * 0.75), (c + k * 0.3, my), (c, my + k * 0.35), (c - k * 0.3, my)],
              outline=_WHITE, width=sw)


def _draw_sign_default(g, c, my, k, sw):
    g.line([(c - k * 0.6, my + k * 0.6), (c + k * 0.6, my - k * 0.6)], fill=_WHITE, width=sw)
    g.line([(c - k * 0.75, my + k * 0.3), (c - k * 0.3, my + k * 0.75)], fill=_WHITE, width=sw)
    g.arc([c - k, my - k, c + k, my + k], 200, 330, fill=_WHITE, width=int(sw * 0.6))


_HOLO_SIGN_DRAWERS = {
    "push": _draw_sign_push,
    "pull": _draw_sign_pull,
    "grip": _draw_sign_grip,
    "reflect": _draw_sign_reflect,
    "leap": _draw_sign_leap,
    "rush": _draw_sign_rush,
    "suggestion": _draw_sign_suggestion,
    "sense": _draw_sign_sense,
    "storm": _draw_sign_storm,
    "drain": _draw_sign_drain,
    "fear": _draw_sign_fear,
    "meditate": _draw_sign_meditate,
}


def holo_icon(color, sign):
    s = 32 * 8
    c = s / 2
    r = s * 0.40
    h = r * 0.5
    top = [(c, c - r), (c + r * 0.87, c - r + h), (c, c - r + 2 * h), (c - r * 0.87, c - r + h)]
    left = [top[3], top[2], (c, c + r), (c - r * 0.87, c + r - h)]
    right = [top[2], top[1], (c + r * 0.87, c + r - h), (c, c + r)]
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    def shade(k, a):
        return tuple(int(v * k) for v in color) + (a,)

    d.polygon(left, fill=shade(0.45, 150))
    d.polygon(right, fill=shade(0.3, 150))
    d.polygon(top, fill=shade(0.7, 170))
    edge = (230, 245, 255, 255)
    w = int(s * 0.022)
    for face in (top, left, right):
        d.line(face + [face[0]], fill=edge, width=w, joint="curve")
    sign_layer = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    g = ImageDraw.Draw(sign_layer)
    my, k = c + r * 0.18, r * 0.42
    sw = int(s * 0.035)
    _HOLO_SIGN_DRAWERS.get(sign, _draw_sign_default)(g, c, my, k, sw)
    halo = sign_layer.filter(ImageFilter.GaussianBlur(s * 0.03))
    tint = Image.new("RGBA", (s, s), color + (255,))
    glow = Image.composite(tint, Image.new("RGBA", (s, s), (0, 0, 0, 0)), halo.split()[3])
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, sign_layer)
    return img.resize((32, 32), Image.LANCZOS)


def spark():
    """A soft white dot with a hot core: Storm's lightning is drawn from these."""
    s = 32 * 4
    img = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([s * 0.2, s * 0.2, s * 0.8, s * 0.8], fill=(255, 255, 255, 140))
    img = img.filter(ImageFilter.GaussianBlur(s * 0.08))
    d = ImageDraw.Draw(img)
    d.ellipse([s * 0.38, s * 0.38, s * 0.62, s * 0.62], fill=(255, 255, 255, 255))
    return img.resize((32, 32), Image.LANCZOS)


def ring_tex():
    """A crisp glowing white ring (64x64) for force shockwaves, meditation, grip, and barrier auras."""
    s = 64 * 4
    img = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    d = ImageDraw.Draw(img)
    pad = s * 0.14
    d.ellipse([pad, pad, s - pad, s - pad], outline=(255, 255, 255, 190), width=int(s * 0.07))
    img = img.filter(ImageFilter.GaussianBlur(s * 0.04))
    d = ImageDraw.Draw(img)
    d.ellipse([pad, pad, s - pad, s - pad], outline=(255, 255, 255, 255), width=int(s * 0.025))
    return img.resize((64, 64), Image.LANCZOS)


def glow_tex():
    """A soft radial white glow (64x64) for force tethers, floor auras, and speed streaks."""
    s = 64 * 4
    img = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([s * 0.15, s * 0.15, s * 0.85, s * 0.85], fill=(255, 255, 255, 160))
    img = img.filter(ImageFilter.GaussianBlur(s * 0.12))
    d = ImageDraw.Draw(img)
    d.ellipse([s * 0.32, s * 0.32, s * 0.68, s * 0.68], fill=(255, 255, 255, 235))
    return img.resize((64, 64), Image.LANCZOS)


def lens_ripple_tex():
    """Translucent glass-refraction lens-ripple ring (128x128): subtle dark inner edge, bright specular outer rim."""
    s = 128 * 2
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Dark inner refraction band
    d.ellipse([s * 0.18, s * 0.18, s * 0.82, s * 0.82], outline=(20, 45, 70, 95), width=int(s * 0.06))
    # Translucent glass distortion middle band
    d.ellipse([s * 0.12, s * 0.12, s * 0.88, s * 0.88], outline=(210, 240, 255, 130), width=int(s * 0.055))
    img = img.filter(ImageFilter.GaussianBlur(s * 0.025))
    # Crisp specular leading rim
    d = ImageDraw.Draw(img)
    d.ellipse([s * 0.09, s * 0.09, s * 0.91, s * 0.91], outline=(255, 255, 255, 210), width=int(s * 0.018))
    return img.resize((128, 128), Image.LANCZOS)


def main():
    argparse.ArgumentParser(description=__doc__.splitlines()[0]).parse_args()
    for mod, (color, emblem, lines) in MODS.items():
        poster = framed(256, color, emblem)
        preview = pzart.titled(poster, lines, shade=(4, 5, 10), ink=(240, 242, 250))
        pzart.save(os.path.join(ROOT, mod), mod, poster, preview, icon(color))
    print(f"Wrote preview.png (256), poster.png (256), and icon.png (32) for {len(MODS)} mods")
    os.makedirs(HOLO_DIR, exist_ok=True)
    spark().save(os.path.join(HOLO_DIR, "PS_Spark.png"))
    print("Wrote PS_Spark.png (32)")
    ring_tex().save(os.path.join(HOLO_DIR, "PS_Ring.png"))
    print("Wrote PS_Ring.png (64)")
    glow_tex().save(os.path.join(HOLO_DIR, "PS_Glow.png"))
    print("Wrote PS_Glow.png (64)")
    lens_ripple_tex().save(os.path.join(HOLO_DIR, "PS_LensRipple.png"))
    print("Wrote PS_LensRipple.png (128)")
    for name, color, sign in HOLOS:
        holo_icon(color, sign).save(os.path.join(HOLO_DIR, name))
        print("Wrote", name, "(32)")


if __name__ == "__main__":
    main()
