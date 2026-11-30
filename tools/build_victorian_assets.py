from __future__ import annotations

from collections import deque
import json
import math
from pathlib import Path
import sys
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "godot_client" / "assets" / "sprites"
BRAIN = Path(r"C:\Users\ASUS TUF\.gemini\antigravity\brain\ff5d0d91-910b-44c5-a94c-a66d9c495df5")
AUDIT_PATH = BRAIN / "scratch" / "extracted_sprites_audit.png"
UI_AUDIT_PATH = BRAIN / "scratch" / "ui_designs_audit.png"

sys.path.insert(0, str(ROOT / "backend"))
from app.engine.loader import load_rules  # noqa: E402

RGBA = tuple[int, int, int, int]
CLEAR: RGBA = (0, 0, 0, 0)
INK: RGBA = (12, 9, 16, 255)


def ensure_dir(p: Path) -> None:
    p.mkdir(parents=True, exist_ok=True)


def save_png(img: Image.Image, rel_path: str) -> Image.Image:
    p = OUT / rel_path
    ensure_dir(p.parent)
    img.save(p, format="PNG")
    return img


def hex_rgba(h: str, a: int = 255) -> RGBA:
    s = h.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def mix_col(c1: RGBA, c2: RGBA, t: float) -> RGBA:
    t = max(0.0, min(1.0, t))
    return (
        int(c1[0] * (1.0 - t) + c2[0] * t),
        int(c1[1] * (1.0 - t) + c2[1] * t),
        int(c1[2] * (1.0 - t) + c2[2] * t),
        int(c1[3] * (1.0 - t) + c2[3] * t),
    )


def color_dist(a: tuple[int, int, int], b: tuple[int, int, int]) -> float:
    return math.sqrt((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2)


def median_rgb(samples: list[tuple[int, int, int]]) -> tuple[int, int, int]:
    rs = sorted(s[0] for s in samples)
    gs = sorted(s[1] for s in samples)
    bs = sorted(s[2] for s in samples)
    mid = len(samples) // 2
    return (rs[mid], gs[mid], bs[mid])


def extract_sprite_bfs(
    crop: Image.Image,
    target_size: int = 64,
    *,
    bg_tol: float = 34.0,
    max_bg_lum: float = 105.0,
    max_bg_sat: float = 34.0,
    remove_shadow: bool = True,
    pad: int = 2,
) -> Image.Image:
    """Remove slate/cathedral stone backdrops using contrast-barrier BFS while keeping 1px black ink outlines."""
    rgb = crop.convert("RGB")
    w, h = rgb.size
    px = rgb.load()

    samples: list[tuple[int, int, int]] = []
    for y in range(4, max(8, int(h * 0.45)), 3):
        for x in (2, 6, 10, w - 3, w - 7, w - 11):
            if 0 <= x < w:
                samples.append(px[x, y])
    for x in range(8, w - 8, 10):
        samples.append(px[x, 2])
    bg_ref = median_rgb(samples) if samples else (32, 36, 46)
    bg_lum = (bg_ref[0] + bg_ref[1] + bg_ref[2]) / 3.0

    is_core = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            lum = (r + g + b) / 3.0
            sat = max(r, g, b) - min(r, g, b)
            d_ref = color_dist((r, g, b), bg_ref)
            if sat >= 36 or (lum >= max(bg_lum + 30.0, 82.0) and d_ref >= 34.0):
                is_core[y][x] = True

    barrier = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            if is_core[y][x]:
                barrier[y][x] = True
                continue
            r, g, b = px[x, y]
            lum = (r + g + b) / 3.0
            sat = max(r, g, b) - min(r, g, b)
            if lum < 24.0 or sat >= 28 or color_dist((r, g, b), bg_ref) > bg_tol + 10:
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        ny, nx = y + dy, x + dx
                        if 0 <= ny < h and 0 <= nx < w and is_core[ny][nx]:
                            barrier[y][x] = True
                            break
                    if barrier[y][x]:
                        break

    def is_bg_pixel(x: int, y: int) -> bool:
        if barrier[y][x]:
            return False
        c = px[x, y]
        sat = max(c) - min(c)
        lum = (c[0] + c[1] + c[2]) / 3.0
        d = color_dist(c, bg_ref)
        if d <= bg_tol and sat <= max_bg_sat:
            return True
        if sat <= max_bg_sat and lum <= max_bg_lum and lum >= 6.0 and d <= bg_tol + 18.0:
            return True
        if remove_shadow and y > int(h * 0.72) and sat <= 24 and lum <= bg_lum + 18.0:
            return True
        return False

    bg_mask = [[False] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        for y in (0, 1, h - 1, h - 2):
            if 0 <= y < h and is_bg_pixel(x, y) and not bg_mask[y][x]:
                bg_mask[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, 1, w - 1, w - 2):
            if 0 <= x < w and is_bg_pixel(x, y) and not bg_mask[y][x]:
                bg_mask[y][x] = True
                q.append((x, y))

    while q:
        cx, cy = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = cx + dx, cy + dy
            if 0 <= nx < w and 0 <= ny < h and not bg_mask[ny][nx]:
                if is_bg_pixel(nx, ny):
                    bg_mask[ny][nx] = True
                    q.append((nx, ny))

    rgba = rgb.convert("RGBA")
    apx = rgba.load()
    for y in range(h):
        for x in range(w):
            if bg_mask[y][x]:
                apx[x, y] = CLEAR

    visited = [[False] * w for _ in range(h)]
    comps: list[list[tuple[int, int]]] = []
    for y in range(h):
        for x in range(w):
            if not bg_mask[y][x] and not visited[y][x]:
                comp: list[tuple[int, int]] = []
                dq: deque[tuple[int, int]] = deque([(x, y)])
                visited[y][x] = True
                while dq:
                    ux, uy = dq.popleft()
                    comp.append((ux, uy))
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                        vx, vy = ux + dx, uy + dy
                        if 0 <= vx < w and 0 <= vy < h and not bg_mask[vy][vx] and not visited[vy][vx]:
                            visited[vy][vx] = True
                            dq.append((vx, vy))
                comps.append(comp)
    if comps:
        max_len = max(len(c) for c in comps)
        min_keep = max(24, int(max_len * 0.012))
        for comp in comps:
            if len(comp) < min_keep:
                for ux, uy in comp:
                    apx[ux, uy] = CLEAR

    bbox = rgba.getbbox()
    if not bbox:
        return Image.new("RGBA", (target_size, target_size), CLEAR)

    trimmed = rgba.crop(bbox)
    tw, th = trimmed.size
    inner = target_size - pad * 2
    scale = min(inner / max(1, tw), inner / max(1, th))
    nw = max(1, int(round(tw * scale)))
    nh = max(1, int(round(th * scale)))

    r, g, b, a = trimmed.split()
    premult = Image.merge(
        "RGBA",
        (ImageChops.multiply(r, a), ImageChops.multiply(g, a), ImageChops.multiply(b, a), a),
    )
    resized = premult.resize((nw, nh), Image.Resampling.LANCZOS)
    rpx = resized.load()
    for yy in range(nh):
        for xx in range(nw):
            rr, gg, bb, aa = rpx[xx, yy]
            if aa < 92:
                rpx[xx, yy] = CLEAR
            else:
                inv = 255.0 / max(1, aa)
                rpx[xx, yy] = (
                    min(255, int(rr * inv)),
                    min(255, int(gg * inv)),
                    min(255, int(bb * inv)),
                    255 if aa >= 170 else min(255, int(aa * 1.15)),
                )

    canvas = Image.new("RGBA", (target_size, target_size), CLEAR)
    ox = (target_size - nw) // 2
    oy = target_size - pad - nh
    canvas.paste(resized, (ox, max(pad // 2, oy)), resized)
    return canvas


def alpha_flood_edges(img: Image.Image, tol: float = 34.0, max_lum: float = 72.0) -> Image.Image:
    """Alpha-key dark outer perimeter pixels while keeping bright/saturated filigree & objects intact."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    samples: list[tuple[int, int, int]] = []
    for x in (0, 2, w - 1, w - 3):
        for y in range(0, h, max(1, h // 10)):
            samples.append(px[x, y][:3])
    for y in (0, 2, h - 1, h - 3):
        for x in range(0, w, max(1, w // 10)):
            samples.append(px[x, y][:3])
    bg_ref = median_rgb(samples) if samples else (14, 12, 18)

    def can_clear(x: int, y: int) -> bool:
        r, g, b, a = px[x, y]
        if a == 0:
            return True
        lum = (r + g + b) / 3.0
        sat = max(r, g, b) - min(r, g, b)
        d = color_dist((r, g, b), bg_ref)
        return (d <= tol or lum <= max_lum) and sat <= 28

    vis = [[False] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        for y in (0, h - 1):
            if can_clear(x, y) and not vis[y][x]:
                vis[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            if can_clear(x, y) and not vis[y][x]:
                vis[y][x] = True
                q.append((x, y))
    while q:
        cx, cy = q.popleft()
        px[cx, cy] = CLEAR
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = cx + dx, cy + dy
            if 0 <= nx < w and 0 <= ny < h and not vis[ny][nx]:
                if can_clear(nx, ny):
                    vis[ny][nx] = True
                    q.append((nx, ny))
    return rgba


def make_anim_strip(idle: Image.Image, accent: RGBA | None = None) -> Image.Image:
    sz = idle.width
    strip = Image.new("RGBA", (sz * 4, sz), CLEAR)
    strip.paste(idle, (0, 0), idle)

    f1 = Image.new("RGBA", (sz, sz), CLEAR)
    f1.paste(idle, (0, 1), idle)
    strip.paste(f1, (sz, 0), f1)

    f2 = Image.new("RGBA", (sz, sz), CLEAR)
    bright = ImageEnhance.Brightness(idle).enhance(1.06)
    f2.paste(bright, (1, 0), bright)
    strip.paste(f2, (sz * 2, 0), f2)

    f3 = Image.new("RGBA", (sz, sz), CLEAR)
    f3.paste(idle, (0, -1), idle)
    if accent is not None:
        d = ImageDraw.Draw(f3)
        for sx, sy in ((int(sz * 0.20), int(sz * 0.24)), (int(sz * 0.80), int(sz * 0.28))):
            d.ellipse((sx - 1, sy - 1, sx + 1, sy + 1), fill=accent)
            d.point((sx, sy), fill=(255, 255, 255, 230))
    strip.paste(f3, (sz * 3, 0), f3)
    return strip


def extract_vfx_black_bg(crop: Image.Image, target_size: int = 128) -> Image.Image:
    rgb = crop.convert("RGB")
    w, h = rgb.size
    src = rgb.load()
    rgba = Image.new("RGBA", (w, h), CLEAR)
    dst = rgba.load()
    for y in range(h):
        for x in range(w):
            r, g, b = src[x, y]
            mx = max(r, g, b)
            if mx <= 18:
                continue
            alpha = min(255, int((mx - 14) * 1.45))
            boost = 255.0 / max(1, mx) if mx < 160 else 1.0
            scale_c = 1.0 + (boost - 1.0) * 0.35
            dst[x, y] = (
                min(255, int(r * scale_c)),
                min(255, int(g * scale_c)),
                min(255, int(b * scale_c)),
                alpha,
            )
    return rgba.resize((target_size, target_size), Image.Resampling.LANCZOS)


def draw_gilded_portrait_frame(img: Image.Image, glow_col: RGBA = (222, 178, 92, 255)) -> None:
    d = ImageDraw.Draw(img)
    w, h = img.size
    d.rectangle((0, 0, w - 1, h - 1), outline=(14, 11, 18, 255), width=2)
    d.rectangle((2, 2, w - 3, h - 3), outline=(146, 104, 40, 255), width=2)
    d.rectangle((4, 4, w - 5, h - 5), outline=(228, 184, 96, 255), width=2)
    d.rectangle((6, 6, w - 7, h - 7), outline=(92, 64, 24, 255), width=1)
    for cx, cy in ((9, 9), (w - 10, 9), (9, h - 10), (w - 10, h - 10)):
        d.polygon([(cx, cy - 5), (cx + 5, cy), (cx, cy + 5), (cx - 5, cy)], fill=(250, 224, 152, 255), outline=(18, 12, 20, 255))
    d.polygon([(w // 2, 1), (w // 2 + 6, 6), (w // 2, 11), (w // 2 - 6, 6)], fill=glow_col, outline=(18, 12, 20, 255))


def draw_soft_orb(im: Image.Image, cx: int, cy: int, rad: int, col: RGBA) -> None:
    overlay = Image.new("RGBA", im.size, CLEAR)
    d = ImageDraw.Draw(overlay)
    for r in range(rad, 0, -1):
        alpha = int(82 * (1.0 - (r / max(1, rad)) ** 1.3))
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(col[0], col[1], col[2], alpha))
    d.ellipse((cx - 1, cy - 1, cx + 1, cy + 1), fill=(255, 255, 255, 210))
    composed = Image.alpha_composite(im, overlay)
    im.paste(composed)


def build_framed_portrait_strip_from_crop(face_crop: Image.Image, accent: RGBA) -> Image.Image:
    base = Image.new("RGBA", (128, 128), (16, 14, 24, 255))
    inner_src = face_crop.convert("RGBA")
    iw, ih = inner_src.size
    side = min(iw, ih)
    sq_crop = inner_src.crop(((iw - side) // 2, 0, (iw - side) // 2 + side, side)).resize((114, 114), Image.Resampling.LANCZOS)
    base.paste(sq_crop, (7, 7), sq_crop)
    draw_gilded_portrait_frame(base, accent)

    strip = Image.new("RGBA", (512, 128), CLEAR)
    strip.paste(base, (0, 0), base)

    f1 = base.copy()
    f1_inner = f1.crop((8, 10, 120, 120))
    f1.paste(f1_inner, (8, 9))
    draw_soft_orb(f1, 20, 24, 8, accent)
    draw_soft_orb(f1, 108, 26, 8, accent)
    draw_gilded_portrait_frame(f1, accent)
    strip.paste(f1, (128, 0), f1)

    f2 = ImageEnhance.Brightness(base).enhance(0.94)
    draw_gilded_portrait_frame(f2, accent)
    strip.paste(f2, (256, 0), f2)

    f3 = ImageEnhance.Brightness(base).enhance(1.14)
    for sx, sy, sr in ((22, 34, 11), (104, 30, 11), (26, 94, 10), (100, 90, 10), (64, 20, 9)):
        draw_soft_orb(f3, sx, sy, sr, accent)
    draw_gilded_portrait_frame(f3, accent)
    strip.paste(f3, (384, 0), f3)
    return strip


def harvest_concept_ui_chrome(rules) -> tuple[dict[str, Image.Image], dict[str, Image.Image]]:
    """Harvest ALL real painted UI chrome, Tarot cards, backdrops, icons, and tiles from concept_8..12."""
    ui_imgs: dict[str, Image.Image] = {}
    tarot_imgs: dict[str, Image.Image] = {}

    c8 = Image.open(BRAIN / "concept_8_ui_dungeon_raid_hud_1795983271324.jpg").convert("RGBA")
    c9 = Image.open(BRAIN / "concept_9_ui_pathways_grimoire_1795983272309.jpg").convert("RGBA")
    c10 = Image.open(BRAIN / "concept_10_ui_npc_army_selector_1795983275161.jpg").convert("RGBA")

    # =========================================================================
    # 1. CONCEPT 9 — Grimoire Banner, Filigree 9-Slice Frames, Wax Seal, Pedestal, BG Curtain & Tarot Cards
    # =========================================================================

    # 1a) victorian_header_banner (512x84)
    raw_banner = c9.crop((320, 14, 1056, 82))
    # Tile pure border molding slice from x=35..43 inside raw_banner (between left diamond and "CRIMSON" text) before clearing center text
    ban_clean = raw_banner.copy()
    clean_slice = raw_banner.crop((35, 0, 43, raw_banner.height))
    for tx in range(44, raw_banner.width - 44, 8):
        ban_clean.paste(clean_slice, (tx, 0))
    ban_resized = alpha_flood_edges(ban_clean.resize((512, 84), Image.Resampling.LANCZOS), tol=30.0, max_lum=46.0)
    bd = ImageDraw.Draw(ban_resized)
    for yy in range(20, 64):
        t_y = abs((yy - 42) / 22.0)
        bd.line((44, yy, 468, yy), fill=mix_col((62, 16, 26, 246), (26, 8, 14, 248), t_y))
    save_png(ban_resized, "ui/victorian_header_banner.png")
    ui_imgs["victorian_header_banner"] = ban_resized

    # 1b) 192x192 ornate 9-slice frames with pure outer brass rails & clean interior (zero diamond/spike bleed!)
    def build_filigree_9slice(src_img: Image.Image, corner_box: tuple[int, int, int, int], center_col: RGBA, border_tint: tuple[float, float, float] | None = None, inner_accent: RGBA = (140, 102, 42, 235)) -> Image.Image:
        corner = alpha_flood_edges(src_img.crop(corner_box).convert("RGBA"), tol=24.0, max_lum=36.0).resize((40, 40), Image.Resampling.LANCZOS)
        if border_tint is not None:
            r, g, b, a = corner.split()
            r = r.point(lambda v: min(255, int(v * border_tint[0])))
            g = g.point(lambda v: min(255, int(v * border_tint[1])))
            b = b.point(lambda v: min(255, int(v * border_tint[2])))
            corner = Image.merge("RGBA", (r, g, b, a))
        frame = Image.new("RGBA", (192, 192), CLEAR)
        # Sample strictly the outermost 14px brass frame rim so no diamond bullets or divider dashes tile!
        h_rail = corner.crop((32, 0, 40, 14))
        for rx in range(40, 152, 8):
            frame.paste(h_rail, (rx, 0))
        h_rail_bot = h_rail.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        for rx in range(40, 152, 8):
            frame.paste(h_rail_bot, (rx, 192 - 14))
        v_rail = corner.crop((0, 32, 14, 40))
        for ry in range(40, 152, 8):
            frame.paste(v_rail, (0, ry))
        v_rail_r = v_rail.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        for ry in range(40, 152, 8):
            frame.paste(v_rail_r, (192 - 14, ry))
        frame.paste(corner, (0, 0), corner)
        frame.paste(corner.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (192 - 40, 0), corner.transpose(Image.Transpose.FLIP_LEFT_RIGHT))
        frame.paste(corner.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, 192 - 40), corner.transpose(Image.Transpose.FLIP_TOP_BOTTOM))
        br = corner.transpose(Image.Transpose.FLIP_LEFT_RIGHT).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        frame.paste(br, (192 - 40, 192 - 40), br)
        # Wipe any inward corner scroll debris inside (36..156, 36..156) so 9-slice center region is 100% pure flat fill!
        fpx = frame.load()
        for yy in range(36, 156):
            for xx in range(36, 156):
                fpx[xx, yy] = CLEAR
        fill_layer = Image.new("RGBA", (192, 192), CLEAR)
        fd = ImageDraw.Draw(fill_layer)
        fd.rounded_rectangle((12, 12, 179, 179), radius=8, fill=center_col, outline=inner_accent, width=2)
        composed = Image.alpha_composite(fill_layer, frame)
        return alpha_flood_edges(composed, tol=22.0, max_lum=34.0)

    fgold = build_filigree_9slice(c9, (46, 104, 102, 160), (16, 13, 22, 238))
    save_png(fgold, "ui/victorian_frame_gold.png")
    ui_imgs["victorian_frame_gold"] = fgold

    fparch = build_filigree_9slice(c9, (944, 102, 1000, 158), (29, 23, 17, 240), border_tint=(1.04, 0.96, 0.88))
    save_png(fparch, "ui/victorian_frame_parchment.png")
    ui_imgs["victorian_frame_parchment"] = fparch

    fvelv = build_filigree_9slice(c9, (46, 104, 102, 160), (34, 11, 19, 240), border_tint=(1.06, 0.92, 0.84), inner_accent=(156, 38, 52, 240))
    save_png(fvelv, "ui/victorian_frame_velvet.png")
    ui_imgs["victorian_frame_velvet"] = fvelv

    # 1c) wax_seal_crimson (96x96) tightly masked around red wax seal so zero "Progress" text bleeds
    raw_seal = c9.crop((1114, 77, 1166, 129)).resize((96, 96), Image.Resampling.LANCZOS)
    seal_px = raw_seal.load()
    for yy in range(96):
        for xx in range(96):
            dist = math.hypot(xx - 48, yy - 48)
            r, g, b, _ = seal_px[xx, yy]
            is_parchment_txt = (r > 130 and g > 110 and b > 90 and (r - b) < 55)
            if dist > 44 or (dist > 34 and (max(r, g, b) < 55 or is_parchment_txt)):
                seal_px[xx, yy] = CLEAR
    save_png(raw_seal, "ui/wax_seal_crimson.png")
    ui_imgs["wax_seal_crimson"] = raw_seal

    # 1d) ritual_pedestal (440x154) solid dark elliptical disc + real painted brass runes & side trim
    ped_raw = c9.crop((462, 406, 914, 520)).resize((440, 148), Image.Resampling.LANCZOS)
    ped = alpha_flood_edges(ped_raw, tol=30.0, max_lum=52.0)
    # Composite solid dark stone base ellipse inside brass rim so alpha flood never punches holes in upper disc
    stone_base = Image.new("RGBA", (440, 148), CLEAR)
    sd_b = ImageDraw.Draw(stone_base)
    sd_b.ellipse((34, 6, 406, 114), fill=(24, 17, 26, 255))
    ped = Image.alpha_composite(stone_base, ped)
    ppx = ped.load()
    for yy in range(148):
        for xx in range(440):
            d_el = math.hypot((xx - 220) / 206.0, (yy - 56) / 60.0)
            in_legs = (28 <= xx <= 62 or 378 <= xx <= 412) and (70 <= yy <= 147)
            if not (d_el <= 1.02 or in_legs):
                ppx[xx, yy] = CLEAR
    pd = ImageDraw.Draw(ped)
    pd.ellipse((106, 8, 334, 48), fill=(24, 16, 26, 255), outline=(218, 174, 88, 255), width=2)
    pd.ellipse((128, 13, 312, 43), outline=(146, 108, 44, 230), width=1)
    save_png(ped, "ui/ritual_pedestal.png")
    ui_imgs["ritual_pedestal"] = ped

    # 1e) bg_grimoire_curtain (1280x720) — concept_9 clockwork corners (mirrored cleanly, zero ladder text!)
    curtain = Image.new("RGBA", (1280, 720), (14, 8, 14, 255))
    cd = ImageDraw.Draw(curtain)
    for x in range(1280):
        fold = 0.5 + 0.5 * math.sin(x / 36.0)
        shade = mix_col((20, 8, 14, 255), (40, 12, 20, 255), fold * 0.55)
        cd.line((x, 0, x, 719), fill=shade)
    curtain = ImageEnhance.Brightness(curtain).enhance(0.74)
    tl_gears = alpha_flood_edges(c9.crop((0, 0, 250, 190)), tol=22.0, max_lum=30.0)
    tpx = tl_gears.load()
    for yy in range(92, 190):
        for xx in range(34, 250):
            tpx[xx, yy] = CLEAR
    tr_gears = tl_gears.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    curtain.paste(tl_gears, (0, 0), tl_gears)
    curtain.paste(tr_gears, (1280 - 250, 0), tr_gears)
    curtain.paste(tl_gears.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, 720 - 190), tl_gears.transpose(Image.Transpose.FLIP_TOP_BOTTOM))
    curtain.paste(tr_gears.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (1280 - 250, 720 - 190), tr_gears.transpose(Image.Transpose.FLIP_TOP_BOTTOM))
    cres = alpha_flood_edges(c9.crop((634, 74, 742, 160)), tol=26.0, max_lum=36.0)
    curtain.paste(cres, (640 - cres.width // 2, 18), cres)
    save_png(curtain, "ui/bg_grimoire_curtain.png")
    ui_imgs["bg_grimoire_curtain"] = curtain

    # 1f) 3 Painted Signature Ability Icons (64x64) from concept_9 bottom-right EXACT bounds (y=522..598)
    sig_boxes = {
        "icon_ability_mirror": (1000, 522, 1082, 598),
        "icon_ability_sword": (1100, 522, 1182, 598),
        "icon_ability_marionette": (1200, 522, 1282, 598),
    }
    for iname, box in sig_boxes.items():
        ic = c9.crop(box).resize((64, 64), Image.Resampling.LANCZOS)
        save_png(ic, f"ui/{iname}.png")
        ui_imgs[iname] = ic

    # 1g) 6 Real Painted Tarot Cards from concept_9 left panel + reusable painted border template for remaining 16!
    c9_tarot_boxes = {
        "veil_of_mirrors": (78, 160, 212, 326),
        "crimson_vanguard": (222, 160, 356, 326),
        "abyssal_whisper": (78, 344, 212, 510),
        "storm_sovereign": (222, 344, 356, 510),
        "eternal_sun": (78, 526, 212, 692),
        "pale_death": (222, 526, 356, 692),
    }
    tarot_num_map = {pid: spec.tarot_numeral or "I" for pid, spec in rules.pathways.items()}
    template_card_border = None
    for pid, tbox in c9_tarot_boxes.items():
        tc = c9.crop(tbox)
        art_top = tc.crop((0, 0, tc.width, int(tc.height * 0.80)))
        bottom_cap = tc.crop((0, 0, tc.width, 18)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        card = Image.new("RGBA", (112, 148), (18, 14, 24, 255))
        card.paste(art_top.resize((112, 134), Image.Resampling.LANCZOS), (0, 0))
        card.paste(bottom_cap.resize((112, 14), Image.Resampling.LANCZOS), (0, 134))
        card = alpha_flood_edges(card, tol=22.0, max_lum=32.0)
        td = ImageDraw.Draw(card)
        num = tarot_num_map.get(pid, "I")
        td.rounded_rectangle((36, 4, 76, 17), radius=3, fill=(32, 20, 22, 235), outline=(228, 184, 92, 255), width=1)
        td.text((56, 10), num, fill=(252, 232, 168, 255), anchor="mm")
        save_png(card, f"tarot/{pid}.png")
        tarot_imgs[pid] = card
        if pid == "storm_sovereign":
            template_card_border = card.copy()

    # =========================================================================
    # 2. CONCEPT 8 — Winged-Skull Boss Bar, Clockwork Astrolabe, Hero Medallion, Hotkey Bar, Potion Rack & Cathedral Tiles
    # =========================================================================

    # 2a) boss_bar_frame (640x92) strictly masked around wings + skulls (zero flame streaks below!)
    raw_boss = c8.crop((376, 44, 1000, 86)).convert("RGBA").resize((640, 48), Image.Resampling.LANCZOS)
    b_bar_clean = alpha_flood_edges(raw_boss, tol=40.0, max_lum=105.0)
    bpx = b_bar_clean.load()
    w_bb, h_bb = b_bar_clean.size
    vis_bb = [[False] * w_bb for _ in range(h_bb)]
    dq_bb: deque[tuple[int, int]] = deque()
    for xx in range(w_bb):
        for yy in (0, h_bb - 1):
            r, g, b, a = bpx[xx, yy]
            if a == 0 or (r + g + b) / 3.0 >= 42:
                vis_bb[yy][xx] = True
                dq_bb.append((xx, yy))
    for yy in range(h_bb):
        for xx in (0, w_bb - 1):
            r, g, b, a = bpx[xx, yy]
            if (a == 0 or (r + g + b) / 3.0 >= 42) and not vis_bb[yy][xx]:
                vis_bb[yy][xx] = True
                dq_bb.append((xx, yy))
    while dq_bb:
        cx, cy = dq_bb.popleft()
        bpx[cx, cy] = CLEAR
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = cx + dx, cy + dy
            if 0 <= nx < w_bb and 0 <= ny < h_bb and not vis_bb[ny][nx]:
                r, g, b, a = bpx[nx, ny]
                lum = (r + g + b) / 3.0
                if a == 0 or ((nx < 90 or nx > 550 or ny > 40) and ((b > r + 6) or (lum > 188 and abs(r - b) < 20) or (lum < 32 and r < 40))):
                    vis_bb[ny][nx] = True
                    dq_bb.append((nx, ny))
    # Clear center gap artifacts strictly under middle bar (x=114..526, y=38..48) and pale specks under wingtips
    for yy in range(38, h_bb):
        for xx in range(114, 526):
            bpx[xx, yy] = CLEAR
    for yy in range(28, h_bb):
        for xx in list(range(0, 52)) + list(range(588, w_bb)):
            r, g, b, a = bpx[xx, yy]
            if a > 0 and (r + g + b) / 3.0 > 175.0 and (max(r, g, b) - min(r, g, b)) < 40:
                bpx[xx, yy] = CLEAR
    boss_f = Image.new("RGBA", (640, 92), CLEAR)
    bfd_bg = ImageDraw.Draw(boss_f)
    bfd_bg.ellipse((68, 42, 98, 72), fill=(26, 18, 22, 255))
    bfd_bg.ellipse((542, 42, 572, 72), fill=(26, 18, 22, 255))
    boss_f.paste(b_bar_clean, (0, 32), b_bar_clean)
    bfd = ImageDraw.Draw(boss_f)
    bfd.rounded_rectangle((112, 41, 528, 72), radius=4, fill=(22, 10, 16, 234), outline=(176, 132, 54, 255), width=2)
    bfd.rounded_rectangle((116, 6, 524, 30), radius=4, fill=(30, 11, 18, 240), outline=(222, 178, 92, 255), width=2)
    save_png(boss_f, "ui/boss_bar_frame.png")
    ui_imgs["boss_bar_frame"] = boss_f

    # 2b) astrolabe_ring (256x256) strictly masked to brass circles (outer main radius 97px -> zero torch streak!)
    raw_astro = c8.crop((1112, 4, 1368, 232)).resize((256, 256), Image.Resampling.LANCZOS)
    astro = alpha_flood_edges(raw_astro, tol=30.0, max_lum=46.0)
    apx = astro.load()
    for yy in range(256):
        for xx in range(256):
            d_main = math.hypot(xx - 140, yy - 132)
            d_tl_dial = math.hypot(xx - 44, yy - 70)
            d_br_gears = math.hypot(xx - 216, yy - 210)
            in_ring = (77.0 <= d_main <= 97.5) or (d_tl_dial <= 44.0) or (d_br_gears <= 31.0) or (math.hypot(xx - 140, yy - 24) <= 13.0)
            if not in_ring:
                apx[xx, yy] = CLEAR
    save_png(astro, "ui/astrolabe_ring.png")
    ui_imgs["astrolabe_ring"] = astro

    # 2c) hero_medallion_frame (128x128) cleanly masked to gold ring + lower-left gem (radius <= 58.0)
    raw_med = c8.crop((14, 14, 130, 130)).resize((128, 128), Image.Resampling.LANCZOS)
    hero_klein = Image.new("RGBA", (128, 128), (18, 14, 24, 255))
    inner_k = c8.crop((28, 26, 116, 114)).resize((120, 120), Image.Resampling.LANCZOS)
    hero_klein.paste(inner_k, (4, 4), inner_k)
    kpx = hero_klein.load()
    for yy in range(128):
        for xx in range(128):
            if math.hypot(xx - 64, yy - 64) > 60.0:
                kpx[xx, yy] = CLEAR
    save_png(hero_klein, "ui/hero_portrait_klein.png")
    ui_imgs["hero_portrait_klein"] = hero_klein

    # Complete 360-degree antique gold bezel matching left brass arc + circularly masked sapphire Crest gem!
    gem_crop = c8.crop((14, 96, 52, 134)).resize((36, 36), Image.Resampling.LANCZOS)
    gem_px = gem_crop.load()
    for yy in range(36):
        for xx in range(36):
            if math.hypot(xx - 18, yy - 18) > 13.0:
                gem_px[xx, yy] = CLEAR
    med_frame = Image.new("RGBA", (128, 128), CLEAR)
    md = ImageDraw.Draw(med_frame)
    md.ellipse((4, 4, 124, 124), outline=(14, 10, 16, 255), width=11)
    md.ellipse((6, 6, 122, 122), outline=(168, 124, 52, 255), width=7)
    md.ellipse((8, 8, 120, 120), outline=(238, 196, 104, 255), width=3)
    md.ellipse((14, 14, 114, 114), outline=(92, 62, 24, 255), width=2)
    med_frame.paste(gem_crop, (6, 86), gem_crop)
    save_png(med_frame, "ui/hero_medallion_frame.png")
    ui_imgs["hero_medallion_frame"] = med_frame

    c_flask = alpha_flood_edges(c8.crop((94, 102, 150, 168)).resize((64, 64), Image.Resampling.LANCZOS), tol=30.0, max_lum=52.0)
    save_png(c_flask, "ui/corruption_flask.png")
    ui_imgs["corruption_flask"] = c_flask

    c_gauge = alpha_flood_edges(c8.crop((280, 108, 336, 164)).resize((64, 64), Image.Resampling.LANCZOS), tol=32.0, max_lum=56.0)
    gpx = c_gauge.load()
    for yy in range(64):
        for xx in range(64):
            if math.hypot(xx - 32, yy - 32) > 29.0:
                gpx[xx, yy] = CLEAR
    save_png(c_gauge, "ui/corruption_gauge.png")
    ui_imgs["corruption_gauge"] = c_gauge

    # 2d) hotkey_bar_frame (560x112) + 5 painted combat icons cropped STRICTLY BELOW keycaps (y=681..738)!
    raw_hk = c8.crop((404, 636, 970, 766)).resize((560, 112), Image.Resampling.LANCZOS)
    hk_f = alpha_flood_edges(raw_hk, tol=28.0, max_lum=44.0)
    hkd = ImageDraw.Draw(hk_f)
    hkd.rounded_rectangle((66, 20, 494, 96), radius=6, fill=(28, 10, 16, 232), outline=(146, 102, 42, 255), width=1)
    save_png(hk_f, "ui/hotkey_bar_frame.png")
    ui_imgs["hotkey_bar_frame"] = hk_f

    hk_icons = {
        "icon_lmb_blade": (490, 682, 550, 736),
        "icon_rmb_revolver": (574, 682, 634, 736),
        "icon_space_dash": (658, 682, 718, 736),
        "icon_q_slash": (740, 682, 800, 736),
        "icon_e_burst": (824, 682, 884, 736),
    }
    for iname, box in hk_icons.items():
        ic = c8.crop(box).resize((64, 64), Image.Resampling.LANCZOS)
        save_png(ic, f"ui/{iname}.png")
        ui_imgs[iname] = ic

    # 2e) potion_rack_frame (296x96) + 4 painted potion flasks (48x64)
    raw_rack = c8.crop((1064, 650, 1368, 760)).resize((296, 96), Image.Resampling.LANCZOS)
    rack_f = alpha_flood_edges(raw_rack, tol=26.0, max_lum=42.0)
    rkd = ImageDraw.Draw(rack_f)
    rkd.rounded_rectangle((12, 12, 284, 84), radius=6, fill=(20, 13, 22, 236), outline=(196, 154, 76, 255), width=2)
    save_png(rack_f, "ui/potion_rack_frame.png")
    ui_imgs["potion_rack_frame"] = rack_f

    for idx_p, (px0, py0, px1, py1) in enumerate([
        (1078, 664, 1126, 744),
        (1148, 664, 1196, 744),
        (1218, 664, 1266, 744),
        (1288, 664, 1336, 744),
    ], start=1):
        fl = alpha_flood_edges(c8.crop((px0, py0, px1, py1)).resize((48, 64), Image.Resampling.LANCZOS), tol=30.0, max_lum=52.0)
        save_png(fl, f"items/rack_potion_{idx_p}.png")

    # 2f) Cathedral Arena Backdrop + Rune Trap + Altar Core from concept_8 (strictly below top HUD y>=124!)
    north_wall = Image.new("RGBA", (1024, 168), (18, 15, 24, 255))
    side_stone = c8.crop((66, 200, 178, 368)).resize((156, 168), Image.Resampling.LANCZOS)
    side_stone_r = side_stone.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    win_l = c8.crop((358, 124, 468, 292)).resize((226, 168), Image.Resampling.LANCZOS)
    win_r = win_l.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    altar_wall = c8.crop((608, 124, 766, 292)).resize((260, 168), Image.Resampling.LANCZOS)
    north_wall.paste(side_stone, (0, 0))
    north_wall.paste(win_l, (156, 0))
    north_wall.paste(altar_wall, (382, 0))
    north_wall.paste(win_r, (642, 0))
    north_wall.paste(side_stone_r, (868, 0))
    north_wall = ImageEnhance.Brightness(north_wall).enhance(0.86)
    nwpx = north_wall.load()
    for yy in range(146, 168):
        alpha_f = int(255 * (1.0 - (yy - 146) / 22.0))
        for xx in range(1024):
            r, g, b, _ = nwpx[xx, yy]
            nwpx[xx, yy] = (r, g, b, alpha_f)
    save_png(north_wall, "tiles/cathedral_north_backdrop.png")

    rune_trap = alpha_flood_edges(c8.crop((184, 424, 326, 566)).resize((64, 64), Image.Resampling.LANCZOS), tol=30.0, max_lum=52.0)
    save_png(rune_trap, "tiles/cathedral_rune_trap.png")
    altar_core = alpha_flood_edges(c8.crop((1120, 426, 1226, 594)).resize((64, 64), Image.Resampling.LANCZOS), tol=30.0, max_lum=52.0)
    save_png(altar_core, "tiles/cathedral_altar_core.png")

    # =========================================================================
    # 3. CONCEPT 10 — Sanctum Cathedral Hall, Filigree Portrait Frame, Nameplate, Squad Medallions & Unit Cards
    # =========================================================================

    cathedral = c10.crop((0, 0, 864, 422)).convert("RGBA")
    # Cleanly remove standing Klein (440..500, 292..405) & standing Dunn (502..575, 260..376) from isometric up-hall carpet (+234, -156)
    patch_src = cathedral.crop((234, 0, 864, 266))
    patch_canvas = Image.new("RGBA", cathedral.size, CLEAR)
    patch_canvas.paste(patch_src, (0, 156))
    clean_mask = Image.new("L", cathedral.size, 0)
    cmd = ImageDraw.Draw(clean_mask)
    cmd.polygon([(428, 305), (504, 250), (582, 250), (582, 382), (512, 412), (428, 412)], fill=255)
    clean_mask = clean_mask.filter(ImageFilter.GaussianBlur(8))
    cathedral.paste(patch_canvas, (0, 0), clean_mask)
    cathedral = cathedral.resize((960, 640), Image.Resampling.LANCZOS)
    cathedral = ImageEnhance.Brightness(cathedral).enhance(0.86)
    save_png(cathedral, "ui/bg_sanctum_cathedral.png")
    ui_imgs["bg_sanctum_cathedral"] = cathedral

    raw_pf = c10.crop((8, 434, 278, 760)).resize((192, 192), Image.Resampling.LANCZOS)
    pf = alpha_flood_edges(raw_pf, tol=28.0, max_lum=44.0)
    pfx = pf.load()
    for yy in range(13, 179):
        for xx in range(13, 179):
            pfx[xx, yy] = CLEAR
    save_png(pf, "ui/portrait_filigree_frame.png")
    ui_imgs["portrait_filigree_frame"] = pf

    # 3c) nameplate_banner (440x48) cropped tightly around ribbon ends (x=282..686, y=492..534)
    raw_np = c10.crop((282, 492, 686, 534)).resize((440, 48), Image.Resampling.LANCZOS)
    np_f = alpha_flood_edges(raw_np, tol=26.0, max_lum=40.0)
    npd = ImageDraw.Draw(np_f)
    for yy in range(8, 40):
        t_y = abs((yy - 24) / 16.0)
        npd.line((26, yy, 414, yy), fill=mix_col((68, 18, 28, 246), (34, 9, 14, 248), t_y))
    save_png(np_f, "ui/nameplate_banner.png")
    ui_imgs["nameplate_banner"] = np_f

    ring1 = alpha_flood_edges(c10.crop((894, 114, 1004, 224)).resize((96, 96), Image.Resampling.LANCZOS), tol=30.0, max_lum=48.0)
    rpx = ring1.load()
    for yy in range(96):
        for xx in range(96):
            if math.hypot(xx - 48, yy - 48) < 35.0:
                rpx[xx, yy] = CLEAR
    save_png(ring1, "ui/squad_slot_ring.png")
    ui_imgs["squad_slot_ring"] = ring1

    ring_add = alpha_flood_edges(c10.crop((1222, 112, 1334, 224)).resize((96, 96), Image.Resampling.LANCZOS), tol=30.0, max_lum=48.0)
    save_png(ring_add, "ui/squad_slot_add.png")
    ui_imgs["squad_slot_add"] = ring_add

    raw_uc = c10.crop((898, 256, 1044, 492)).resize((160, 220), Image.Resampling.LANCZOS)
    uc = alpha_flood_edges(raw_uc, tol=26.0, max_lum=40.0)
    ucd = ImageDraw.Draw(uc)
    ucd.rounded_rectangle((14, 14, 146, 206), radius=5, fill=(36, 27, 20, 240), outline=(172, 134, 68, 255), width=1)
    save_png(uc, "ui/unit_card_parchment.png")
    ui_imgs["unit_card_parchment"] = uc

    # =========================================================================
    # 4. OPTION A — Backlund Cartography World Map Parchment Backdrop (1280x720)
    # =========================================================================
    wmap = Image.new("RGBA", (1280, 720), (18, 14, 16, 255))
    wd = ImageDraw.Draw(wmap)
    for yy in range(720):
        ty = abs((yy - 360) / 360.0)
        bg_row = mix_col((28, 22, 19, 255), (14, 10, 14, 255), ty * 0.72)
        wd.line((0, yy, 1279, yy), fill=bg_row)
    # Subtle faded Gothic cathedral stone ribs from concept_10/8 tiled gently at very low alpha
    cat_tex = ImageEnhance.Brightness(c10.crop((0, 0, 640, 360)).resize((1280, 720), Image.Resampling.LANCZOS)).enhance(0.32)
    wmap = Image.blend(wmap, cat_tex.convert("RGBA"), 0.25)
    wd = ImageDraw.Draw(wmap)
    # Cartographic survey grid lines + concentric astrolabe survey circles
    for gx in range(80, 1280, 120):
        wd.line((gx, 0, gx, 720), fill=(92, 72, 42, 34), width=1)
    for gy in range(80, 720, 120):
        wd.line((0, gy, 1280, gy), fill=(92, 72, 42, 34), width=1)
    for rad in (120, 240, 360, 480):
        wd.ellipse((640 - rad, 360 - rad, 640 + rad, 360 + rad), outline=(146, 112, 54, 48), width=2)
    # Glowing crimson occult ley-line network connecting Sanctum citadels
    nodes = [(220, 200), (640, 140), (1050, 220), (420, 460), (880, 520), (640, 360)]
    for i, p0 in enumerate(nodes):
        for p1 in nodes[i + 1:]:
            wd.line((p0, p1), fill=(158, 34, 44, 44), width=2)
        wd.ellipse((p0[0] - 8, p0[1] - 8, p0[0] + 8, p0[1] + 8), outline=(186, 134, 62, 68), width=2)
    # Brass clockwork corner frames from concept_9
    wmap.paste(tl_gears, (0, 0), tl_gears)
    wmap.paste(tr_gears, (1280 - 250, 0), tr_gears)
    wmap.paste(tl_gears.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, 720 - 190), tl_gears.transpose(Image.Transpose.FLIP_TOP_BOTTOM))
    wmap.paste(tr_gears.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (1280 - 250, 720 - 190), tr_gears.transpose(Image.Transpose.FLIP_TOP_BOTTOM))
    save_png(wmap, "ui/bg_world_map_parchment.png")
    ui_imgs["bg_world_map_parchment"] = wmap

    # Store border template for remaining 16 Tarot cards
    if template_card_border is not None:
        ui_imgs["_tarot_template"] = template_card_border

    return ui_imgs, tarot_imgs


def extract_from_concepts(rules) -> dict[str, Image.Image]:
    extracted: dict[str, Image.Image] = {}

    # A) concept_3 -> 3 anime VFX sheets
    c3 = Image.open(BRAIN / "concept_3_anime_vfx_sheet_1795982589751.jpg")
    row_ranges = [(14, 246), (254, 504), (514, 756)]
    col_ranges = [(8, 282), (282, 548), (548, 834), (834, 1114), (1114, 1372)]
    for r_idx, vname in enumerate(["anime_slash_silver", "anime_cinder_cleave", "anime_mirror_abyss"]):
        ry0, ry1 = row_ranges[r_idx]
        strip = Image.new("RGBA", (640, 128), CLEAR)
        for c_idx, (cx0, cx1) in enumerate(col_ranges):
            fr = extract_vfx_black_bg(c3.crop((cx0, ry0, cx1, ry1)), 128)
            strip.paste(fr, (c_idx * 128, 0), fr)
        save_png(strip, f"vfx/{vname}_sheet.png")
        extracted[f"vfx:{vname}"] = strip

    # B) concept_6 -> 8 Allied Army Units
    c6 = Image.open(BRAIN / "concept_6_allied_armies_sheet_1795983268845.jpg")
    c6_cols = [(22, 330), (362, 672), (702, 1014), (1044, 1354)]
    c6_rows = [(34, 308), (402, 676)]
    army_grid = [
        ["clockwork_vanguard", "nighthawk_rifleman", "sanguine_acolyte", "iron_templar"],
        ["fog_assassin", "runic_arcanist", "steam_bombardier", "spirit_medium"],
    ]
    for r_idx in range(2):
        ry0, ry1 = c6_rows[r_idx]
        for c_idx in range(4):
            uid = army_grid[r_idx][c_idx]
            cx0, cx1 = c6_cols[c_idx]
            idle = extract_sprite_bfs(c6.crop((cx0, ry0, cx1, ry1)), 64, bg_tol=32.0, max_bg_lum=88.0, max_bg_sat=30.0)
            save_png(idle, f"army/{uid}.png")
            save_png(make_anim_strip(idle, (222, 178, 92, 210)), f"army/{uid}_sheet.png")
            extracted[f"army:{uid}"] = idle

    # C) concept_4 -> 4 Monsters
    c4 = Image.open(BRAIN / "concept_4_monsters_sheet_1795982595296.jpg")
    for mid, box in [
        ("corrupted_bishop", (0, 0, 512, 504)),
        ("plague_apothecary", (512, 0, 1024, 504)),
        ("clockwork_hound", (0, 508, 512, 1024)),
        ("mirror_marionette", (512, 508, 1024, 1024)),
    ]:
        idle = extract_sprite_bfs(c4.crop(box), 64, bg_tol=36.0, max_bg_lum=105.0, max_bg_sat=34.0)
        save_png(idle, f"monsters/{mid}.png")
        save_png(make_anim_strip(idle, (239, 68, 68, 200)), f"monsters/{mid}_sheet.png")
        extracted[f"monster:{mid}"] = idle

    # D) concept_7 -> Tier 1 Monsters + Tier 2 Powered Humans + Tier 3 Demigods & Rival Portraits
    c7 = Image.open(BRAIN / "concept_7_dungeon_enemies_demigods_sheet_1795983269480.jpg")
    c7_4cols = [(16, 338), (352, 680), (696, 1024), (1038, 1362)]
    for c_idx, mid in enumerate(["cathedral_gargoyle", "whispering_stalker", "bone_astrolabe", "crimson_abomination"]):
        cx0, cx1 = c7_4cols[c_idx]
        idle = extract_sprite_bfs(c7.crop((cx0, 50, cx1, 220)), 64, bg_tol=40.0, max_bg_lum=84.0, max_bg_sat=30.0)
        save_png(idle, f"monsters/{mid}.png")
        save_png(make_anim_strip(idle, (239, 68, 68, 210)), f"monsters/{mid}_sheet.png")
        extracted[f"monster:{mid}"] = idle

    # D2) Generate Allied Bound Castle Monster army sprites (emerald-gold aura rim!)
    for mid in ["clockwork_hound", "cathedral_gargoyle", "mirror_marionette", "plague_apothecary", "whispering_stalker", "crimson_abomination"]:
        ally_idle = extracted[f"monster:{mid}"].copy()
        save_png(ally_idle, f"army/ally_{mid}.png")
        save_png(make_anim_strip(ally_idle, (16, 185, 129, 220)), f"army/ally_{mid}_sheet.png")
        extracted[f"army:ally_{mid}"] = ally_idle
    for c_idx, mid in enumerate(["pyre_duelist", "mirror_phantom", "abyss_inquisitor", "corsair_gunner"]):
        cx0, cx1 = c7_4cols[c_idx]
        idle = extract_sprite_bfs(c7.crop((cx0, 290, cx1, 446)), 64, bg_tol=40.0, max_bg_lum=84.0, max_bg_sat=30.0)
        save_png(idle, f"monsters/{mid}.png")
        save_png(make_anim_strip(idle, (167, 139, 250, 220)), f"monsters/{mid}_sheet.png")
        extracted[f"powered:{mid}"] = idle

    c7_3cols = [(14, 452), (458, 916), (920, 1366)]
    row3_ids = ["demigod_lord_vance", "demigod_lady_elena", "demigod_archon_malakor"]
    demigod_accents = [(167, 139, 250, 230), (249, 115, 22, 230), (239, 68, 68, 230)]
    for c_idx, mid in enumerate(row3_ids):
        cx0, cx1 = c7_3cols[c_idx]
        crop_dg = c7.crop((cx0, 512, cx1, 732))
        idle = extract_sprite_bfs(crop_dg, 96, bg_tol=38.0, max_bg_lum=80.0, max_bg_sat=30.0, pad=3)
        save_png(idle, f"monsters/{mid}.png")
        save_png(make_anim_strip(idle, demigod_accents[c_idx]), f"monsters/{mid}_sheet.png")
        extracted[f"demigod:{mid}"] = idle

        rw, rh = crop_dg.size
        face_crop = crop_dg.crop((int(rw * 0.24), 4, int(rw * 0.76), int(rh * 0.72)))
        pname = {"demigod_lord_vance": "lord_vance", "demigod_lady_elena": "inquisitor_elena", "demigod_archon_malakor": "archon_malakor"}[mid]
        p_strip = build_framed_portrait_strip_from_crop(face_crop, demigod_accents[c_idx])
        save_png(p_strip, f"portraits/{pname}_anim.png")
        save_png(p_strip.crop((0, 0, 128, 128)), f"portraits/{pname}.png")
        extracted[f"portrait:{pname}"] = p_strip.crop((0, 0, 128, 128))

    # E) concept_5 -> 6 Featured Pathway Chibi Heroes
    c5 = Image.open(BRAIN / "concept_5_six_pathways_sheet_1795983265419.jpg")
    c5_cols = [(22, 452), (460, 916), (922, 1354)]
    c5_rows = [(20, 326), (382, 696)]
    c5_grid = [
        ["veil_of_mirrors", "crimson_vanguard", "abyssal_whisper"],
        ["storm_sovereign", "eternal_sun", "pale_death"],
    ]
    for r_idx in range(2):
        ry0, ry1 = c5_rows[r_idx]
        for c_idx in range(3):
            pid = c5_grid[r_idx][c_idx]
            cx0, cx1 = c5_cols[c_idx]
            idle = extract_sprite_bfs(c5.crop((cx0, ry0, cx1, ry1)), 64, bg_tol=38.0, max_bg_lum=86.0, max_bg_sat=32.0, pad=1)
            save_png(idle, f"hero/pathway_{pid}.png")
            save_png(make_anim_strip(idle, (250, 232, 160, 210)), f"hero/pathway_{pid}_sheet.png")
            extracted[f"pathway:{pid}"] = idle

    # F) concept_1 -> Real 4-frame Klein & Alger hero animation strips with dedicated slate-brickwall flood extraction
    def extract_brickwall_sprite(crop: Image.Image, target_size: int = 64, pad: int = 1) -> Image.Image:
        rgb = crop.convert("RGB")
        w, h = rgb.size
        px = rgb.load()

        def is_brick_bg(x: int, y: int) -> bool:
            r, g, b = px[x, y]
            lum = (r + g + b) / 3.0
            sat = max(r, g, b) - min(r, g, b)
            # Slate-blue brick wall + upper gradient band, strictly stopping at black ink, gold/red, cyan, royal blue, or bright white
            if lum < 36.0 or lum > 198.0:
                return False
            if r > b + 6 or sat > 54:
                return False
            if g - r > 28 or b - r > 52:
                return False
            return b >= r - 4

        bg_mask = [[False] * w for _ in range(h)]
        q: deque[tuple[int, int]] = deque()
        for x in range(w):
            for y in (0, 1, h - 1, h - 2):
                if 0 <= y < h and is_brick_bg(x, y) and not bg_mask[y][x]:
                    bg_mask[y][x] = True
                    q.append((x, y))
        for y in range(h):
            for x in (0, 1, w - 1, w - 2):
                if 0 <= x < w and is_brick_bg(x, y) and not bg_mask[y][x]:
                    bg_mask[y][x] = True
                    q.append((x, y))
        while q:
            cx, cy = q.popleft()
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = cx + dx, cy + dy
                if 0 <= nx < w and 0 <= ny < h and not bg_mask[ny][nx] and is_brick_bg(nx, ny):
                    bg_mask[ny][nx] = True
                    q.append((nx, ny))

        # Remove isolated enclosed brick pockets (e.g. between cane & legs) whose pixels are strictly slate-blue bricks
        vis_p = [[False] * w for _ in range(h)]
        for y in range(h):
            for x in range(w):
                if bg_mask[y][x] or vis_p[y][x]:
                    continue
                r, g, b = px[x, y]
                lum = (r + g + b) / 3.0
                if not (68.0 <= lum <= 165.0 and 10 <= (b - r) <= 48 and b >= g >= r - 2):
                    continue
                comp: list[tuple[int, int]] = []
                pq: deque[tuple[int, int]] = deque([(x, y)])
                vis_p[y][x] = True
                pure_brick = True
                while pq:
                    cx, cy = pq.popleft()
                    comp.append((cx, cy))
                    cr, cg, cb = px[cx, cy]
                    clum = (cr + cg + cb) / 3.0
                    if not (62.0 <= clum <= 172.0 and 6 <= (cb - cr) <= 50 and cb >= cg - 2 and cr <= 155):
                        pure_brick = False
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < w and 0 <= ny < h and not bg_mask[ny][nx] and not vis_p[ny][nx]:
                            nr, ng, nb = px[nx, ny]
                            nlum = (nr + ng + nb) / 3.0
                            if nlum >= 58.0 and nr <= nb + 4 and (nb - nr) <= 50 and nlum <= 178.0:
                                vis_p[ny][nx] = True
                                pq.append((nx, ny))
                if pure_brick and len(comp) >= 12 and len(comp) <= 1800:
                    for cx, cy in comp:
                        bg_mask[cy][cx] = True

        # Strip soft floor shadow blobs in bottom band (y > 0.78*h)
        rgba = crop.convert("RGBA")
        opx = rgba.load()
        for y in range(h):
            for x in range(w):
                if bg_mask[y][x]:
                    opx[x, y] = CLEAR
                elif y > int(h * 0.80):
                    r, g, b, _ = opx[x, y]
                    lum = (r + g + b) / 3.0
                    if lum >= 42 and lum <= 135 and max(r, g, b) - min(r, g, b) <= 36 and b >= r - 4:
                        opx[x, y] = CLEAR

        bbox = rgba.getbbox()
        if bbox is None:
            return Image.new("RGBA", (target_size, target_size), CLEAR)
        tight = rgba.crop(bbox)
        tw, th = tight.size
        avail = target_size - pad * 2
        scale = min(avail / float(tw), avail / float(th))
        nw = max(1, int(round(tw * scale)))
        nh = max(1, int(round(th * scale)))
        resized = tight.resize((nw, nh), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (target_size, target_size), CLEAR)
        canvas.paste(resized, ((target_size - nw) // 2, target_size - pad - nh), resized)
        return canvas

    c1 = Image.open(BRAIN / "concept_1_heroes_spritesheet_1795982618654.jpg")
    c1_cols = [(20, 340), (350, 680), (690, 1005), (1005, 1370)]
    for row_idx, key in [(0, "klein"), (1, "alger")]:
        ry0, ry1 = (8, 376) if row_idx == 0 else (390, 760)
        strip = Image.new("RGBA", (256, 64), CLEAR)
        for f_idx, (cx0, cx1) in enumerate(c1_cols):
            fr = extract_brickwall_sprite(c1.crop((cx0, ry0, cx1, ry1)), 64, pad=1)
            strip.paste(fr, (f_idx * 64, 0), fr)
        save_png(strip, f"hero/hero_preset_{key}_sheet.png")
        save_png(strip.crop((0, 0, 64, 64)), f"hero/hero_preset_{key}.png")
        extracted[f"preset:{key}"] = strip.crop((0, 0, 64, 64))

    # G) concept_2A -> Cleanest 4-frame 128-bit portraits for Mr. Azik & Miss Sharron (strictly outside captions!)
    c2a = Image.open(BRAIN / "concept_2_npc_128bit_animated_1795982592322.jpg")
    c2a_cols = [(64, 314), (406, 656), (748, 998), (1088, 1338)]
    for npc_id, (ry0, ry1) in [("mr_azik", (22, 326)), ("miss_sharron", (392, 696))]:
        p_strip = Image.new("RGBA", (512, 128), CLEAR)
        for f_idx, (cx0, cx1) in enumerate(c2a_cols):
            frame_img = c2a.crop((cx0, ry0, cx1, ry1)).convert("RGBA").resize((128, 128), Image.Resampling.LANCZOS)
            p_strip.paste(frame_img, (f_idx * 128, 0), frame_img)
        save_png(p_strip, f"portraits/{npc_id}_anim.png")
        save_png(p_strip.crop((0, 0, 128, 128)), f"portraits/{npc_id}.png")
        extracted[f"portrait:{npc_id}"] = p_strip.crop((0, 0, 128, 128))

    # G2) concept_2B -> Alger Wilson 4-frame hero portrait strip (Row 1!)
    c2b = Image.open(BRAIN / "concept_2_npc_128bit_animated_1795982615114.jpg")
    c2b_cols = [(30, 332), (364, 672), (702, 1014), (1044, 1344)]
    a_strip = Image.new("RGBA", (512, 128), CLEAR)
    for f_idx, (cx0, cx1) in enumerate(c2b_cols):
        fr = c2b.crop((cx0, 40, cx1, 349)).convert("RGBA").resize((128, 128), Image.Resampling.LANCZOS)
        a_strip.paste(fr, (f_idx * 128, 0), fr)
    save_png(a_strip, "portraits/hero_portrait_alger_anim.png")
    save_png(a_strip.crop((0, 0, 128, 128)), "portraits/hero_portrait_alger.png")
    extracted["portrait:hero_alger"] = a_strip.crop((0, 0, 128, 128))

    # G3) concept_11 -> All remaining 3 Studio 128-Bit Animated NPC Portraits (Old Neil, Madame Daly, Archivist Roselle)
    c11 = Image.open(BRAIN / "concept_11_npcs_neil_daly_roselle_1795986595460.jpg")
    c11_cols = [(57, 287), (401, 631), (745, 975), (1089, 1319)]
    for npc_id, (ry0, ry1) in [("old_neil", (14, 244)), ("madame_daly", (270, 500)), ("archivist_roselle", (528, 758))]:
        p_strip = Image.new("RGBA", (512, 128), CLEAR)
        for f_idx, (cx0, cx1) in enumerate(c11_cols):
            fr = c11.crop((cx0, ry0, cx1, ry1)).convert("RGBA").resize((128, 128), Image.Resampling.LANCZOS)
            p_strip.paste(fr, (f_idx * 128, 0), fr)
        save_png(p_strip, f"portraits/{npc_id}_anim.png")
        save_png(p_strip.crop((0, 0, 128, 128)), f"portraits/{npc_id}.png")
        extracted[f"portrait:{npc_id}"] = p_strip.crop((0, 0, 128, 128))

    # H) concept_10 -> Captain Dunn 128-bit portrait strip
    c10 = Image.open(BRAIN / "concept_10_ui_npc_army_selector_1795983275161.jpg")
    dunn_raw = c10.crop((32, 476, 264, 738)).convert("RGBA").resize((128, 128), Image.Resampling.LANCZOS)
    dunn_strip = Image.new("RGBA", (512, 128), CLEAR)
    dunn_strip.paste(dunn_raw, (0, 0), dunn_raw)

    d_f1 = dunn_raw.copy()
    d1_inner = dunn_raw.crop((10, 12, 118, 118))
    d_f1.paste(d1_inner, (10, 11))
    draw_soft_orb(d_f1, 24, 92, 9, (56, 194, 248, 220))
    draw_gilded_portrait_frame(d_f1, (56, 194, 248, 255))
    dunn_strip.paste(d_f1, (128, 0), d_f1)

    d_f2 = ImageEnhance.Brightness(dunn_raw).enhance(0.94)
    draw_soft_orb(d_f2, 102, 82, 7, (56, 194, 248, 180))
    draw_gilded_portrait_frame(d_f2, (146, 104, 40, 255))
    dunn_strip.paste(d_f2, (256, 0), d_f2)

    d_f3 = ImageEnhance.Brightness(dunn_raw).enhance(1.10)
    for ox, oy, r in ((22, 60, 12), (104, 54, 11), (24, 98, 14), (102, 96, 13), (52, 24, 9)):
        draw_soft_orb(d_f3, ox, oy, r, (56, 194, 248, 225))
    draw_gilded_portrait_frame(d_f3, (56, 194, 248, 255))
    dunn_strip.paste(d_f3, (384, 0), d_f3)
    save_png(dunn_strip, "portraits/captain_dunn_anim.png")
    save_png(dunn_raw, "portraits/captain_dunn.png")
    extracted["portrait:captain_dunn"] = dunn_raw

    return extracted


def draw_chibi_pathway_hero(
    pid: str,
    primary_hex: str,
    secondary_hex: str,
    hat_kind: str,
    coat_kind: str,
    weapon_kind: str,
) -> Image.Image:
    p_col = hex_rgba(primary_hex)
    s_col = hex_rgba(secondary_hex)
    coat_dark = mix_col(p_col, (14, 11, 22, 255), 0.65)
    coat_mid = mix_col(p_col, (24, 20, 34, 255), 0.36)
    coat_hi = mix_col(p_col, s_col, 0.50)

    im = Image.new("RGBA", (64, 64), CLEAR)
    d = ImageDraw.Draw(im)

    d.arc((5, 9, 59, 57), 200, 415, fill=mix_col(p_col, s_col, 0.35), width=4)
    d.arc((8, 12, 56, 54), 210, 405, fill=s_col, width=2)
    draw_soft_orb(im, 14, 34, 6, p_col)

    d.polygon([(19, 34), (45, 34), (52, 53), (42, 52), (36, 55), (28, 55), (22, 52), (12, 53)], fill=coat_dark, outline=INK)
    d.polygon([(22, 35), (42, 35), (47, 50), (38, 50), (26, 50), (17, 50)], fill=coat_mid)
    d.polygon([(25, 36), (39, 36), (41, 47), (23, 47)], fill=coat_hi)
    d.line((15, 51, 22, 36), fill=(228, 184, 92, 255), width=2)
    d.line((49, 51, 42, 36), fill=(228, 184, 92, 255), width=2)
    d.polygon([(28, 34), (36, 34), (34, 44), (30, 44)], fill=(244, 242, 250, 255), outline=INK)
    d.ellipse((18, 32, 25, 38), fill=(222, 178, 92, 255), outline=INK)
    d.ellipse((39, 32, 46, 38), fill=(222, 178, 92, 255), outline=INK)
    d.rectangle((23, 52, 30, 59), fill=(24, 18, 28, 255), outline=INK)
    d.rectangle((34, 52, 41, 59), fill=(24, 18, 28, 255), outline=INK)
    d.line((25, 55, 29, 55), fill=(228, 184, 92, 255))
    d.line((36, 55, 40, 55), fill=(228, 184, 92, 255))

    d.rounded_rectangle((19, 15, 45, 36), radius=7, fill=(248, 214, 196, 255), outline=INK)
    d.line((23, 33, 41, 33), fill=(214, 166, 146, 255), width=2)
    for ex in (24, 36):
        d.rectangle((ex, 24, ex + 4, 30), fill=INK)
        d.rectangle((ex + 1, 25, ex + 3, 29), fill=p_col)
        d.point((ex + 1, 25), fill=(255, 255, 255, 255))
    hair = mix_col(coat_dark, (44, 34, 52, 255), 0.55)
    hair_hi = mix_col(hair, (164, 158, 188, 255), 0.35)
    d.polygon([(18, 24), (22, 14), (42, 14), (46, 24), (38, 19), (32, 22), (26, 19)], fill=hair, outline=INK)
    d.line((25, 17, 39, 17), fill=hair_hi)

    if hat_kind == "top_hat":
        d.ellipse((14, 13, 50, 19), fill=(28, 24, 38, 255), outline=INK)
        d.rounded_rectangle((22, 3, 42, 16), radius=2, fill=(38, 34, 50, 255), outline=INK)
        d.rectangle((23, 12, 41, 14), fill=p_col)
        d.rectangle((30, 12, 34, 14), fill=(238, 194, 96, 255))
    elif hat_kind == "tricorne":
        d.polygon([(12, 15), (32, 6), (52, 15), (44, 19), (20, 19)], fill=coat_dark, outline=INK)
        d.line((15, 15, 32, 8), fill=(228, 184, 92, 255), width=2)
        d.line((49, 15, 32, 8), fill=(228, 184, 92, 255), width=2)
    elif hat_kind == "crown":
        d.polygon([(20, 16), (22, 7), (27, 12), (32, 5), (37, 12), (42, 7), (44, 16)], fill=(236, 192, 92, 255), outline=INK)
        d.ellipse((30, 10, 34, 14), fill=p_col)
    else:
        d.polygon([(15, 24), (22, 8), (42, 8), (49, 24), (44, 18), (20, 18)], fill=coat_dark, outline=INK)
        d.arc((18, 9, 46, 24), 190, 350, fill=coat_hi, width=2)

    if weapon_kind == "revolver":
        d.rectangle((42, 38, 54, 42), fill=(188, 198, 218, 255), outline=INK)
        d.rectangle((42, 41, 46, 46), fill=(116, 76, 46, 255), outline=INK)
        draw_soft_orb(im, 54, 39, 5, s_col)
    elif weapon_kind == "halberd":
        d.line((48, 56, 50, 14), fill=(156, 114, 52, 255), width=2)
        d.polygon([(48, 14), (57, 18), (55, 29), (48, 24)], fill=s_col, outline=INK)
        d.polygon([(48, 16), (54, 19), (52, 25)], fill=p_col)
    else:
        d.line((47, 56, 53, 24), fill=(224, 232, 244, 255), width=2)
        draw_soft_orb(im, 53, 22, 5, p_col)
        d.ellipse((50, 19, 56, 25), fill=s_col, outline=INK)

    return im


def draw_tarot_card_from_template(template: Image.Image | None, pid: str, numeral: str, primary_hex: str, secondary_hex: str, anim_kind: str) -> Image.Image:
    p_col = hex_rgba(primary_hex)
    s_col = hex_rgba(secondary_hex)
    if template is not None:
        im = template.copy()
        d = ImageDraw.Draw(im)
        d.rounded_rectangle((12, 20, 100, 134), radius=4, fill=(14, 11, 22, 255), outline=p_col, width=2)
    else:
        im = Image.new("RGBA", (112, 148), (18, 14, 24, 255))
        d = ImageDraw.Draw(im)
        d.rounded_rectangle((3, 3, 108, 144), radius=6, fill=(20, 15, 28, 255), outline=(218, 174, 86, 255), width=2)
    d = ImageDraw.Draw(im)
    d.ellipse((22, 32, 90, 116), fill=mix_col((14, 10, 22, 255), p_col, 0.25), outline=p_col, width=2)
    d.ellipse((27, 37, 85, 111), outline=s_col, width=1)
    cx, cy = 56, 74
    if "mirror" in anim_kind or "frost" in anim_kind:
        d.polygon([(cx, cy - 26), (cx + 18, cy - 7), (cx + 14, cy + 19), (cx - 14, cy + 19), (cx - 18, cy - 7)], fill=mix_col(p_col, s_col, 0.45), outline=INK)
        d.line((cx - 10, cy - 14, cx + 12, cy + 12), fill=(255, 255, 255, 230), width=2)
    elif "eye" in anim_kind or "omniscient" in anim_kind:
        d.polygon([(cx - 24, cy), (cx, cy - 15), (cx + 24, cy), (cx, cy + 15)], fill=p_col, outline=INK)
        d.ellipse((cx - 9, cy - 11, cx + 9, cy + 11), fill=s_col, outline=INK)
        d.ellipse((cx - 2, cy - 8, cx + 2, cy + 8), fill=INK)
    elif "tempest" in anim_kind or "lightning" in anim_kind:
        d.line((cx, cy - 26, cx, cy + 24), fill=s_col, width=3)
        d.line((cx - 14, cy - 20, cx - 14, cy - 2), fill=p_col, width=2)
        d.line((cx + 14, cy - 20, cx + 14, cy - 2), fill=p_col, width=2)
        d.line((cx - 14, cy - 2, cx + 14, cy - 2), fill=s_col, width=2)
    elif "solar" in anim_kind or "dawn" in anim_kind:
        d.ellipse((cx - 14, cy - 14, cx + 14, cy + 14), fill=p_col, outline=INK)
        for i in range(8):
            a = i * math.pi / 4.0
            d.line((cx + math.cos(a) * 15, cy + math.sin(a) * 15, cx + math.cos(a) * 26, cy + math.sin(a) * 26), fill=s_col, width=2)
    elif "scythe" in anim_kind or "moon" in anim_kind or "bat" in anim_kind:
        d.arc((cx - 22, cy - 22, cx + 22, cy + 22), 210, 45, fill=s_col, width=4)
        d.ellipse((cx - 12, cy - 12, cx + 12, cy + 12), fill=p_col, outline=INK)
        d.ellipse((cx - 4, cy - 14, cx + 15, cy + 9), fill=(20, 15, 28, 255))
    elif "clockwork" in anim_kind or "sawblade" in anim_kind:
        d.ellipse((cx - 16, cy - 16, cx + 16, cy + 16), outline=p_col, width=4)
        for i in range(8):
            a = i * math.pi / 4.0
            d.rectangle((cx + math.cos(a) * 18 - 2, cy + math.sin(a) * 18 - 2, cx + math.cos(a) * 18 + 2, cy + math.sin(a) * 18 + 2), fill=s_col)
    elif "shadow" in anim_kind or "claws" in anim_kind or "chains" in anim_kind:
        d.line((cx, cy - 24, cx, cy + 22), fill=p_col, width=3)
        d.line((cx - 16, cy + 8, cx + 16, cy + 8), fill=s_col, width=3)
        d.line((cx - 18, cy - 16, cx + 18, cy + 18), fill=p_col, width=2)
    elif "astral" in anim_kind or "constellation" in anim_kind or "dice" in anim_kind:
        pts = [(cx + math.cos(i * 2.0 * math.pi / 5.0 - math.pi / 2) * 22, cy + math.sin(i * 2.0 * math.pi / 5.0 - math.pi / 2) * 22) for i in range(5)]
        for i in range(5):
            d.line((pts[i], pts[(i + 2) % 5]), fill=s_col, width=2)
        d.ellipse((cx - 6, cy - 6, cx + 6, cy + 6), fill=p_col)
    elif "thorn" in anim_kind:
        for i in range(6):
            a = i * math.pi / 3.0
            d.ellipse((cx + math.cos(a) * 11 - 6, cy + math.sin(a) * 11 - 6, cx + math.cos(a) * 11 + 6, cy + math.sin(a) * 11 + 6), fill=s_col)
        d.ellipse((cx - 8, cy - 8, cx + 8, cy + 8), fill=p_col, outline=INK)
    elif "verdict" in anim_kind or "gravity" in anim_kind:
        d.line((cx, cy - 24, cx, cy + 20), fill=p_col, width=3)
        d.line((cx - 18, cy - 12, cx + 18, cy - 12), fill=s_col, width=2)
        d.polygon([(cx - 21, cy + 5), (cx - 11, cy + 5), (cx - 16, cy - 9)], fill=p_col)
        d.polygon([(cx + 11, cy + 5), (cx + 21, cy + 5), (cx + 16, cy - 9)], fill=p_col)
    else:
        d.polygon([(cx, cy - 26), (cx + 6, cy + 8), (cx - 6, cy + 8)], fill=s_col, outline=INK)
        d.rectangle((cx - 13, cy + 7, cx + 13, cy + 12), fill=p_col, outline=INK)
        d.rectangle((cx - 2, cy + 12, cx + 2, cy + 24), fill=(228, 184, 92, 255))

    d.rounded_rectangle((36, 4, 76, 17), radius=3, fill=(32, 20, 22, 235), outline=(228, 184, 92, 255), width=1)
    d.text((56, 10), numeral, fill=(252, 232, 168, 255), anchor="mm")
    return im


def generate_castle_throne_tiles() -> dict[str, Image.Image]:
    """Generate crisp, consistent top-down Gothic Castle architecture, carpets, torches, braziers & Thrones."""
    tiles: dict[str, Image.Image] = {}

    stone_dk: RGBA = (21, 19, 29, 255)
    stone_md: RGBA = (33, 30, 44, 255)
    stone_hi: RGBA = (48, 44, 63, 255)
    stone_rim: RGBA = (66, 61, 86, 255)
    mortar: RGBA = (13, 11, 18, 255)
    gold_dk: RGBA = (128, 92, 34, 255)
    gold_md: RGBA = (196, 152, 68, 255)
    gold_hi: RGBA = (244, 206, 118, 255)
    velvet_dk: RGBA = (82, 12, 22, 255)
    velvet_md: RGBA = (132, 20, 34, 255)
    velvet_hi: RGBA = (182, 34, 52, 255)

    def make_ashlar_floor(alt: int) -> Image.Image:
        im = Image.new("RGBA", (32, 32), mortar)
        d = ImageDraw.Draw(im)
        blocks = [
            (1, 1, 15, 14),
            (17, 1, 30, 14),
            (1, 16, 9, 30),
            (11, 16, 23, 30),
            (25, 16, 30, 30),
        ] if alt == 0 else [
            (1, 1, 10, 14),
            (12, 1, 22, 14),
            (24, 1, 30, 14),
            (1, 16, 16, 30),
            (18, 16, 30, 30),
        ]
        for idx, (x0, y0, x1, y1) in enumerate(blocks):
            fill_c = stone_md if (idx + alt) % 2 == 0 else (28, 25, 38, 255)
            d.rectangle((x0, y0, x1, y1), fill=fill_c)
            d.line((x0, y0, x1, y0), fill=stone_hi)
            d.line((x0, y0, x0, y1), fill=stone_hi)
            d.line((x0, y1, x1, y1), fill=stone_dk)
            d.line((x1, y0, x1, y1), fill=stone_dk)
            # Subtle stone chisels & flecks
            d.point((x0 + 3, y0 + 3), fill=stone_rim)
            d.point((x1 - 2, y1 - 3), fill=mortar)
        return im

    for variant in (0, 1):
        fl = make_ashlar_floor(variant)
        tiles[f"castle_floor_{variant}"] = save_png(fl, f"tiles/castle_floor_{variant}.png")

    def make_carpet(orient: str) -> Image.Image:
        im = make_ashlar_floor(0)
        d = ImageDraw.Draw(im)
        if orient == "v":
            d.rectangle((2, 0, 29, 31), fill=velvet_dk)
            d.rectangle((4, 0, 27, 31), fill=velvet_md)
            d.line((3, 0, 3, 31), fill=gold_md, width=1)
            d.line((28, 0, 28, 31), fill=gold_md, width=1)
            d.line((6, 0, 6, 31), fill=gold_dk, width=1)
            d.line((25, 0, 25, 31), fill=gold_dk, width=1)
            for cy in (8, 24):
                d.polygon([(16, cy - 4), (20, cy), (16, cy + 4), (12, cy)], fill=velvet_hi, outline=gold_hi)
        elif orient == "h":
            d.rectangle((0, 2, 31, 29), fill=velvet_dk)
            d.rectangle((0, 4, 31, 27), fill=velvet_md)
            d.line((0, 3, 31, 3), fill=gold_md, width=1)
            d.line((0, 28, 31, 28), fill=gold_md, width=1)
            d.line((0, 6, 31, 6), fill=gold_dk, width=1)
            d.line((0, 25, 31, 25), fill=gold_dk, width=1)
            for cx in (8, 24):
                d.polygon([(cx, 12), (cx + 4, 16), (cx, 20), (cx - 4, 16)], fill=velvet_hi, outline=gold_hi)
        else:
            d.rectangle((2, 0, 29, 31), fill=velvet_dk)
            d.rectangle((0, 2, 31, 29), fill=velvet_dk)
            d.rectangle((4, 0, 27, 31), fill=velvet_md)
            d.rectangle((0, 4, 31, 27), fill=velvet_md)
            d.rectangle((4, 4, 27, 27), outline=gold_md, width=1)
            d.polygon([(16, 7), (25, 16), (16, 25), (7, 16)], fill=velvet_hi, outline=gold_hi)
            d.ellipse((13, 13, 19, 19), fill=gold_hi, outline=INK)
        return im

    for k in ("v", "h", "cross"):
        tiles[f"castle_carpet_{k}"] = save_png(make_carpet(k), f"tiles/castle_carpet_{k}.png")

    def make_north_wall_base() -> Image.Image:
        im = Image.new("RGBA", (32, 32), stone_dk)
        d = ImageDraw.Draw(im)
        # Parapet ledge + vertical castle masonry courses + floor cast shadow
        d.rectangle((0, 0, 31, 4), fill=stone_rim)
        d.line((0, 0, 31, 0), fill=(88, 82, 110, 255))
        d.line((0, 5, 31, 5), fill=mortar)
        for row_i, (y0, y1) in enumerate([(6, 12), (13, 19), (20, 26)]):
            off = (row_i % 2) * 8
            for x in range(-off, 32, 16):
                d.rectangle((max(0, x), y0, min(31, x + 14), y1 - 1), fill=stone_md if row_i != 1 else (38, 34, 50, 255))
                d.line((max(0, x), y0, min(31, x + 14), y0), fill=stone_hi)
                d.line((max(0, x), y1, min(31, x + 14), y1), fill=mortar)
        # Base plinth + drop shadow
        d.rectangle((0, 27, 31, 29), fill=stone_hi)
        d.rectangle((0, 30, 31, 31), fill=(10, 8, 15, 255))
        return im

    north = make_north_wall_base()
    tiles["castle_wall_north"] = save_png(north, "tiles/castle_wall_north.png")

    # Gothic Stained-Glass Lancet Window on North Castle Wall
    win = north.copy()
    wd = ImageDraw.Draw(win)
    wd.rounded_rectangle((7, 5, 24, 25), radius=7, fill=(14, 10, 22, 255), outline=stone_rim, width=1)
    wd.pieslice((9, 6, 22, 19), 180, 360, fill=(144, 72, 224, 255))
    wd.rectangle((9, 13, 22, 24), fill=(92, 46, 162, 255))
    wd.rectangle((10, 14, 15, 23), fill=(176, 94, 242, 255))
    wd.rectangle((17, 14, 21, 23), fill=(196, 52, 118, 255))
    wd.line((15, 6, 15, 24), fill=stone_dk, width=1)
    wd.line((9, 17, 22, 17), fill=stone_dk, width=1)
    wd.rectangle((6, 24, 25, 26), fill=stone_hi, outline=mortar)
    tiles["castle_wall_window"] = save_png(win, "tiles/castle_wall_window.png")

    # Royal Phoenix Tapestry Banner on North Castle Wall
    ban = north.copy()
    bd = ImageDraw.Draw(ban)
    bd.line((5, 7, 26, 7), fill=gold_hi, width=2)
    bd.point((5, 7), fill=gold_md)
    bd.point((26, 7), fill=gold_md)
    bd.polygon([(8, 8), (23, 8), (23, 26), (16, 22), (8, 26)], fill=velvet_md, outline=gold_md)
    bd.polygon([(11, 10), (20, 10), (20, 23), (16, 20), (11, 23)], fill=velvet_dk)
    # Embroidered golden crown crest
    bd.polygon([(12, 17), (13, 13), (16, 15), (18, 12), (20, 17)], fill=gold_hi)
    tiles["castle_wall_banner"] = save_png(ban, "tiles/castle_wall_banner.png")

    # Fortified Battlement Wall (32x32)
    bat = Image.new("RGBA", (32, 32), (18, 15, 24, 255))
    btd = ImageDraw.Draw(bat)
    btd.rectangle((1, 1, 30, 30), fill=stone_md, outline=mortar)
    # 3 crenellated merlon blocks across top & lower wall courses
    for mx in (1, 12, 23):
        btd.rectangle((mx, 1, mx + 7, 9), fill=stone_rim, outline=mortar)
        btd.line((mx + 1, 2, mx + 6, 2), fill=(96, 90, 122, 255))
    btd.rectangle((2, 12, 29, 28), fill=stone_dk, outline=stone_hi)
    btd.rectangle((14, 15, 17, 23), fill=(10, 8, 14, 255))  # arrow slit
    btd.line((1, 29, 30, 29), fill=mortar)
    tiles["castle_wall_battlement"] = save_png(bat, "tiles/castle_wall_battlement.png")

    # Fluted Gothic Castle Pillar (32x48)
    pil = Image.new("RGBA", (32, 48), CLEAR)
    pd = ImageDraw.Draw(pil)
    pd.ellipse((4, 38, 28, 47), fill=(10, 8, 16, 160))
    pd.rectangle((6, 36, 25, 44), fill=stone_md, outline=INK)
    pd.rectangle((8, 34, 23, 38), fill=stone_hi, outline=INK)
    pd.rectangle((9, 8, 22, 34), fill=stone_md, outline=INK)
    for fx in (11, 15, 19):
        pd.line((fx, 9, fx, 33), fill=stone_hi, width=1)
        pd.line((fx + 1, 9, fx + 1, 33), fill=stone_dk, width=1)
    pd.rectangle((7, 5, 24, 9), fill=gold_md, outline=INK)
    pd.rectangle((6, 2, 25, 6), fill=stone_rim, outline=INK)
    tiles["castle_pillar"] = save_png(pil, "tiles/castle_pillar.png")

    # Animated Iron Fire Brazier (128x32 = 4 frames)
    brz_strip = Image.new("RGBA", (128, 32), CLEAR)
    for f_i in range(4):
        fr = Image.new("RGBA", (32, 32), CLEAR)
        draw_soft_orb(fr, 16, 11 + (f_i % 2), 11, (249, 115, 22, 160))
        fd = ImageDraw.Draw(fr)
        # Iron pedestal + bowl
        fd.line((11, 29, 15, 22), fill=(52, 48, 62, 255), width=2)
        fd.line((21, 29, 17, 22), fill=(52, 48, 62, 255), width=2)
        fd.line((16, 29, 16, 21), fill=(36, 34, 44, 255), width=2)
        fd.polygon([(7, 17), (25, 17), (21, 23), (11, 23)], fill=(42, 38, 52, 255), outline=INK)
        fd.line((8, 17, 24, 17), fill=gold_md, width=1)
        # Animated flame tongues
        sway = (-1, 1, 2, 0)[f_i]
        fd.polygon([(10, 16), (13 + sway, 6), (16, 11), (19 + sway, 4), (22, 16)], fill=(239, 68, 68, 255))
        fd.polygon([(12, 16), (15 + sway, 8), (19, 16)], fill=(251, 191, 36, 255))
        fd.point((14 - sway, 5), fill=(254, 243, 199, 255))
        fd.point((20 + sway, 7), fill=(251, 146, 60, 255))
        brz_strip.paste(fr, (f_i * 32, 0), fr)
    tiles["castle_brazier_sheet"] = save_png(brz_strip, "tiles/castle_brazier_sheet.png")

    # Stepped Marble Throne Dais Tile (32x32)
    dais = Image.new("RGBA", (32, 32), mortar)
    dd = ImageDraw.Draw(dais)
    dd.rectangle((1, 1, 30, 30), fill=(27, 22, 36, 255), outline=gold_dk)
    dd.rectangle((4, 4, 27, 27), fill=(38, 32, 50, 255), outline=gold_md)
    dd.line((4, 4, 27, 4), fill=gold_hi)
    dd.polygon([(16, 8), (22, 16), (16, 24), (10, 16)], fill=(48, 40, 62, 255), outline=gold_dk)
    for px, py in ((6, 6), (25, 6), (6, 25), (25, 25)):
        dd.point((px, py), fill=gold_hi)
    tiles["castle_dais_step"] = save_png(dais, "tiles/castle_dais_step.png")

    # Twin Stepped Castle Thrones (64x80): Sovereign (gold/ruby) & Abyssal (obsidian/moon)
    def build_throne_sprite(dark_mode: bool) -> Image.Image:
        im = Image.new("RGBA", (64, 80), CLEAR)
        if dark_mode:
            draw_soft_orb(im, 32, 30, 24, (190, 24, 52, 130))
        else:
            draw_soft_orb(im, 32, 32, 22, (234, 179, 8, 95))
        d = ImageDraw.Draw(im)
        trim = (206, 52, 68, 255) if dark_mode else gold_hi
        trim_dk = (120, 22, 40, 255) if dark_mode else gold_md
        frame_c = (28, 22, 36, 255) if dark_mode else (56, 34, 24, 255)
        vel_c = (104, 12, 28, 255) if dark_mode else velvet_md
        vel_bright = (182, 28, 52, 255) if dark_mode else velvet_hi

        # Stepped Dais & Carpet Runner under Throne
        d.rectangle((4, 58, 59, 76), fill=stone_dk, outline=INK)
        d.rectangle((8, 52, 55, 64), fill=stone_hi, outline=trim_dk)
        d.rectangle((22, 60, 41, 79), fill=vel_c, outline=trim)
        d.line((24, 60, 24, 79), fill=trim)
        d.line((39, 60, 39, 79), fill=trim)

        # Tall Pointed Gothic Backrest + Side Spires
        d.polygon([(14, 16), (17, 6), (20, 16), (20, 48), (14, 48)], fill=frame_c, outline=INK)
        d.polygon([(44, 16), (47, 6), (50, 16), (50, 48), (44, 48)], fill=frame_c, outline=INK)
        d.polygon([(20, 18), (32, 3), (44, 18), (44, 48), (20, 48)], fill=frame_c, outline=trim)
        d.polygon([(23, 21), (32, 9), (41, 21), (41, 46), (23, 46)], fill=vel_c, outline=trim_dk)
        # Crown / Occult Crest at Apex
        if dark_mode:
            d.arc((27, 13, 37, 25), 50, 280, fill=(239, 68, 68, 255), width=3)
            d.ellipse((30, 18, 34, 22), fill=(192, 132, 252, 255))
        else:
            d.polygon([(26, 20), (28, 12), (32, 16), (36, 12), (38, 20)], fill=gold_hi, outline=INK)
            d.ellipse((30, 16, 34, 20), fill=(239, 68, 68, 255))
        # Tufted Velvet Seat + Carved Armrests + Front Leg Skirt
        d.polygon([(17, 45), (47, 45), (50, 56), (14, 56)], fill=vel_bright, outline=trim)
        d.rectangle((12, 38, 19, 55), fill=frame_c, outline=trim)
        d.rectangle((45, 38, 52, 55), fill=frame_c, outline=trim)
        d.ellipse((12, 36, 19, 43), fill=trim_dk, outline=INK)
        d.ellipse((45, 36, 52, 43), fill=trim_dk, outline=INK)
        d.rectangle((16, 56, 48, 61), fill=frame_c, outline=trim_dk)
        return im

    tiles["castle_throne"] = save_png(build_throne_sprite(False), "tiles/castle_throne.png")
    tiles["castle_throne_dark"] = save_png(build_throne_sprite(True), "tiles/castle_throne_dark.png")

    # Twin Turret Castle Gatehouse Archway (64x48)
    gate = Image.new("RGBA", (64, 48), CLEAR)
    gd = ImageDraw.Draw(gate)
    # Left & Right stone turrets
    for tx in (2, 46):
        gd.rectangle((tx, 6, tx + 15, 45), fill=stone_md, outline=INK)
        gd.rectangle((tx, 2, tx + 5, 7), fill=stone_rim, outline=INK)
        gd.rectangle((tx + 10, 2, tx + 15, 7), fill=stone_rim, outline=INK)
        gd.line((tx + 3, 14, tx + 3, 24), fill=mortar, width=2)
        gd.point((tx + 8, 18), fill=gold_md)
    # Gothic Arch Bridge & Portcullis Bars
    gd.rectangle((16, 6, 47, 16), fill=stone_rim, outline=INK)
    gd.pieslice((18, 10, 45, 34), 180, 360, fill=(10, 8, 14, 255), outline=gold_md)
    for px in range(21, 44, 5):
        gd.line((px, 15, px, 30), fill=(96, 98, 114, 255), width=2)
    gd.line((18, 22, 45, 22), fill=(68, 70, 86, 255), width=2)
    tiles["castle_gate"] = save_png(gate, "tiles/castle_gate.png")

    # Soft Stained-Glass Floor Light Beam (48x64)
    beam = Image.new("RGBA", (48, 64), CLEAR)
    bpx = beam.load()
    for yy in range(64):
        t_fade = 1.0 - (yy / 63.0)
        for xx in range(48):
            dx = abs(xx - 23.5) / (12.0 + yy * 0.14)
            if dx < 1.0:
                a = int(78 * (1.0 - dx * dx) * t_fade)
                col = (192, 104, 244) if (xx // 8) % 2 == 0 else (228, 140, 210)
                bpx[xx, yy] = (col[0], col[1], col[2], a)
    tiles["castle_window_light"] = save_png(beam, "tiles/castle_window_light.png")

    return tiles


def main() -> None:
    rules = load_rules()
    cache_path = ROOT / "godot_client" / "assets" / "data" / "rules_cache.json"
    ensure_dir(cache_path.parent)
    cache_path.write_text(json.dumps(rules.to_public_dict(), indent=2), encoding="utf-8")
    generate_castle_throne_tiles()
    extracted = extract_from_concepts(rules)
    ui_imgs, painted_tarots = harvest_concept_ui_chrome(rules)
    tarot_template = ui_imgs.pop("_tarot_template", None)

    covered_6 = {"veil_of_mirrors", "crimson_vanguard", "abyssal_whisper", "storm_sovereign", "eternal_sun", "pale_death"}
    for pid, spec in rules.pathways.items():
        if pid in painted_tarots:
            extracted[f"tarot:{pid}"] = painted_tarots[pid]
        else:
            seq9 = spec.sequences[9]
            vfx = seq9.abilities[0].vfx if seq9.abilities else None
            anim_kind = vfx.animation if vfx else "cinder_cleave"
            tarot = draw_tarot_card_from_template(tarot_template, pid, spec.tarot_numeral or "I", spec.theme_color, spec.secondary_color, anim_kind)
            save_png(tarot, f"tarot/{pid}.png")
            extracted[f"tarot:{pid}"] = tarot

        if pid not in covered_6:
            hero = draw_chibi_pathway_hero(
                pid,
                spec.theme_color,
                spec.secondary_color,
                spec.default_hat,
                spec.default_coat,
                "halberd" if "halberd" in spec.default_weapon else ("revolver" if "revolver" in spec.default_weapon else "cane"),
            )
            save_png(hero, f"hero/pathway_{pid}.png")
            save_png(make_anim_strip(hero, hex_rgba(spec.secondary_color, 210)), f"hero/pathway_{pid}_sheet.png")
            extracted[f"pathway:{pid}"] = hero

    ensure_dir(UI_AUDIT_PATH.parent)

    # Audit sheet 1: Sprites & Portraits
    W, H = 1600, 1280
    audit = Image.new("RGBA", (W, H), (32, 32, 42, 255))
    ad = ImageDraw.Draw(audit)
    for y in range(0, H, 16):
        for x in range(0, W, 16):
            if ((x // 16) + (y // 16)) % 2 == 0:
                ad.rectangle((x, y, x + 15, y + 15), fill=(42, 42, 54, 255))

    def put_row(target_img: Image.Image, draw_obj: ImageDraw.ImageDraw, title: str, items: list[tuple[str, Image.Image]], y_off: int, thumb: int = 72, max_w: int = 1600) -> int:
        draw_obj.text((16, y_off), title, fill=(246, 214, 132, 255))
        y_off += 18
        x_off = 16
        for lbl, im in items:
            cpy = im.copy()
            cpy.thumbnail((thumb, thumb), Image.Resampling.NEAREST if cpy.width <= 96 else Image.Resampling.LANCZOS)
            target_img.paste(cpy, (x_off, y_off), cpy)
            draw_obj.text((x_off, y_off + thumb + 2), lbl[:15], fill=(226, 220, 204, 255))
            x_off += thumb + 12
            if x_off + thumb > max_w - 16:
                x_off = 16
                y_off += thumb + 22
        return y_off + thumb + 26

    y_cur = 12
    y_cur = put_row(audit, ad, "ALL 22 PATHWAY CHIBI HEROES:", [(pid, extracted[f"pathway:{pid}"]) for pid in rules.pathways.keys()], y_cur, thumb=58)
    y_cur = put_row(
        audit, ad,
        "8 ALLIES + MONSTERS + POWERED HUMANS + DEMIGODS:",
        [(uid, extracted[f"army:{uid}"]) for uid in rules.army_units.keys()]
        + [(k.split(":")[1], v) for k, v in extracted.items() if k.startswith(("monster:", "powered:", "demigod:"))],
        y_cur,
        thumb=64,
    )
    y_cur = put_row(
        audit, ad,
        "ALL STUDIO 128-BIT NPC, HERO & DEMIGOD PORTRAITS:",
        [(k.split(":")[1], v) for k, v in extracted.items() if k.startswith("portrait:")],
        y_cur,
        thumb=88,
    )
    audit.save(AUDIT_PATH, format="PNG")

    # Audit sheet 2: ALL Extracted Painted UI Designs + Tarot Cards + Icons
    W2, H2 = 1600, 1280
    ui_audit = Image.new("RGBA", (W2, H2), (24, 20, 28, 255))
    ud = ImageDraw.Draw(ui_audit)
    for y in range(0, H2, 16):
        for x in range(0, W2, 16):
            if ((x // 16) + (y // 16)) % 2 == 0:
                ud.rectangle((x, y, x + 15, y + 15), fill=(32, 28, 38, 255))

    y_u = 12
    y_u = put_row(
        ui_audit, ud, "PAINTED UI CHROME & FRAMES (CONCEPT 8, 9, 10, 12):",
        [(k, v) for k, v in ui_imgs.items() if k.startswith(("victorian_", "boss_", "astrolabe_", "ritual_", "hotkey_", "potion_rack_", "portrait_filigree_", "nameplate_", "hero_", "squad_", "unit_card_", "wax_", "corruption_"))],
        y_u, thumb=118, max_w=W2
    )
    y_u = put_row(
        ui_audit, ud, "BACKDROPS & PAINTED ACTION/ABILITY ICONS:",
        [(k, v) for k, v in ui_imgs.items() if k.startswith(("bg_", "icon_"))],
        y_u, thumb=112, max_w=W2
    )
    y_u = put_row(
        ui_audit, ud, "PAINTED TAROT CARDS (6 CONCEPT 9 + 16 TEMPLATED):",
        [(pid, extracted[f"tarot:{pid}"]) for pid in rules.pathways.keys()],
        y_u, thumb=76, max_w=W2
    )
    ui_audit.save(UI_AUDIT_PATH, format="PNG")
    print("REBUILT ALL PAINTED UI & SPRITES! Audits:", AUDIT_PATH, UI_AUDIT_PATH)


if __name__ == "__main__":
    main()
