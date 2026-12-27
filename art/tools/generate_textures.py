#!/usr/bin/env python3
"""High-resolution procedural PBR Berlin texture suite (GTA IV gritty realism + night emissives + signage).

Generates copyright-free, seamless Berlin textures:
- Gründerzeit Altbau, Klinker Brick, Modern Wohnblock, Ground-Floor Shopfront (Albedo + Night Emissive + Normal)
- Gritty Berlin Asphalt & Granite Sidewalk Normal Maps
- U6 SEV LED Destination Matrix Display ("U6 SEV · SCHIENENERSATZVERKEHR")
- Berlin Baustelle Sign & Red-White Hazard Stripes
"""
import math
import pathlib
import numpy as np
from PIL import Image, ImageDraw, ImageFont

BASE = pathlib.Path(__file__).resolve().parents[2]
OUT = BASE / "assets/textures"
OUT.mkdir(parents=True, exist_ok=True)


def hash2(x: int, y: int) -> float:
    n = (x * 374761393 + y * 668265263) ^ (x * 1274126177)
    n = (n ^ (n >> 13)) * 1274126177
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def clamp_u8(arr):
    return np.clip(arr, 0, 255).astype(np.uint8)


def save_rgb(path: pathlib.Path, arr: np.ndarray, quality: int = 90):
    img = Image.fromarray(clamp_u8(arr), mode="RGB")
    if path.suffix.lower() in (".jpg", ".jpeg"):
        img.save(path, quality=quality, optimize=True)
    else:
        img.save(path, optimize=True)
    print(f"TEXTURE {path.name} ({img.size[0]}x{img.size[1]}, {path.stat().st_size} bytes)")


def height_to_normal(height_map: np.ndarray, strength: float = 2.2) -> np.ndarray:
    h = height_map.astype(np.float32) / 255.0
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    dz = np.ones_like(h)
    length = np.sqrt(dx * dx + dy * dy + dz * dz) + 1e-6
    nx = (-dx / length) * 0.5 + 0.5
    ny = (-dy / length) * 0.5 + 0.5
    nz = (dz / length) * 0.5 + 0.5
    return np.stack([nx * 255.0, ny * 255.0, nz * 255.0], axis=-1)


def noise_grid(h: int, w: int, seed: int = 1, scale: int = 4) -> np.ndarray:
    rng = np.random.default_rng(seed)
    sh, sw = max(2, h // scale), max(2, w // scale)
    coarse = rng.random((sh, sw), dtype=np.float32)
    img = Image.fromarray((coarse * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)
    return np.asarray(img, dtype=np.float32) / 255.0 - 0.5


def draw_window_arrays(albedo, emissive, height, x0, y0, ww, wh, frame_col, sill_col, seed, warm_chance=0.38):
    H, W, _ = albedo.shape
    def rect(arr, ax0, ay0, ax1, ay1, col):
        ax0, ay0 = max(0, int(ax0)), max(0, int(ay0))
        ax1, ay1 = min(W, int(ax1)), min(H, int(ay1))
        if ax1 > ax0 and ay1 > ay0:
            arr[ay0:ay1, ax0:ax1] = col

    # Outer recess + shadow
    rect(albedo, x0 - 4, y0 - 4, x0 + ww + 4, y0 + wh + 4, (54, 52, 48))
    rect(height, x0 - 4, y0 - 4, x0 + ww + 4, y0 + wh + 4, 70)
    # Stone lintel & sill
    rect(albedo, x0 - 11, y0 - 17, x0 + ww + 11, y0 - 4, sill_col)
    rect(height, x0 - 11, y0 - 17, x0 + ww + 11, y0 - 4, 210)
    rect(albedo, x0 - 9, y0 + wh, x0 + ww + 9, y0 + wh + 13, sill_col)
    rect(height, x0 - 9, y0 + wh, x0 + ww + 9, y0 + wh + 13, 215)
    # Casement frame
    rect(albedo, x0, y0, x0 + ww, y0 + wh, frame_col)
    rect(height, x0, y0, x0 + ww, y0 + wh, 145)

    lit = hash2(seed, 19) < warm_chance
    warm_tone = hash2(seed, 71)
    gx0, gy0 = max(0, x0 + 8), max(0, y0 + 8)
    gx1, gy1 = min(W, x0 + ww - 8), min(H, y0 + wh - 8)
    if gx1 > gx0 and gy1 > gy0:
        t = np.linspace(0.0, 1.0, gy1 - gy0, dtype=np.float32)[:, None]
        u = np.linspace(0.0, 1.0, gx1 - gx0, dtype=np.float32)[None, :]
        # Subtle curtain silhouette on some windows
        curtain = (np.abs(u - 0.5) > 0.34).astype(np.float32) * 0.28
        if lit:
            if warm_tone < 0.72:
                # Warm amber Berlin apartment lamp
                r = (212 - 38 * t - 40 * curtain)
                g = (176 - 42 * t - 36 * curtain)
                b = (108 - 32 * t - 28 * curtain)
                er = (245 - 35 * t - 65 * curtain)
                eg = (190 - 40 * t - 55 * curtain)
                eb = (96 - 25 * t - 35 * curtain)
            else:
                # Cool TV/monitor blue-white apartment glow
                r = (145 - 25 * t - 30 * curtain)
                g = (176 - 25 * t - 30 * curtain)
                b = (210 - 20 * t - 30 * curtain)
                er = (128 - 22 * t - 45 * curtain)
                eg = (172 - 22 * t - 45 * curtain)
                eb = (228 - 18 * t - 45 * curtain)
            albedo[gy0:gy1, gx0:gx1, 0] = r
            albedo[gy0:gy1, gx0:gx1, 1] = g
            albedo[gy0:gy1, gx0:gx1, 2] = b
            emissive[gy0:gy1, gx0:gx1, 0] = er
            emissive[gy0:gy1, gx0:gx1, 1] = eg
            emissive[gy0:gy1, gx0:gx1, 2] = eb
        else:
            wave = np.sin((u + t) * 7.5) * 8.0
            albedo[gy0:gy1, gx0:gx1, 0] = 38 + 24 * (1.0 - t) + wave
            albedo[gy0:gy1, gx0:gx1, 1] = 52 + 28 * (1.0 - t) + wave
            albedo[gy0:gy1, gx0:gx1, 2] = 68 + 32 * (1.0 - t) + wave * 1.1
        height[gy0:gy1, gx0:gx1] = 40

    # Berliner Sprossenfenster crossbars (also occlude emissive!)
    mx = x0 + ww // 2
    my = y0 + int(wh * 0.34)
    rect(albedo, mx - 4, y0, mx + 4, y0 + wh, frame_col)
    rect(albedo, x0, my - 4, x0 + ww, my + 4, frame_col)
    rect(emissive, mx - 4, y0, mx + 4, y0 + wh, (0, 0, 0))
    rect(emissive, x0, my - 4, x0 + ww, my + 4, (0, 0, 0))
    rect(height, mx - 4, y0, mx + 4, y0 + wh, 145)
    rect(height, x0, my - 4, x0 + ww, my + 4, 145)


def build_altbau(w=1024, h=1024):
    """Gritty GTA-IV-inspired Berlin Gründerzeit Altbau with stucco weathering & night windows."""
    albedo = np.full((h, w, 3), (194, 177, 148), dtype=np.float32)
    emissive = np.zeros((h, w, 3), dtype=np.float32)
    height = np.full((h, w), 140.0, dtype=np.float32)

    # Multi-scale gritty plaster & vertical rain streak weathering
    n1 = noise_grid(h, w, seed=11, scale=2) * 18.0
    n2 = noise_grid(h, w, seed=12, scale=16) * 20.0
    streaks = noise_grid(h // 8, w, seed=13, scale=4)
    streaks = np.asarray(Image.fromarray(((streaks + 0.5) * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR), dtype=np.float32) / 255.0 - 0.5
    grime = (n1 + n2 + streaks * 18.0)[:, :, None]
    albedo += grime
    height += n1 * 0.7 + n2 * 0.4

    floors, cols = 4, 4
    fh, cw = h // floors, w // cols
    for f in range(floors):
        fy = f * fh
        albedo[fy:fy + 18, :] = np.array((176, 162, 134)) + n1[fy:fy + 18, :, None] * 0.5
        albedo[fy + 18:fy + 25, :] = (118, 106, 88)
        height[fy:fy + 18, :] = 195
        height[fy + 18:fy + 25, :] = 105
        for c in range(cols):
            draw_window_arrays(albedo, emissive, height, c * cw + 58, fy + 48, cw - 116, fh - 86,
                               (232, 228, 218), (212, 200, 178), f * 31 + c * 17, warm_chance=0.42)

    save_rgb(OUT / "berlin_altbau_facade.png", albedo)
    save_rgb(OUT / "berlin_altbau_emissive.png", emissive)
    save_rgb(OUT / "berlin_altbau_normal.png", height_to_normal(height, 2.4))


def build_klinker(w=1024, h=1024):
    """Berlin Klinker dark red-brown brick facade with mortar depth & warm night windows."""
    albedo = np.zeros((h, w, 3), dtype=np.float32)
    emissive = np.zeros((h, w, 3), dtype=np.float32)
    height = np.full((h, w), 160.0, dtype=np.float32)

    yy, xx = np.mgrid[0:h, 0:w]
    by = yy // 16
    off = (by % 2) * 24
    bx = (xx + off) // 48
    mortar = ((yy % 16) < 2) | (((xx + off) % 48) < 2)

    bhash = (((bx * 374761393 + by * 668265263) ^ (bx * 1274126177)) & 0xFF) / 255.0 - 0.5
    grain = noise_grid(h, w, seed=21, scale=2) * 14.0
    weather = noise_grid(h, w, seed=22, scale=20) * 18.0
    albedo[:, :, 0] = 136 + bhash * 38 + grain + weather
    albedo[:, :, 1] = 68 + bhash * 20 + grain * 0.7 + weather * 0.6
    albedo[:, :, 2] = 52 + bhash * 16 + grain * 0.6 + weather * 0.5
    albedo[mortar] = (128, 120, 110)
    height[mortar] = 78.0
    height[~mortar] = 168.0 + bhash[~mortar] * 18.0 + grain[~mortar] * 0.6

    floors, cols = 4, 4
    fh, cw = h // floors, w // cols
    for f in range(floors):
        fy = f * fh
        albedo[fy:fy + 10, :] = (102, 54, 42)
        height[fy:fy + 10, :] = 190
        for c in range(cols):
            draw_window_arrays(albedo, emissive, height, c * cw + 56, fy + 46, cw - 112, fh - 84,
                               (48, 52, 56), (168, 160, 146), f * 53 + c * 29, warm_chance=0.38)

    save_rgb(OUT / "berlin_klinker_facade.png", albedo)
    save_rgb(OUT / "berlin_klinker_emissive.png", emissive)
    save_rgb(OUT / "berlin_klinker_normal.png", height_to_normal(height, 2.8))


def build_modern(w=1024, h=1024):
    """Weathered Berlin 1960s-2000s Wohnblock / Plattenbau with balconies & night windows."""
    albedo = np.full((h, w, 3), (166, 168, 166), dtype=np.float32)
    emissive = np.zeros((h, w, 3), dtype=np.float32)
    height = np.full((h, w), 140.0, dtype=np.float32)

    n1 = noise_grid(h, w, seed=31, scale=3) * 14.0
    n2 = noise_grid(h, w, seed=32, scale=24) * 16.0
    albedo += (n1 + n2)[:, :, None]

    floors, cols = 4, 4
    fh, cw = h // floors, w // cols
    for f in range(floors):
        fy = f * fh
        albedo[fy:fy + 14, :] = (124, 128, 130)
        albedo[fy + 14:fy + 19, :] = (86, 90, 94)
        height[fy:fy + 14, :] = 185
        for c in range(cols):
            wx = c * cw + 34
            wy = fy + 42
            draw_window_arrays(albedo, emissive, height, wx, wy, cw - 68, fh - 82,
                               (216, 220, 224), (138, 142, 146), f * 41 + c * 11, warm_chance=0.45)
            if c % 2 == 1:
                albedo[fy + fh - 64:fy + fh - 16, wx - 6:wx + cw - 62] = (84, 96, 108)
                albedo[fy + fh - 68:fy + fh - 62, wx - 6:wx + cw - 62] = (54, 60, 66)
                emissive[fy + fh - 64:fy + fh - 16, wx - 6:wx + cw - 62] = (0, 0, 0)
                height[fy + fh - 68:fy + fh - 16, wx - 6:wx + cw - 62] = 205

    save_rgb(OUT / "berlin_modern_facade.png", albedo)
    save_rgb(OUT / "berlin_modern_emissive.png", emissive)


def build_shopfront(w=1024, h=512):
    """Berlin ground-floor commercial row (fictional Späti/Café/Bäckerei) + glowing night windows."""
    albedo = np.full((h, w, 3), (150, 144, 136), dtype=np.float32)
    emissive = np.zeros((h, w, 3), dtype=np.float32)
    albedo += noise_grid(h, w, seed=41, scale=3)[:, :, None] * 14.0
    albedo[0:28, :] = (128, 122, 114)
    albedo[28:36, :] = (80, 76, 70)
    albedo[h - 42:h, :] = (82, 80, 78)

    awnings = [(32, 86, 56), (136, 46, 40), (40, 66, 110), (146, 98, 28)]
    sign_glow = [(90, 225, 140), (240, 110, 82), (96, 175, 250), (248, 198, 72)]
    bays = 4
    bw = w // bays
    for b in range(bays):
        bx = b * bw
        albedo[132:h - 42, bx + 22:bx + bw - 22] = (44, 42, 40)
        # Warm glowing shop interior
        gh = (h - 52) - 144
        t = np.linspace(0.0, 1.0, gh, dtype=np.float32)[:, None]
        albedo[144:h - 52, bx + 32:bx + bw - 32, 0] = 218 - 55 * t
        albedo[144:h - 52, bx + 32:bx + bw - 32, 1] = 178 - 54 * t
        albedo[144:h - 52, bx + 32:bx + bw - 32, 2] = 114 - 42 * t
        emissive[144:h - 52, bx + 32:bx + bw - 32, 0] = 240 - 45 * t
        emissive[144:h - 52, bx + 32:bx + bw - 32, 1] = 192 - 48 * t
        emissive[144:h - 52, bx + 32:bx + bw - 32, 2] = 108 - 35 * t

        # Door frame
        albedo[140:h - 42, bx + bw - 92:bx + bw - 26] = (58, 48, 42)
        emissive[140:h - 42, bx + bw - 92:bx + bw - 26] = (0, 0, 0)
        albedo[156:h - 110, bx + bw - 82:bx + bw - 36] = (86, 114, 134)
        emissive[156:h - 110, bx + bw - 82:bx + bw - 36] = (140, 115, 76)

        # Striped awning
        ac = awnings[b % len(awnings)]
        for sx in range(bx + 14, bx + bw - 14, 16):
            col = ac if ((sx // 16) % 2 == 0) else (222, 218, 208)
            albedo[84:136, sx:min(bx + bw - 14, sx + 16)] = col

        # Glowing Kiez neon fascia sign bar (brand-free)
        albedo[44:82, bx + 18:bx + bw - 18] = ac
        emissive[50:76, bx + 28:bx + bw - 28] = sign_glow[b % len(sign_glow)]

    save_rgb(OUT / "berlin_shopfront.png", albedo)
    save_rgb(OUT / "berlin_shopfront_emissive.png", emissive)


def build_road_normals(w=512, h=512):
    """Generates gritty Berlin asphalt & granite sidewalk normal maps for wet reflections & sun glint."""
    asph_h = 128.0 + noise_grid(h, w, seed=61, scale=1) * 48.0 + noise_grid(h, w, seed=62, scale=6) * 28.0
    save_rgb(OUT / "berlin_asphalt_normal.png", height_to_normal(asph_h, 2.6))

    # Berlin Gehweg (large center granite slabs + small cobblestone border)
    yy, xx = np.mgrid[0:h, 0:w]
    sw_h = np.full((h, w), 150.0, dtype=np.float32)
    grout = ((yy % 64) < 3) | ((xx % 64) < 3)
    sw_h[grout] = 60.0
    sw_h += noise_grid(h, w, seed=63, scale=2) * 22.0
    save_rgb(OUT / "berlin_sidewalk_normal.png", height_to_normal(sw_h, 2.8))


def _load_font(size: int):
    for p in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
    ):
        if pathlib.Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def build_berlin_signs():
    """Creates LED destination matrix for the U6 SEV bus + Berlin Baustelle sign + hazard stripes."""
    # 1. U6 SEV LED Matrix Display (512x128)
    img = Image.new("RGB", (512, 128), (10, 12, 14))
    draw = ImageDraw.Draw(img)
    f_big = _load_font(56)
    f_small = _load_font(24)
    # Purple-violet U6 line box (classic U6 identity color, original layout)
    draw.rectangle([10, 14, 118, 114], fill=(122, 74, 158))
    draw.text((24, 30), "U6", fill=(255, 255, 255), font=f_big)
    # Amber LED matrix text
    draw.text((134, 20), "SEV ERSATZ", fill=(255, 178, 24), font=_load_font(44))
    draw.text((136, 78), "ALT-TEGEL <-> LEOPOLDPLATZ", fill=(255, 152, 20), font=f_small)
    # Subtle LED dot-matrix scanlines
    arr = np.asarray(img, dtype=np.float32)
    arr[::3, :, :] *= 0.82
    save_rgb(OUT / "u6_sev_display.png", arr)

    # 2. Berlin Baustelle Sign (512x256)
    bimg = Image.new("RGB", (512, 256), (242, 240, 232))
    bdraw = ImageDraw.Draw(bimg)
    bdraw.rectangle([8, 8, 504, 248], outline=(210, 32, 24), width=12)
    bdraw.rectangle([22, 22, 490, 96], fill=(246, 194, 22))
    bdraw.text((54, 32), "BAUSTELLE U6", fill=(20, 20, 22), font=_load_font(46))
    bdraw.text((48, 118), "SCHIENENERSATZVERKEHR", fill=(24, 24, 26), font=_load_font(28))
    bdraw.text((78, 172), "LANGSAM FAHREN · BERLIN", fill=(195, 32, 24), font=_load_font(26))
    save_rgb(OUT / "baustelle_sign.png", np.asarray(bimg))

    # 3. Red-White Diagonal Hazard Stripes (256x256)
    yy, xx = np.mgrid[0:256, 0:256]
    stripe = (((xx + yy) // 32) % 2) == 0
    harr = np.zeros((256, 256, 3), dtype=np.uint8)
    harr[stripe] = (224, 30, 24)
    harr[~stripe] = (242, 242, 238)
    save_rgb(OUT / "hazard_stripes.png", harr)


def _make_sign(filename: str, bg: tuple, border: tuple, accent_bg: tuple, title: str, subtitle: str, title_col=(255, 255, 255), sub_col=(245, 240, 220), w=512, h=192):
    img = Image.new("RGB", (w, h), bg)
    draw = ImageDraw.Draw(img)
    draw.rectangle([4, 4, w - 5, h - 5], outline=border, width=8)
    draw.rectangle([14, 14, w - 15, int(h * 0.58)], fill=accent_bg)
    draw.text((26, 26), title, fill=title_col, font=_load_font(40))
    draw.text((26, int(h * 0.64)), subtitle, fill=sub_col, font=_load_font(23))
    save_rgb(OUT / filename, np.asarray(img))


def build_shop_and_ad_signs():
    """Generates crisp illuminated Berlin shop signs & fictional Berlin facade advertising billboards."""
    # Enterable building signs (illuminated storefront fascia boards)
    _make_sign(
        "sign_baeckerei.png", (52, 30, 14), (242, 186, 68), (156, 88, 24),
        "KIEZ-BÄCKEREI", "FRISCHE BRÖTCHEN · BROT · KAFFEE",
        title_col=(255, 244, 210), sub_col=(250, 214, 128),
    )
    _make_sign(
        "sign_spaeti.png", (10, 38, 48), (48, 225, 245), (14, 122, 142),
        "SPÄTI 24/7 KIEZ", "GETRÄNKE · DÖNER · SNACKS · ANKAUF",
        title_col=(240, 255, 255), sub_col=(145, 248, 255),
    )
    _make_sign(
        "sign_elektronik.png", (12, 22, 54), (66, 156, 255), (24, 72, 188),
        "BERLIN ELEKTRONIK", "4K SMART-TV · HI-FI · SCANNER",
        title_col=(255, 255, 255), sub_col=(186, 224, 255),
    )
    _make_sign(
        "sign_waffen.png", (38, 12, 14), (235, 58, 44), (154, 24, 22),
        "KIEZ-WAFFENLADEN", "AUSRÜSTUNG · SCHUTZWESTEN · TASER",
        title_col=(255, 236, 228), sub_col=(255, 178, 148),
    )
    _make_sign(
        "sign_autohaus.png", (28, 24, 22), (250, 146, 28), (196, 86, 14),
        "AUTO-CENTER BERLIN", "SPORTWAGEN · SUV · TUNING · SHOWROOM",
        title_col=(255, 248, 236), sub_col=(255, 206, 124),
    )
    _make_sign(
        "sign_werkstatt.png", (14, 38, 22), (42, 224, 118), (18, 132, 64),
        "KIEZ-WERKSTATT", "REPARATUR · LACKIERUNG · 120 €",
        title_col=(236, 255, 242), sub_col=(156, 248, 192),
    )
    _make_sign(
        "sign_safehouse.png", (34, 18, 52), (186, 108, 255), (104, 46, 168),
        "ALTBAU-WOHNUNG", "DEIN VERSTECK · SCHLAFEN · SPEICHERN",
        title_col=(248, 236, 255), sub_col=(214, 178, 255),
    )

    # Fictional Berlin street & building facade advertising billboards (zero real brands!)
    _make_sign(
        "ad_spree_cola.png", (145, 18, 24), (255, 235, 180), (196, 24, 30),
        "SPREE-COLA EISKALT!", "JETZT IM KIEZ-SPÄTI · 100% BERLIN",
        title_col=(255, 255, 255), sub_col=(255, 232, 165), w=512, h=256,
    )
    _make_sign(
        "ad_u6_sev.png", (24, 24, 28), (245, 196, 22), (122, 68, 166),
        "U6 ERSATZVERKEHR", "GELBE BUSSE: ALT-TEGEL <-> WEDDING",
        title_col=(255, 255, 255), sub_col=(255, 212, 46), w=512, h=256,
    )
    _make_sign(
        "ad_curry_koenig.png", (42, 16, 8), (252, 176, 24), (212, 92, 16),
        "CURRY-KÖNIG BERLIN", "SCHARF ODER MILD · SCHRIPPE GRATIS!",
        title_col=(255, 250, 224), sub_col=(255, 222, 128), w=512, h=256,
    )
    _make_sign(
        "ad_pankow_rs.png", (16, 18, 24), (220, 38, 38), (44, 48, 58),
        "NEU: PANKOW RS V8", "JETZT IM AUTO-CENTER BERLIN TESTEN!",
        title_col=(255, 76, 68), sub_col=(228, 234, 242), w=512, h=256,
    )
    _make_sign(
        "ad_tv_sale.png", (14, 36, 92), (82, 206, 255), (28, 92, 212),
        "4K SMART-TV WOCHEN!", "BERLIN ELEKTRONIK · SUPER-PREISE",
        title_col=(255, 255, 255), sub_col=(186, 242, 255), w=512, h=256,
    )


def main():
    build_altbau()
    build_klinker()
    build_modern()
    build_shopfront()
    build_road_normals()
    build_berlin_signs()
    build_shop_and_ad_signs()


if __name__ == "__main__":
    main()
