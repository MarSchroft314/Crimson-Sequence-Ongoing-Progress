from __future__ import annotations

import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "godot_client" / "assets" / "sprites"
SHOWCASE_PATH = Path(
    r"C:\Users\ASUS TUF\.gemini\antigravity\brain\ff5d0d91-910b-44c5-a94c-a66d9c495df5\scratch\chibi_showcase_sheet.png"
)
CONTACT_PATH = Path(
    r"C:\Users\ASUS TUF\.gemini\antigravity\brain\ff5d0d91-910b-44c5-a94c-a66d9c495df5\scratch\assets_contact_sheet.png"
)

# Color helpers
RGBA = tuple[int, int, int, int]
INK: RGBA = (9, 7, 13, 255)
CLEAR: RGBA = (0, 0, 0, 0)

COAT_RAMPS: dict[str, tuple[RGBA, RGBA, RGBA]] = {
    # (shadow, mid, highlight)
    "crimson": ((104, 18, 28, 255), (168, 32, 42, 255), (218, 66, 72, 255)),
    "obsidian": ((28, 26, 40, 255), (48, 44, 66, 255), (82, 74, 108, 255)),
    "midnight": ((14, 34, 78, 255), (26, 62, 128, 255), (54, 106, 186, 255)),
    "emerald": ((12, 64, 52, 255), (22, 108, 84, 255), (48, 158, 118, 255)),
    "violet": ((58, 24, 98, 255), (104, 46, 162, 255), (154, 88, 212, 255)),
    "royal_gold": ((102, 68, 22, 255), (156, 108, 36, 255), (214, 162, 64, 255)),
    "steel": ((56, 66, 86, 255), (104, 118, 144, 255), (162, 178, 206, 255)),
    "slate": ((38, 42, 58, 255), (66, 74, 98, 255), (106, 116, 148, 255)),
}

HAIR_RAMPS: dict[str, tuple[RGBA, RGBA, RGBA]] = {
    "navy": ((16, 26, 56, 255), (30, 52, 104, 255), (64, 102, 168, 255)),
    "black": ((18, 15, 24, 255), (38, 34, 48, 255), (72, 66, 90, 255)),
    "silver": ((110, 116, 134, 255), (174, 184, 204, 255), (232, 238, 248, 255)),
    "blonde": ((164, 118, 44, 255), (228, 178, 76, 255), (252, 226, 136, 255)),
    "brown": ((58, 34, 24, 255), (96, 58, 40, 255), (144, 92, 62, 255)),
    "auburn": ((92, 28, 28, 255), (148, 48, 44, 255), (196, 86, 72, 255)),
}

PAL = {
    "ink": INK,
    "gold_dark": (146, 104, 40, 255),
    "gold": (222, 178, 92, 255),
    "gold_hi": (250, 228, 164, 255),
    "cream": (244, 224, 184, 255),
    "skin_shadow": (212, 164, 144, 255),
    "skin": (248, 214, 196, 255),
    "skin_hi": (255, 236, 224, 255),
    "blush": (242, 148, 154, 255),
    "shirt_sh": (188, 194, 212, 255),
    "shirt": (236, 238, 245, 255),
    "white": (252, 252, 255, 255),
    "crimson_dark": (110, 16, 26, 255),
    "crimson": (196, 36, 46, 255),
    "crimson_hi": (248, 86, 86, 255),
    "emerald_dark": (14, 88, 62, 255),
    "emerald": (24, 188, 126, 255),
    "emerald_hi": (128, 244, 192, 255),
    "amber": (244, 160, 24, 255),
    "amber_hi": (254, 228, 88, 255),
    "violet_dark": (78, 30, 152, 255),
    "violet": (158, 114, 248, 255),
    "violet_hi": (216, 186, 255, 255),
    "cyan": (56, 194, 248, 255),
    "cyan_hi": (176, 238, 255, 255),
    "steel_dark": (76, 86, 108, 255),
    "steel": (148, 162, 188, 255),
    "steel_hi": (228, 236, 248, 255),
    "wood_dark": (48, 30, 20, 255),
    "wood_mid": (82, 52, 34, 255),
    "wood_hi": (118, 78, 50, 255),
    "stone_dark": (24, 21, 33, 255),
    "stone_mid": (40, 36, 54, 255),
    "stone_light": (64, 58, 84, 255),
    "brick_dark": (34, 30, 48, 255),
    "brick_mid": (56, 50, 74, 255),
    "brick_hi": (84, 76, 108, 255),
    "bone": (224, 214, 194, 255),
    "bone_sh": (162, 150, 134, 255),
}


def new_img(w: int = 48, h: int = 48, bg: RGBA = CLEAR) -> Image.Image:
    return Image.new("RGBA", (w, h), bg)


def save_png(img: Image.Image, rel_path: str) -> Image.Image:
    p = OUT / rel_path
    p.parent.mkdir(parents=True, exist_ok=True)
    img.save(p, "PNG")
    return img


def make_sheet(frames: list[Image.Image], rel_path: str) -> Image.Image:
    fw, fh = frames[0].size
    sheet = new_img(fw * len(frames), fh)
    for i, f in enumerate(frames):
        sheet.paste(f, (i * fw, 0), f)
    return save_png(sheet, rel_path)


def add_outline(img: Image.Image, outline_col: RGBA = INK) -> Image.Image:
    w, h = img.size
    src = img.load()
    out = img.copy()
    dst = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] < 20:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] >= 120:
                        dst[x, y] = outline_col
                        break
    return out


def add_floor_shadow(img: Image.Image, cx: int = 24, cy: int = 43, rx: int = 10, ry: int = 3) -> Image.Image:
    sh = new_img(*img.size)
    px = sh.load()
    for y in range(max(0, cy - ry - 1), min(img.height, cy + ry + 2)):
        for x in range(max(0, cx - rx - 1), min(img.width, cx + rx + 2)):
            dist = ((x - cx) / float(rx)) ** 2 + ((y - cy) / float(ry)) ** 2
            if dist <= 0.65:
                px[x, y] = (8, 6, 12, 155)
            elif dist <= 1.05 and ((x + y) % 2 == 0):
                px[x, y] = (10, 8, 14, 95)
    sh.paste(img, (0, 0), img)
    return sh


def px_dot(d: ImageDraw.ImageDraw, x: int, y: int, col: RGBA) -> None:
    d.point((x, y), fill=col)


# ---------------------------------------------------------------------------
# Chibi 48x48 Base Body + Layered Hat + Hair + Companions (Reference Style)
# ---------------------------------------------------------------------------

def draw_chibi_hat_overlay(hat: str, dy: int = 0, plume_shift: int = 0, accent: RGBA = PAL["gold"]) -> Image.Image:
    """48x48 standalone hat overlay aligned with head center (cx=24, brow y=15)."""
    im = new_img(48, 48)
    if hat in ("none", ""):
        return im
    d = ImageDraw.Draw(im)
    y = dy

    if hat == "tricorne":
        # Flowing sapphire-and-white plume feather matching reference!
        p_col_dark = (20, 88, 168, 255)
        p_col = (44, 152, 232, 255)
        d.polygon([(23 + plume_shift, 8 + y), (20 + plume_shift, 3 + y), (25 + plume_shift, 1 + y), (29 + plume_shift, 5 + y), (27 + plume_shift, 9 + y)], fill=p_col)
        d.polygon([(26 + plume_shift, 3 + y), (31 + plume_shift, 2 + y), (30 + plume_shift, 7 + y)], fill=p_col_dark)
        d.polygon([(18 + plume_shift, 5 + y), (23 + plume_shift, 5 + y), (25 + plume_shift, 8 + y), (20 + plume_shift, 8 + y)], fill=PAL["white"])
        d.polygon([(22, 8 + y), (27, 8 + y), (25, 11 + y)], fill=PAL["cream"])

        # Ornate blue/slate tricorne crown + wide upturned brim + gold trim
        brim_dark, brim_mid, brim_hi = COAT_RAMPS["midnight"]
        d.polygon([(11, 11 + y), (16, 10 + y), (24, 6 + y), (32, 10 + y), (37, 11 + y), (33, 15 + y), (15, 15 + y)], fill=brim_mid)
        d.polygon([(15, 13 + y), (24, 9 + y), (33, 13 + y), (31, 15 + y), (17, 15 + y)], fill=brim_dark)
        # Folded cream-gold trim along the upturned wing edges
        d.line([(11, 10 + y), (16, 9 + y), (24, 6 + y), (32, 9 + y), (37, 10 + y)], fill=PAL["cream"], width=2)
        d.line([(12, 11 + y), (17, 13 + y), (24, 14 + y), (31, 13 + y), (36, 11 + y)], fill=PAL["gold"], width=1)
        # Front anchor/occult emblem
        d.rectangle((22, 9 + y, 25, 12 + y), fill=PAL["gold_hi"])
        d.point((23, 10 + y), fill=PAL["gold_dark"])
        d.point((24, 10 + y), fill=PAL["gold_dark"])

    elif hat == "top_hat":
        # Sweeping Victorian stovepipe top hat + crimson-gold ribbon + glint feather
        d.polygon([(19, 1 + y), (30, 1 + y), (31, 12 + y), (18, 12 + y)], fill=(34, 30, 44, 255))
        d.rectangle((20, 2 + y, 23, 11 + y), fill=(58, 52, 74, 255))
        d.rectangle((18, 9 + y, 31, 11 + y), fill=accent)
        d.line([(18, 11 + y), (31, 11 + y)], fill=PAL["gold_hi"])
        # Curled brim
        d.polygon([(12, 12 + y), (36, 12 + y), (34, 15 + y), (14, 15 + y)], fill=(22, 19, 30, 255))
        d.line([(13, 13 + y), (35, 13 + y)], fill=PAL["gold"])
        # Monocle pin & feather
        d.polygon([(29 + plume_shift, 4 + y), (34 + plume_shift, 2 + y), (32 + plume_shift, 8 + y)], fill=PAL["crimson_hi"])
        d.rectangle((21, 9 + y, 23, 11 + y), fill=PAL["gold_hi"])

    elif hat == "plague_hood":
        # Mystical pointed Victorian witch/cowl hood + purple-gold arcane crest
        d.polygon([(24, 2 + y), (34, 12 + y), (35, 19 + y), (31, 19 + y), (29, 14 + y), (19, 14 + y), (17, 19 + y), (13, 19 + y), (14, 12 + y)], fill=(38, 32, 52, 255))
        d.polygon([(24, 3 + y), (29, 9 + y), (24, 11 + y), (19, 9 + y)], fill=(62, 52, 82, 255))
        d.line([(15, 13 + y), (24, 11 + y), (33, 13 + y)], fill=PAL["gold"], width=1)
        d.rectangle((23, 8 + y, 25, 10 + y), fill=PAL["violet"])
        d.point((24, 9 + y), fill=PAL["white"])

    elif hat == "crown":
        # Ornate gilded circlet + floating star halo
        d.polygon([(16, 13 + y), (16, 7 + y), (19, 10 + y), (21, 6 + y), (24, 9 + y), (27, 6 + y), (29, 10 + y), (32, 7 + y), (32, 13 + y)], fill=PAL["gold"])
        d.line([(16, 12 + y), (32, 12 + y)], fill=PAL["gold_hi"])
        d.point((24, 10 + y), fill=PAL["crimson_hi"])
        d.point((21, 9 + y), fill=PAL["cyan"])
        d.point((27, 9 + y), fill=PAL["cyan"])
        d.point((24, 3 + y + plume_shift), fill=PAL["amber_hi"])

    elif hat == "helm":
        # Chibi knight visored plumed helm
        st_sh, st_m, st_hi = COAT_RAMPS["steel"]
        d.polygon([(15, 15 + y), (17, 7 + y), (31, 7 + y), (33, 15 + y)], fill=st_m)
        d.rectangle((19, 8 + y, 26, 13 + y), fill=st_hi)
        d.line([(16, 14 + y), (32, 14 + y)], fill=PAL["gold"], width=1)
        d.polygon([(23 + plume_shift, 7 + y), (25 + plume_shift, 2 + y), (29 + plume_shift, 5 + y), (26 + plume_shift, 7 + y)], fill=PAL["crimson_hi"])

    elif hat == "bonnet":
        # Miss Sharron's wide gothic lace witch bonnet
        d.polygon([(10, 13 + y), (17, 10 + y), (24, 4 + y), (31, 10 + y), (38, 13 + y), (34, 15 + y), (14, 15 + y)], fill=(24, 20, 32, 255))
        d.line([(11, 13 + y), (37, 13 + y)], fill=PAL["violet"], width=1)
        d.rectangle((18, 10 + y, 30, 11 + y), fill=PAL["cream"])

    elif hat == "mitre":
        # Tall crimson papal mitre crown (Corrupted Bishop)
        d.polygon([(16, 14 + y), (24, 2 + y), (32, 14 + y)], fill=PAL["crimson"])
        d.line([(24, 4 + y), (24, 13 + y)], fill=PAL["gold_hi"], width=2)
        d.line([(19, 9 + y), (29, 9 + y)], fill=PAL["gold_hi"], width=1)

    return add_outline(im)


def draw_chibi_body(
    coat_key: str,
    hair_key: str = "black",
    eye_col: RGBA = PAL["violet"],
    trim_col: RGBA = PAL["cream"],
    trim_inner: RGBA = PAL["gold"],
    eyepatch: bool = False,
    hat: str = "none",
    companion: str = "none",
    weapon_prop: str = "none",
    frame: int = 0,
    with_shadow: bool = True,
    skin_tone: tuple[RGBA, RGBA] | None = None,
) -> Image.Image:
    """
    48x48 Guardian Tales / Soul Knight chibi pixel sprite inspired directly by the
    uploaded reference silhouette.
    """
    im = new_img(48, 48)
    d = ImageDraw.Draw(im)

    bob_y = -1 if frame in (1, 3) else 0
    coat_flare = 1 if frame == 1 else (-1 if frame == 3 else 0)
    plume_s = 1 if frame in (1, 2) else 0
    l_step_y = -1 if frame == 1 else 0
    r_step_y = -1 if frame == 3 else 0

    coat_sh, coat_mid, coat_hi = COAT_RAMPS.get(coat_key, COAT_RAMPS["crimson"])
    h_sh, h_mid, h_hi = HAIR_RAMPS.get(hair_key, HAIR_RAMPS["black"])

    # 1. Hair behind neck/ears (side locks down to y=24)
    y = bob_y
    d.polygon([(15, 13 + y), (33, 13 + y), (34, 24 + y), (14, 24 + y)], fill=h_sh)
    d.rectangle((16, 14 + y, 32, 22 + y), fill=h_mid)

    # 2. Legs & chunky boots (planted apart below coat hem)
    # Trousers
    d.rectangle((18, 32 + y, 22, 36 + y + l_step_y), fill=(18, 16, 26, 255))
    d.rectangle((25, 32 + y, 29, 36 + y + r_step_y), fill=(18, 16, 26, 255))
    # Left Boot
    d.rectangle((16, 36 + l_step_y, 22, 41 + l_step_y), fill=coat_sh)
    d.rectangle((17, 37 + l_step_y, 21, 39 + l_step_y), fill=coat_mid)
    d.line([(16, 36 + l_step_y), (22, 36 + l_step_y)], fill=trim_col)
    d.rectangle((16, 40 + l_step_y, 22, 42 + l_step_y), fill=INK)
    d.line([(17, 41 + l_step_y), (21, 41 + l_step_y)], fill=trim_col)
    # Right Boot
    d.rectangle((25, 36 + r_step_y, 31, 41 + r_step_y), fill=coat_sh)
    d.rectangle((26, 37 + r_step_y, 30, 39 + r_step_y), fill=coat_mid)
    d.line([(25, 36 + r_step_y), (31, 36 + r_step_y)], fill=trim_col)
    d.rectangle((25, 40 + r_step_y, 31, 42 + r_step_y), fill=INK)
    d.line([(26, 41 + r_step_y), (30, 41 + r_step_y)], fill=trim_col)

    # 3. Ornate flared Victorian Coat & Twin Swooping Coattails
    lx = 8 - coat_flare
    rx = 39 + coat_flare
    d.polygon(
        [
            (15, 22 + y),
            (32, 22 + y),
            (rx, 36 + y),
            (36 + coat_flare, 40 + y),
            (29, 36 + y),
            (18, 36 + y),
            (11 - coat_flare, 40 + y),
            (lx, 36 + y),
        ],
        fill=coat_sh,
    )
    # Mid-tone billowing panels & gold-cream hem trim
    d.polygon([(14, 24 + y), (20, 24 + y), (16, 37 + y), (11 - coat_flare, 38 + y)], fill=coat_mid)
    d.polygon([(28, 24 + y), (34, 24 + y), (37 + coat_flare, 38 + y), (31, 37 + y)], fill=coat_mid)
    d.polygon([(16, 26 + y), (19, 26 + y), (15, 34 + y), (13, 34 + y)], fill=coat_hi)
    d.polygon([(29, 26 + y), (32, 26 + y), (35, 34 + y), (33, 34 + y)], fill=coat_hi)

    # Scalloped cream/gold trim tracing both flared coattail edges
    d.line([(11 - coat_flare, 39 + y), (9 - coat_flare, 36 + y), (14, 27 + y)], fill=trim_col, width=1)
    d.line([(36 + coat_flare, 39 + y), (38 + coat_flare, 36 + y), (33, 27 + y)], fill=trim_col, width=1)
    d.line([(12 - coat_flare, 39 + y), (17, 36 + y)], fill=trim_inner)
    d.line([(35 + coat_flare, 39 + y), (30, 36 + y)], fill=trim_inner)
    # Brass lapel studs along coat opening
    for by in (27, 31, 34):
        px_dot(d, 17, by + y, PAL["gold_hi"])
        px_dot(d, 30, by + y, PAL["gold_hi"])

    # Ruffled white Victorian shirt & sash belt
    d.polygon([(20, 22 + y), (27, 22 + y), (26, 30 + y), (21, 30 + y)], fill=PAL["shirt"])
    d.line([(21, 24 + y), (26, 24 + y)], fill=PAL["shirt_sh"])
    d.point((23, 25 + y), fill=PAL["gold"])
    d.point((24, 26 + y), fill=PAL["gold_hi"])
    # Waist sash & scabbard strap
    d.rectangle((19, 29 + y, 28, 32 + y), fill=coat_mid)
    d.line([(19, 30 + y), (28, 30 + y)], fill=trim_inner)
    d.rectangle((22, 29 + y, 25, 31 + y), fill=PAL["gold_hi"])
    # Diagonal sword scabbard across waist/hip
    d.line([(25, 29 + y), (33, 36 + y)], fill=PAL["wood_mid"], width=2)
    d.line([(24, 29 + y), (26, 31 + y)], fill=PAL["gold_hi"], width=2)

    # Ornate flared cape-shoulders & cuffs
    d.polygon([(12, 24 + y), (20, 21 + y), (20, 26 + y), (13, 27 + y)], fill=coat_hi)
    d.line([(13, 26 + y), (20, 25 + y)], fill=trim_col)
    d.polygon([(27, 21 + y), (35, 24 + y), (34, 27 + y), (27, 26 + y)], fill=coat_hi)
    d.line([(27, 25 + y), (34, 26 + y)], fill=trim_col)
    # Puffed coat cuffs + dark gloved hands
    d.polygon([(9, 28 + y), (15, 26 + y), (15, 32 + y), (8, 31 + y)], fill=coat_mid)
    d.line([(10, 27 + y), (14, 27 + y)], fill=trim_col)
    d.rectangle((9, 31 + y, 12, 33 + y), fill=INK)
    d.polygon([(32, 26 + y), (38, 28 + y), (39, 31 + y), (32, 32 + y)], fill=coat_mid)
    d.line([(33, 27 + y), (37, 27 + y)], fill=trim_col)
    d.rectangle((35, 31 + y, 38, 33 + y), fill=INK)

    # 4. Crisp Chibi Face & Expressive 3x3 Anime Eyes
    face_col = skin_tone[0] if skin_tone else PAL["skin"]
    face_sh = skin_tone[1] if skin_tone else PAL["skin_shadow"]
    d.polygon([(18, 15 + y), (29, 15 + y), (29, 21 + y), (27, 22 + y), (20, 22 + y), (18, 21 + y)], fill=face_col)
    d.line([(18, 15 + y), (29, 15 + y)], fill=face_sh)
    if skin_tone is None:
        px_dot(d, 19, 19 + y, PAL["blush"])
        px_dot(d, 28, 19 + y, PAL["blush"])
    d.line([(23, 21 + y), (24, 21 + y)], fill=(158, 92, 88, 255) if skin_tone is None else INK)

    # Left eye (19..21, y 17..19)
    d.rectangle((19, 17 + y, 21, 19 + y), fill=INK)
    px_dot(d, 19, 17 + y, PAL["white"])
    px_dot(d, 20, 19 + y, eye_col)
    px_dot(d, 21, 19 + y, eye_col)

    # Right eye OR golden star eyepatch (matching Pirate reference!)
    if eyepatch:
        d.rectangle((26, 17 + y, 29, 20 + y), fill=INK)
        px_dot(d, 27, 18 + y, PAL["gold_hi"])
        px_dot(d, 28, 18 + y, PAL["gold"])
        px_dot(d, 27, 17 + y, PAL["gold"])
        px_dot(d, 27, 19 + y, PAL["gold"])
        px_dot(d, 26, 18 + y, PAL["gold"])
    else:
        d.rectangle((26, 17 + y, 28, 19 + y), fill=INK)
        px_dot(d, 26, 17 + y, PAL["white"])
        px_dot(d, 27, 19 + y, eye_col)
        px_dot(d, 28, 19 + y, eye_col)

    # Lush Anime Hair Bangs & Side Locks framing face
    d.rectangle((17, 13 + y, 30, 15 + y), fill=h_mid)
    d.line([(18, 14 + y), (29, 14 + y)], fill=h_hi)
    # Jagged bangs tufts
    for bx in (18, 21, 24, 27):
        d.line([(bx, 15 + y), (bx, 16 + y)], fill=h_sh)
    # Side locks hugging face
    d.rectangle((16, 15 + y, 17, 23 + y), fill=h_mid)
    d.line([(16, 16 + y), (16, 21 + y)], fill=h_hi)
    d.rectangle((30, 15 + y, 31, 23 + y), fill=h_mid)
    d.line([(31, 16 + y), (31, 21 + y)], fill=h_hi)

    # 5. Optional Shoulder Companion (like Pirate's Blue Bird / Arcane Owl)
    if companion == "spirit_bird":
        by = y + (1 if frame == 2 else 0)
        d.polygon([(8, 19 + by), (13, 19 + by), (14, 24 + by), (10, 25 + by), (8, 22 + by)], fill=PAL["cyan"])
        d.polygon([(7, 17 + by), (11, 16 + by), (13, 19 + by), (9, 20 + by)], fill=(30, 118, 216, 255))
        d.polygon([(6, 19 + by), (8, 18 + by), (8, 21 + by)], fill=PAL["gold_hi"])
        px_dot(d, 10, 18 + by, INK)
    elif companion == "potion_aura":
        by = -1 if frame in (1, 2) else 0
        d.ellipse((6, 17 + by, 12, 23 + by), fill=PAL["emerald_dark"], outline=PAL["gold"])
        d.ellipse((8, 19 + by, 10, 21 + by), fill=PAL["emerald_hi"])
    elif companion == "floating_tome":
        by = -1 if frame in (1, 2) else 0
        d.rectangle((6, 17 + by, 13, 23 + by), fill=PAL["cream"], outline=PAL["gold_dark"])
        d.line([(10, 17 + by), (10, 23 + by)], fill=PAL["crimson"])
    elif companion == "spectral_wisp":
        by = -1 if frame in (1, 2) else 0
        d.ellipse((7, 17 + by, 12, 22 + by), fill=PAL["violet"], outline=PAL["white"])
        d.ellipse((35, 18 - by, 40, 23 - by), fill=PAL["violet"], outline=PAL["white"])

    # 6. Optional Held NPC Prop
    if weapon_prop == "cane":
        d.line([(36, 20 + y), (38, 41 + y)], fill=PAL["steel_hi"], width=2)
        d.rectangle((35, 18 + y, 39, 21 + y), fill=PAL["gold_hi"])
        px_dot(d, 37, 29 + y, PAL["white"])
    elif weapon_prop == "rifle":
        d.line([(33, 30 + y), (43, 24 + y)], fill=PAL["wood_hi"], width=2)
        d.line([(36, 28 + y), (44, 23 + y)], fill=PAL["steel_hi"], width=1)
        px_dot(d, 43, 23 + y, PAL["amber_hi"])
    elif weapon_prop == "staff":
        d.line([(37, 15 + y), (37, 40 + y)], fill=PAL["wood_hi"], width=2)
        d.ellipse((34, 10 + y, 40, 16 + y), fill=trim_inner, outline=PAL["gold_hi"])
        px_dot(d, 37, 12 + y, PAL["white"])
    elif weapon_prop == "halberd":
        d.line([(37, 8 + y), (37, 40 + y)], fill=PAL["gold_dark"], width=2)
        d.polygon([(37, 8 + y), (43, 13 + y), (37, 18 + y)], fill=PAL["crimson_hi"], outline=PAL["gold_hi"])
    elif weapon_prop == "shield":
        d.polygon([(7, 24 + y), (14, 24 + y), (14, 34 + y), (10, 38 + y), (7, 34 + y)], fill=PAL["steel"], outline=PAL["gold_hi"])
        d.line([(10, 26 + y), (10, 35 + y)], fill=PAL["gold"])
        d.line([(36, 22 + y), (39, 36 + y)], fill=PAL["steel_hi"], width=2)
    elif weapon_prop == "dagger":
        d.line([(35, 31 + y), (42, 23 + y)], fill=PAL["violet_hi"], width=2)
        d.line([(33, 30 + y), (37, 33 + y)], fill=PAL["gold"])

    # 7. Outline everything cleanly, then bake optional hat & shadow
    body_outlined = add_outline(im)
    if hat not in ("none", ""):
        hat_im = draw_chibi_hat_overlay(hat, dy=bob_y, plume_shift=plume_s, accent=trim_inner)
        body_outlined.paste(hat_im, (0, 0), hat_im)
    if with_shadow:
        body_outlined = add_floor_shadow(body_outlined)
    return body_outlined


# ---------------------------------------------------------------------------
# Hero Layers (Pre-shaded per Coat + Separate 4-Frame Hats + Pivot Weapons)
# ---------------------------------------------------------------------------

def generate_hero_assets() -> dict[str, Image.Image]:
    preview = {}
    pathway_style = {
        "crimson_vanguard": ("black", PAL["crimson_hi"], PAL["cream"], PAL["gold"]),
        "veil_of_mirrors": ("silver", PAL["violet"], PAL["cream"], PAL["violet_hi"]),
        "abyssal_whisper": ("navy", PAL["amber_hi"], PAL["cream"], PAL["gold"]),
    }
    for pid, (hair, eye, trim, t_in) in pathway_style.items():
        for coat in ("crimson", "obsidian", "midnight", "emerald"):
            frames = [
                draw_chibi_body(coat, hair, eye, trim, t_in, eyepatch=False, hat="none", companion="none", weapon_prop="none", frame=f)
                for f in range(4)
            ]
            make_sheet(frames, f"hero/hero_{pid}_{coat}_sheet.png")
            if coat == "crimson":
                preview[f"hero_{pid}"] = save_png(frames[0], f"hero/hero_{pid}.png")

    for hid in ("top_hat", "plague_hood", "tricorne", "crown"):
        frames = [
            draw_chibi_hat_overlay(hid, dy=(-1 if f in (1, 3) else 0), plume_shift=(1 if f in (1, 2) else 0))
            for f in range(4)
        ]
        make_sheet(frames, f"hero/hat_{hid}_sheet.png")
        preview[f"hat_{hid}"] = save_png(frames[0], f"hero/hat_{hid}.png")

    # Right-facing 32x32 pivot weapons for Soul Knight aim cursor
    for wid in ("silver_cane_sword", "nighthawk_revolver", "crimson_ritual_halberd"):
        w = new_img(32, 32)
        d = ImageDraw.Draw(w)
        if wid == "silver_cane_sword":
            d.rectangle((5, 14, 9, 17), fill=PAL["gold"])
            d.line([(10, 11), (10, 20)], fill=PAL["gold_hi"], width=2)
            d.polygon([(11, 14), (28, 15), (29, 16), (11, 17)], fill=PAL["steel_hi"])
            d.line([(12, 16), (26, 16)], fill=PAL["cyan_hi"])
            px_dot(d, 22, 13, PAL["white"])
        elif wid == "nighthawk_revolver":
            d.polygon([(4, 15), (8, 15), (9, 22), (5, 22)], fill=PAL["wood_mid"])
            d.rectangle((8, 13, 15, 17), fill=PAL["gold_dark"])
            d.rectangle((10, 14, 14, 16), fill=PAL["gold_hi"])
            d.rectangle((14, 12, 27, 15), fill=PAL["steel_hi"])
            d.line([(15, 14), (26, 14)], fill=PAL["steel_dark"])
            d.line([(11, 17), (14, 19)], fill=PAL["gold"])
        else:
            d.rectangle((3, 15, 24, 17), fill=PAL["wood_hi"])
            d.line([(4, 16), (23, 16)], fill=PAL["gold_dark"])
            d.polygon([(20, 8), (29, 13), (26, 22), (19, 18)], fill=PAL["crimson_hi"], outline=PAL["gold_hi"])
            d.polygon([(22, 12), (26, 14), (23, 19)], fill=PAL["amber_hi"])
        preview[f"wpn_{wid}"] = save_png(add_outline(w), f"hero/wpn_{wid}.png")
    return preview


# ---------------------------------------------------------------------------
# 6 Animated NPCs + 9 Chibi Portraits
# ---------------------------------------------------------------------------

def draw_chibi_portrait(
    coat_key: str,
    hair_key: str,
    hat: str,
    eye_col: RGBA,
    trim_col: RGBA = PAL["cream"],
    border_col: RGBA = PAL["gold"],
    eyepatch: bool = False,
    pale_undead: bool = False,
) -> Image.Image:
    """64x64 close-up chibi portrait matching the 48x48 sprite style."""
    p = new_img(64, 64, (20, 17, 28, 255))
    dp = ImageDraw.Draw(p)
    # Vignette backdrop + gold/crimson frame
    for r in range(28, 8, -4):
        dp.ellipse((32 - r, 34 - r, 32 + r, 34 + r), fill=(26 + (28 - r), 22 + (28 - r) // 2, 36 + (28 - r), 255))
    dp.rectangle((2, 2, 61, 61), outline=border_col, width=2)
    dp.rectangle((4, 4, 59, 59), outline=(72, 58, 38, 255), width=1)

    coat_sh, coat_mid, coat_hi = COAT_RAMPS.get(coat_key, COAT_RAMPS["crimson"])
    h_sh, h_mid, h_hi = HAIR_RAMPS.get(hair_key, HAIR_RAMPS["black"])
    skin = PAL["bone"] if pale_undead else PAL["skin"]
    skin_sh = PAL["bone_sh"] if pale_undead else PAL["skin_shadow"]

    # Shoulders & Victorian coat collar
    dp.polygon([(8, 61), (18, 42), (45, 42), (55, 61)], fill=coat_mid, outline=INK)
    dp.polygon([(14, 44), (25, 44), (22, 61), (10, 61)], fill=coat_hi)
    dp.polygon([(38, 44), (49, 44), (53, 61), (41, 61)], fill=coat_sh)
    dp.polygon([(25, 43), (38, 43), (35, 61), (28, 61)], fill=PAL["shirt"])
    dp.line([(19, 44), (27, 59)], fill=trim_col, width=2)
    dp.line([(44, 44), (36, 59)], fill=trim_col, width=2)
    dp.ellipse((29, 46, 34, 51), fill=PAL["gold_hi"], outline=PAL["gold_dark"])

    # Back hair & Head
    dp.polygon([(14, 20), (49, 20), (51, 46), (12, 46)], fill=h_sh, outline=INK)
    dp.ellipse((19, 20, 44, 45), fill=skin, outline=INK)
    dp.arc((19, 19, 44, 30), 180, 360, fill=skin_sh, width=2)
    # Blush & smirk
    dp.rectangle((21, 35, 23, 36), fill=PAL["blush"])
    dp.rectangle((40, 35, 42, 36), fill=PAL["blush"])
    dp.line([(29, 40), (34, 40)], fill=(154, 88, 84, 255), width=2)

    # Big Expressive Anime Eyes (5x6)
    dp.rectangle((23, 29, 27, 34), fill=INK)
    dp.rectangle((24, 32, 26, 34), fill=eye_col)
    dp.rectangle((23, 29, 24, 30), fill=PAL["white"])
    if eyepatch:
        dp.rectangle((35, 29, 41, 35), fill=INK)
        dp.line([(36, 32), (40, 32)], fill=PAL["gold_hi"], width=1)
        dp.line([(38, 30), (38, 34)], fill=PAL["gold_hi"], width=1)
        dp.line([(31, 27), (43, 31)], fill=INK, width=2)
    else:
        dp.rectangle((36, 29, 40, 34), fill=INK)
        dp.rectangle((37, 32, 39, 34), fill=eye_col)
        dp.rectangle((36, 29, 37, 30), fill=PAL["white"])

    # Bangs & side locks
    dp.polygon([(16, 20), (47, 20), (45, 28), (40, 24), (35, 29), (30, 24), (24, 28), (19, 24)], fill=h_mid, outline=INK)
    dp.line([(21, 22), (42, 22)], fill=h_hi, width=2)
    dp.rectangle((16, 25, 20, 44), fill=h_mid, outline=INK)
    dp.rectangle((43, 25, 47, 44), fill=h_mid, outline=INK)

    # Scaled Hat crown inside portrait frame (dy=2 keeps plume clear of top border)
    hat_big = draw_chibi_hat_overlay(hat, dy=2, plume_shift=0).resize((64, 64), Image.Resampling.NEAREST)
    p.paste(hat_big, (0, 0), hat_big)
    dp.rectangle((2, 2, 61, 61), outline=border_col, width=2)
    return p


def generate_npcs_and_portraits() -> tuple[dict[str, Image.Image], dict[str, Image.Image]]:
    specs = {
        "old_neil": ("emerald", "silver", "top_hat", PAL["emerald_hi"], False, "potion_aura", "staff"),
        "captain_dunn": ("slate", "black", "top_hat", PAL["cyan"], False, "none", "rifle"),
        "madame_daly": ("violet", "blonde", "tricorne", PAL["violet_hi"], False, "spectral_wisp", "staff"),
        "archivist_roselle": ("royal_gold", "brown", "crown", PAL["amber_hi"], False, "floating_tome", "cane"),
        "mr_azik": ("midnight", "navy", "tricorne", PAL["violet"], True, "spirit_bird", "cane"),
        "miss_sharron": ("obsidian", "silver", "bonnet", PAL["crimson_hi"], False, "spectral_wisp", "dagger"),
    }
    npcs = {}
    portraits = {}
    for nid, (coat, hair, hat, eye, eye_p, comp, prop) in specs.items():
        frames = [
            draw_chibi_body(coat, hair, eye, PAL["cream"], PAL["gold"], eyepatch=eye_p, hat=hat, companion=comp, weapon_prop=prop, frame=f)
            for f in range(4)
        ]
        make_sheet(frames, f"npcs/{nid}_sheet.png")
        npcs[nid] = save_png(frames[0], f"npcs/{nid}.png")
        portraits[nid] = save_png(
            draw_chibi_portrait(coat, hair, hat, eye, eyepatch=eye_p, border_col=PAL["gold"]),
            f"portraits/{nid}.png",
        )

    boss_ports = {
        "lord_vance": ("violet", "silver", "plague_hood", PAL["cyan"], True),
        "inquisitor_elena": ("crimson", "auburn", "crown", PAL["amber_hi"], False),
        "archon_malakor": ("crimson", "black", "mitre", PAL["crimson_hi"], True),
    }
    for bid, (coat, hair, hat, eye, undead) in boss_ports.items():
        portraits[bid] = save_png(
            draw_chibi_portrait(coat, hair, hat, eye, border_col=PAL["crimson_hi"], pale_undead=undead),
            f"portraits/{bid}.png",
        )
    return npcs, portraits


# ---------------------------------------------------------------------------
# 6 Animated Army Units
# ---------------------------------------------------------------------------

def generate_army() -> dict[str, Image.Image]:
    specs = {
        "clockwork_vanguard": ("steel", "silver", "helm", PAL["amber_hi"], "none", "shield"),
        "nighthawk_rifleman": ("slate", "navy", "top_hat", PAL["cyan"], "none", "rifle"),
        "sanguine_acolyte": ("crimson", "auburn", "plague_hood", PAL["emerald_hi"], "potion_aura", "staff"),
        "fog_assassin": ("obsidian", "silver", "tricorne", PAL["violet_hi"], "spectral_wisp", "dagger"),
        "runic_arcanist": ("midnight", "blonde", "top_hat", PAL["cyan_hi"], "floating_tome", "staff"),
        "iron_templar": ("royal_gold", "black", "helm", PAL["gold_hi"], "none", "halberd"),
    }
    out = {}
    for uid, (coat, hair, hat, eye, comp, prop) in specs.items():
        frames = [
            draw_chibi_body(coat, hair, eye, PAL["cream"], PAL["gold"], hat=hat, companion=comp, weapon_prop=prop, frame=f)
            for f in range(4)
        ]
        make_sheet(frames, f"army/{uid}_sheet.png")
        out[uid] = save_png(frames[0], f"army/{uid}.png")
    return out


# ---------------------------------------------------------------------------
# 10 Animated Monsters & Bosses (48x48 and 56x56)
# ---------------------------------------------------------------------------

def draw_monster_frame(mid: str, frame: int) -> Image.Image:
    bob = -1 if frame in (1, 3) else 0
    swing = 1 if frame == 1 else (-1 if frame == 3 else 0)

    if mid == "ashen_thrall":
        return draw_chibi_body("slate", "black", PAL["crimson_hi"], PAL["bone_sh"], PAL["crimson"], hat="helm", weapon_prop="cane", frame=frame, skin_tone=((158, 150, 172, 255), (104, 96, 122, 255)))

    if mid == "plague_apothecary":
        im = draw_chibi_body("emerald", "black", PAL["emerald_hi"], PAL["bone"], PAL["emerald"], hat="plague_hood", companion="potion_aura", weapon_prop="staff", frame=frame, skin_tone=((68, 86, 76, 255), (38, 52, 46, 255)))
        d = ImageDraw.Draw(im)
        # Signature curved ivory Plague Doctor beak mask + glowing emerald lenses
        d.ellipse((19, 17 + bob, 22, 20 + bob), fill=PAL["emerald_hi"], outline=INK)
        d.ellipse((25, 17 + bob, 28, 20 + bob), fill=PAL["emerald_hi"], outline=INK)
        d.polygon([(22, 18 + bob), (33, 21 + bob), (31, 23 + bob), (21, 22 + bob)], fill=PAL["bone"], outline=INK)
        d.line([(23, 20 + bob), (30, 21 + bob)], fill=PAL["bone_sh"])
        return im

    if mid == "whispering_stalker":
        return draw_chibi_body("violet", "black", PAL["crimson_hi"], PAL["violet_hi"], PAL["crimson"], hat="plague_hood", companion="spectral_wisp", weapon_prop="dagger", frame=frame, skin_tone=((64, 52, 92, 255), (38, 28, 62, 255)))

    if mid == "clockwork_hound":
        im = new_img(48, 48)
        d = ImageDraw.Draw(im)
        y = bob
        # Brass cogwheel spinning on back
        cx, cy = 22, 19 + y
        d.ellipse((cx - 5, cy - 5, cx + 5, cy + 5), fill=PAL["gold"], outline=PAL["gold_dark"])
        for a in range(4):
            ang = math.radians(a * 45 + frame * 22)
            d.point((int(cx + math.cos(ang) * 6), int(cy + math.sin(ang) * 6)), fill=PAL["gold_hi"])
        # Armored chassis & leaping paws
        d.polygon([(12, 24 + y), (30, 22 + y), (32, 32 + y), (14, 33 + y)], fill=PAL["gold_dark"])
        d.rectangle((15, 24 + y, 27, 29 + y), fill=PAL["gold"])
        d.line([(16, 25 + y), (26, 25 + y)], fill=PAL["gold_hi"])
        # Hound jawed head facing right
        d.polygon([(27, 17 + y), (39, 20 + y), (38, 25 + y), (29, 27 + y), (26, 22 + y)], fill=PAL["gold"])
        d.polygon([(28, 16 + y), (31, 13 + y), (32, 18 + y)], fill=PAL["steel_hi"])
        d.rectangle((33, 20 + y, 35, 22 + y), fill=PAL["crimson_hi"])
        # Articulated legs
        d.line([(14, 32 + y), (11 + swing, 41)], fill=PAL["steel"], width=3)
        d.line([(20, 32 + y), (19 - swing, 41)], fill=PAL["steel_hi"], width=2)
        d.line([(29, 31 + y), (33 + swing, 41)], fill=PAL["steel"], width=3)
        # Spring tail
        d.line([(12, 25 + y), (7, 20 + y - swing)], fill=PAL["amber_hi"], width=2)
        return add_floor_shadow(add_outline(im), rx=13)

    if mid == "wraith_acolyte":
        im = new_img(48, 48)
        d = ImageDraw.Draw(im)
        fy = -2 if frame in (1, 2) else 0
        # Floating tattered indigo cloak + jagged hem
        d.polygon([(24, 8 + fy), (34, 21 + fy), (37 + swing, 36 + fy), (30, 33 + fy), (24, 38 + fy), (18, 33 + fy), (11 + swing, 36 + fy), (14, 21 + fy)], fill=(48, 26, 98, 255))
        d.polygon([(24, 10 + fy), (30, 22 + fy), (24, 33 + fy), (18, 22 + fy)], fill=PAL["violet"])
        # Hollow cowl & glowing cyan eyes
        d.ellipse((18, 13 + fy, 29, 24 + fy), fill=INK)
        d.rectangle((20, 17 + fy, 22, 19 + fy), fill=PAL["cyan_hi"])
        d.rectangle((25, 17 + fy, 27, 19 + fy), fill=PAL["cyan_hi"])
        # Floating runes
        d.rectangle((10, 19 - fy, 12, 22 - fy), fill=PAL["cyan"])
        d.rectangle((35, 21 - fy, 37, 24 - fy), fill=PAL["cyan"])
        return add_floor_shadow(add_outline(im), rx=9)

    if mid == "mirror_marionette":
        im = draw_chibi_body("violet", "silver", PAL["crimson_hi"], PAL["white"], PAL["cyan"], hat="crown", companion="spectral_wisp", weapon_prop="dagger", frame=frame, skin_tone=(PAL["white"], (188, 194, 218, 255)))
        d = ImageDraw.Draw(im)
        d.line([(13, 0), (13, 28 + bob)], fill=PAL["steel_hi"], width=1)
        d.line([(35, 0), (35, 28 + bob)], fill=PAL["steel_hi"], width=1)
        return im

    if mid == "cathedral_gargoyle":
        im = new_img(48, 48)
        d = ImageDraw.Draw(im)
        wflap = 4 if frame in (1, 2) else 0
        # Carved gothic stone bat wings with dark membrane + highlight bone ribs
        d.polygon([(17, 20 + bob), (3, 9 + wflap), (7, 27 + wflap // 2), (16, 26 + bob)], fill=PAL["brick_mid"])
        d.line([(16, 20 + bob), (4, 10 + wflap)], fill=PAL["stone_light"], width=2)
        d.polygon([(31, 20 + bob), (45, 9 + wflap), (41, 27 + wflap // 2), (32, 26 + bob)], fill=PAL["brick_mid"])
        d.line([(32, 20 + bob), (44, 10 + wflap)], fill=PAL["stone_light"], width=2)
        # Sculpted chest & rune core
        d.polygon([(17, 14 + bob), (31, 14 + bob), (33, 33 + bob), (15, 33 + bob)], fill=PAL["brick_hi"])
        d.polygon([(19, 20 + bob), (29, 20 + bob), (28, 30 + bob), (20, 30 + bob)], fill=PAL["brick_dark"])
        d.polygon([(24, 21 + bob), (27, 25 + bob), (24, 29 + bob), (21, 25 + bob)], fill=PAL["amber"])
        # Curved devil horns, glowing amber eyes & fangs
        d.polygon([(17, 15 + bob), (11, 5 + bob), (20, 12 + bob)], fill=PAL["steel_hi"])
        d.polygon([(31, 15 + bob), (37, 5 + bob), (28, 12 + bob)], fill=PAL["steel_hi"])
        d.rectangle((19, 16 + bob, 22, 18 + bob), fill=PAL["amber_hi"])
        d.rectangle((26, 16 + bob, 29, 18 + bob), fill=PAL["amber_hi"])
        d.line([(20, 21 + bob), (28, 21 + bob)], fill=PAL["bone"])
        d.rectangle((16, 33 + bob, 21, 41), fill=PAL["brick_dark"])
        d.rectangle((27, 33 + bob, 32, 41), fill=PAL["brick_dark"])
        return add_floor_shadow(add_outline(im), rx=12)

    if mid == "bone_astrolabe":
        im = new_img(48, 48)
        d = ImageDraw.Draw(im)
        fy = -1 if frame in (1, 2) else 0
        cx, cy = 24, 22 + fy
        d.ellipse((7, 5 + fy, 41, 39 + fy), outline=PAL["bone"], width=3)
        d.ellipse((12, 10 + fy, 36, 34 + fy), outline=PAL["gold"], width=2)
        for i in range(4):
            a = math.radians(i * 90 + frame * 22)
            ox, oy = int(cx + math.cos(a) * 16), int(cy + math.sin(a) * 16)
            d.ellipse((ox - 2, oy - 2, ox + 2, oy + 2), fill=PAL["crimson_hi"])
        d.ellipse((18, 16 + fy, 30, 28 + fy), fill=PAL["gold_hi"], outline=PAL["crimson"])
        d.ellipse((21, 19 + fy, 27, 25 + fy), fill=PAL["crimson_hi"])
        d.point((24, 22 + fy), fill=INK)
        return add_floor_shadow(add_outline(im), rx=10)

    if mid == "corrupted_bishop":
        base = draw_chibi_body("crimson", "silver", PAL["crimson_hi"], PAL["gold_hi"], PAL["crimson"], hat="mitre", companion="spectral_wisp", weapon_prop="staff", frame=frame, with_shadow=False, skin_tone=(PAL["bone"], PAL["bone_sh"]))
        big = base.resize((56, 56), Image.Resampling.NEAREST)
        return add_floor_shadow(big, cx=28, cy=50, rx=14, ry=4)

    # crimson_abomination (56x56 Eldritch Boss)
    im = new_img(56, 56)
    d = ImageDraw.Draw(im)
    y = bob
    for ang_deg, col in ((210, PAL["crimson"]), (330, PAL["crimson"]), (165, PAL["crimson_dark"]), (15, PAL["crimson_dark"])):
        ang = math.radians(ang_deg + swing * 12)
        tx, ty = int(28 + math.cos(ang) * 23), int(26 + y + math.sin(ang) * 18)
        d.line([(28, 25 + y), (tx, ty)], fill=col, width=4)
        d.ellipse((tx - 2, ty - 2, tx + 2, ty + 2), fill=PAL["bone"])
    d.ellipse((13, 10 + y, 43, 41 + y), fill=PAL["crimson_dark"])
    d.ellipse((16, 13 + y, 40, 37 + y), fill=PAL["crimson"])
    d.arc((15, 11 + y, 41, 37 + y), 200, 340, fill=PAL["gold"], width=2)
    # Huge Eldritch Eye
    d.ellipse((21, 18 + y, 35, 31 + y), fill=PAL["amber_hi"], outline=INK)
    d.rectangle((27, 20 + y, 29, 29 + y), fill=INK)
    d.point((25, 21 + y), fill=PAL["white"])
    return add_floor_shadow(add_outline(im), cx=28, cy=48, rx=15, ry=4)


def generate_monsters() -> dict[str, Image.Image]:
    ids = [
        "ashen_thrall",
        "clockwork_hound",
        "wraith_acolyte",
        "mirror_marionette",
        "cathedral_gargoyle",
        "plague_apothecary",
        "whispering_stalker",
        "bone_astrolabe",
        "corrupted_bishop",
        "crimson_abomination",
    ]
    out = {}
    for mid in ids:
        frames = [draw_monster_frame(mid, f) for f in range(4)]
        make_sheet(frames, f"monsters/{mid}_sheet.png")
        out[mid] = save_png(frames[0], f"monsters/{mid}.png")
    return out


# ---------------------------------------------------------------------------
# Environment Tiles, Flickering Torches & Hub Training Dummy
# ---------------------------------------------------------------------------

def generate_tiles() -> dict[str, Image.Image]:
    out = {}

    # Stone floors (cool dark gothic slate matching reference floor texture!)
    for variant, fname in ((0, "floor_stone_0.png"), (1, "floor_stone_1.png"), (2, "floor_rune.png")):
        im = new_img(32, 32, (28, 25, 38, 255))
        d = ImageDraw.Draw(im)
        rects = (
            [(1, 1, 14, 14), (16, 1, 30, 14), (1, 16, 14, 30), (16, 16, 30, 30)]
            if variant == 0
            else [(1, 1, 19, 13), (21, 1, 30, 13), (1, 15, 10, 30), (12, 15, 30, 30)]
        )
        for idx, r in enumerate(rects):
            fill = (42, 38, 56, 255) if (idx + variant) % 2 == 0 else (35, 32, 48, 255)
            d.rectangle(r, fill=fill)
            d.line([(r[0], r[1]), (r[2], r[1])], fill=(60, 54, 78, 255))
            d.point((r[0] + 2, r[1] + 2), fill=(52, 47, 69, 255))
        if variant == 2:
            d.ellipse((5, 5, 26, 26), outline=PAL["gold_dark"], width=1)
            d.polygon([(16, 7), (25, 16), (16, 25), (7, 16)], outline=PAL["gold"])
        out[fname] = save_png(im, f"tiles/{fname}")

    # Brick wall + 4-frame flickering torch wall
    def _wall_base(torch_f: int | None = None) -> Image.Image:
        im = new_img(32, 32, INK)
        d = ImageDraw.Draw(im)
        d.rectangle((0, 0, 31, 19), fill=PAL["brick_hi"])
        d.rectangle((0, 19, 31, 31), fill=PAL["brick_dark"])
        for y in (0, 9, 19, 26):
            d.line([(0, y), (31, y)], fill=INK)
        for x in (8, 22):
            d.line([(x, 0), (x, 9)], fill=INK)
            d.line([(x - 5, 9), (x - 5, 19)], fill=INK)
        d.rectangle((1, 20, 30, 30), fill=PAL["brick_mid"])
        if torch_f is not None:
            d.rectangle((14, 15, 17, 25), fill=PAL["gold_dark"])
            d.rectangle((13, 14, 18, 16), fill=PAL["gold"])
            dx = (1 if torch_f in (1, 3) else 0)
            tip_y = 4 if torch_f == 2 else 6
            d.polygon([(11, 14), (16 + dx, tip_y), (21, 14)], fill=PAL["amber"])
            d.polygon([(13, 14), (16, tip_y + 3), (19, 14)], fill=PAL["amber_hi"])
            px_dot(d, 16, 11, PAL["white"])
        return im

    out["wall_brick.png"] = save_png(_wall_base(None), "tiles/wall_brick.png")
    torch_frames = [_wall_base(f) for f in range(4)]
    make_sheet(torch_frames, "tiles/wall_torch_sheet.png")
    out["wall_torch.png"] = save_png(torch_frames[0], "tiles/wall_torch.png")

    # Hub Wood & Plush Carpet
    wood = new_img(32, 32, PAL["wood_dark"])
    dw = ImageDraw.Draw(wood)
    for y in range(0, 32, 8):
        dw.rectangle((0, y + 1, 31, y + 7), fill=PAL["wood_mid"])
        dw.line([(0, y + 1), (31, y + 1)], fill=PAL["wood_hi"])
        dw.line([(12 + (y % 16), y), (12 + (y % 16), y + 7)], fill=PAL["wood_dark"])
    out["hub_wood.png"] = save_png(wood, "tiles/hub_wood.png")

    carpet = new_img(32, 32, (84, 16, 24, 255))
    dc = ImageDraw.Draw(carpet)
    dc.rectangle((2, 2, 29, 29), fill=(128, 22, 34, 255), outline=PAL["gold"])
    dc.polygon([(16, 6), (25, 16), (16, 26), (7, 16)], outline=PAL["gold_dark"])
    dc.point((16, 16), fill=PAL["gold_hi"])
    out["hub_carpet.png"] = save_png(carpet, "tiles/hub_carpet.png")

    # Entrance, Core Altar, Pedestal, Trap Plate
    gate = out["floor_stone_0.png"].copy()
    dg = ImageDraw.Draw(gate)
    dg.arc((4, 3, 27, 28), 180, 360, fill=PAL["emerald"], width=2)
    dg.rectangle((6, 13, 25, 29), fill=(12, 54, 42, 225), outline=PAL["emerald_hi"])
    dg.rectangle((14, 7, 17, 28), fill=PAL["gold_hi"])
    out["entrance_gate.png"] = save_png(gate, "tiles/entrance_gate.png")

    core = out["floor_rune.png"].copy()
    dco = ImageDraw.Draw(core)
    dco.ellipse((5, 5, 26, 26), fill=(68, 12, 24, 235), outline=PAL["gold"])
    dco.polygon([(16, 4), (24, 16), (16, 28), (8, 16)], fill=PAL["crimson_hi"], outline=PAL["gold_hi"])
    dco.ellipse((13, 13, 19, 19), fill=PAL["white"])
    out["core_altar.png"] = save_png(core, "tiles/core_altar.png")

    ped = out["floor_stone_0.png"].copy()
    dp = ImageDraw.Draw(ped)
    dp.rectangle((9, 14, 22, 28), fill=PAL["stone_light"], outline=PAL["gold"])
    dp.rectangle((7, 11, 24, 15), fill=PAL["gold_dark"], outline=PAL["gold_hi"])
    out["artifact_pedestal.png"] = save_png(ped, "tiles/artifact_pedestal.png")

    trap = out["floor_stone_1.png"].copy()
    dt = ImageDraw.Draw(trap)
    dt.rectangle((7, 7, 24, 24), fill=(48, 22, 28, 255), outline=PAL["crimson"])
    dt.ellipse((13, 13, 18, 18), fill=PAL["crimson_hi"])
    out["trap_plate.png"] = save_png(trap, "tiles/trap_plate.png")

    # Hub Training Dummy (48x48 Knight Straw Target)
    dum = new_img(48, 48)
    dd = ImageDraw.Draw(dum)
    dd.line([(24, 22), (24, 41)], fill=PAL["wood_mid"], width=3)
    dd.line([(16, 41), (32, 41)], fill=PAL["wood_dark"], width=3)
    dd.line([(13, 25), (35, 25)], fill=PAL["wood_hi"], width=3)
    dd.polygon([(18, 20), (30, 20), (32, 34), (16, 34)], fill=PAL["gold_dark"], outline=PAL["gold"])
    dd.ellipse((19, 10, 29, 20), fill=PAL["cream"], outline=PAL["gold_dark"])
    dd.ellipse((22, 25, 26, 29), fill=PAL["crimson_hi"])
    out["training_dummy.png"] = save_png(add_floor_shadow(add_outline(dum)), "tiles/training_dummy.png")
    return out


# ---------------------------------------------------------------------------
# Items, Traps & Sealed Artifacts (32x32 Crisp Icons)
# ---------------------------------------------------------------------------

def generate_items() -> dict[str, Image.Image]:
    out = {}
    potions = {
        "crimson_vitality_potion": PAL["crimson_hi"],
        "sanity_draught": PAL["emerald"],
        "spirit_elixir": PAL["cyan"],
        "alchemical_stimulant": PAL["amber"],
        "silver_ward_talisman": PAL["steel_hi"],
        "crimson_firebomb": (255, 94, 42, 255),
        "antidote_tincture": PAL["emerald_hi"],
        "fog_blink_tonic": PAL["violet"],
    }
    for pid, liquid in potions.items():
        im = new_img(32, 32)
        d = ImageDraw.Draw(im)
        d.rectangle((13, 5, 18, 8), fill=PAL["wood_hi"])
        d.rectangle((12, 8, 19, 13), fill=PAL["gold"])
        d.ellipse((7, 12, 24, 28), fill=(35, 35, 50, 220), outline=PAL["steel_hi"], width=2)
        d.ellipse((9, 17, 22, 26), fill=liquid)
        px_dot(d, 12, 19, PAL["white"])
        px_dot(d, 13, 18, PAL["white"])
        out[pid] = save_png(add_outline(im), f"items/potion_{pid}.png")

    gear = {
        "nighthawk_revolver": ("gun", PAL["steel_hi"]),
        "silver_cane_sword": ("sword", PAL["gold"]),
        "crimson_ritual_halberd": ("halberd", PAL["crimson_hi"]),
        "victorian_trenchcoat": ("coat", PAL["stone_light"]),
        "cathedral_vestments": ("coat", PAL["crimson"]),
        "brass_plate_corset": ("coat", PAL["gold"]),
        "evernight_silver_charm": ("charm", PAL["violet"]),
        "sun_brooch": ("charm", PAL["amber_hi"]),
    }
    for gid, (kind, col) in gear.items():
        im = new_img(32, 32)
        d = ImageDraw.Draw(im)
        if kind == "gun":
            d.rectangle((6, 11, 25, 15), fill=col)
            d.rectangle((7, 15, 12, 23), fill=PAL["wood_hi"])
            d.rectangle((11, 13, 15, 16), fill=PAL["gold"])
        elif kind == "sword":
            d.line([(7, 25), (24, 7)], fill=PAL["steel_hi"], width=3)
            d.line([(9, 19), (15, 25)], fill=col, width=2)
        elif kind == "halberd":
            d.line([(14, 4), (14, 28)], fill=PAL["wood_hi"], width=2)
            d.polygon([(14, 5), (25, 11), (14, 17)], fill=col, outline=PAL["gold_hi"])
        elif kind == "coat":
            d.polygon([(9, 7), (22, 7), (26, 26), (5, 26)], fill=col, outline=PAL["gold"])
            d.line([(16, 8), (16, 26)], fill=PAL["gold_dark"], width=2)
        else:
            d.ellipse((8, 8, 23, 23), fill=col, outline=PAL["gold_hi"], width=2)
            d.ellipse((13, 13, 18, 18), fill=PAL["white"])
        out[gid] = save_png(add_outline(im), f"items/gear_{gid}.png")

    traps = {
        "runic_snare": PAL["violet"],
        "alchemical_miasma": PAL["emerald"],
        "mirror_sigil": PAL["cyan"],
        "whispering_glyph": PAL["amber"],
        "guillotine_pendulum": PAL["crimson_hi"],
    }
    for tid, col in traps.items():
        im = new_img(32, 32)
        d = ImageDraw.Draw(im)
        d.polygon([(16, 4), (27, 26), (4, 26)], fill=(42, 20, 26, 220), outline=col, width=2)
        d.ellipse((13, 15, 18, 20), fill=col)
        out[tid] = save_png(add_outline(im), f"items/trap_{tid}.png")

    arts = {
        "clockwork_monocle": PAL["gold"],
        "weeping_chalice": PAL["crimson_hi"],
        "silver_pendulum": PAL["steel_hi"],
        "lantern_of_whispering_ash": PAL["amber"],
        "mirror_of_the_pale_duke": PAL["violet"],
        "grimoire_of_stolen_names": PAL["crimson"],
        "crown_of_the_crimson_moon": PAL["crimson_hi"],
        "bell_of_the_sunken_cathedral": PAL["gold_hi"],
    }
    for aid, col in arts.items():
        im = new_img(32, 32)
        d = ImageDraw.Draw(im)
        d.ellipse((5, 5, 26, 26), outline=PAL["gold"], width=2)
        d.polygon([(16, 7), (24, 16), (16, 25), (8, 16)], fill=col, outline=PAL["gold_hi"])
        d.ellipse((13, 13, 18, 18), fill=PAL["white"])
        out[aid] = save_png(add_outline(im), f"items/artifact_{aid}.png")
    return out


# ---------------------------------------------------------------------------
# Soul Knight Attack & Ability VFX Sprite Sheets (vfx/*.png)
# ---------------------------------------------------------------------------

def generate_vfx() -> dict[str, list[Image.Image]]:
    out: dict[str, list[Image.Image]] = {}

    # 1. Silver / Crimson Crescent Sword Slash (5 frames)
    for name, sz, c_outer, c_inner in (
        ("slash_silver", 64, PAL["cyan"], PAL["white"]),
        ("slash_crimson", 80, PAL["crimson_hi"], PAL["amber_hi"]),
    ):
        frames = []
        mid = sz // 2
        rad = int(sz * 0.43)
        for f in range(5):
            im = new_img(sz, sz)
            d = ImageDraw.Draw(im)
            start_deg = -88 + f * 16
            span = max(55, 165 - f * 20)
            width_o = max(4, 15 - f * 2)
            width_i = max(2, 8 - f)
            d.arc((mid - rad, mid - rad, mid + rad, mid + rad), start_deg, start_deg + span, fill=c_outer, width=width_o)
            d.arc((mid - rad + 2, mid - rad + 2, mid + rad - 2, mid + rad - 2), start_deg + 10, start_deg + span - 10, fill=c_inner, width=width_i)
            for trail in (0.4, 0.72):
                a = math.radians(start_deg + span * trail)
                sx, sy = int(mid + math.cos(a) * rad), int(mid + math.sin(a) * rad)
                d.line([(sx - 5, sy), (sx + 5, sy)], fill=PAL["white"])
                d.line([(sx, sy - 5), (sx, sy + 5)], fill=PAL["white"])
            frames.append(add_outline(im, INK))
        make_sheet(frames, f"vfx/{name}_sheet.png")
        out[name] = frames

    # 2. Silver Bullet & Enemy Bolt (4 frames x 24x24)
    for name, c_core, c_glow in (
        ("bullet_silver", PAL["white"], PAL["cyan"]),
        ("fx_enemy_bolt", PAL["crimson_hi"], PAL["violet"]),
    ):
        frames = []
        for f in range(4):
            im = new_img(24, 24)
            d = ImageDraw.Draw(im)
            r = 5 + (f % 2)
            d.polygon([(3, 12), (12, 12 - r), (20, 12), (12, 12 + r)], fill=c_glow)
            d.ellipse((11, 9, 19, 15), fill=c_core)
            px_dot(d, 4 + f, 10, c_glow)
            px_dot(d, 5 + f, 14, c_glow)
            frames.append(add_outline(im))
        make_sheet(frames, f"vfx/{name}_sheet.png")
        out[name] = frames

    # 3. Muzzle Flash (3 frames x 32x32)
    m_frames = []
    for f in range(3):
        im = new_img(32, 32)
        d = ImageDraw.Draw(im)
        r = 11 - f * 3
        d.polygon([(4, 16), (14, 16 - r), (28, 16), (14, 16 + r)], fill=PAL["amber_hi"])
        d.polygon([(7, 16), (13, 12), (22, 16), (13, 20)], fill=PAL["white"])
        m_frames.append(add_outline(im))
    make_sheet(m_frames, "vfx/muzzle_flash_sheet.png")
    out["muzzle_flash"] = m_frames

    # 4. Pathway Ultimates & Firebomb (6 frames x 96x96)
    burst_specs = (
        ("skill_cinder_cleave", PAL["crimson_hi"], PAL["amber_hi"], PAL["gold_hi"]),
        ("skill_mirror_nova", PAL["violet"], PAL["cyan_hi"], PAL["white"]),
        ("skill_abyssal_whisper", PAL["violet_dark"], PAL["crimson_hi"], PAL["amber"]),
        ("fx_firebomb", (244, 82, 24, 255), PAL["amber_hi"], PAL["white"]),
    )
    for name, c1, c2, c3 in burst_specs:
        frames = []
        for f in range(6):
            im = new_img(96, 96)
            d = ImageDraw.Draw(im)
            r = int(14 + f * 6.5)
            w = max(2, 10 - f)
            d.ellipse((48 - r, 48 - r, 48 + r, 48 + r), outline=c1, width=w)
            r2 = max(4, int(r * 0.68))
            d.ellipse((48 - r2, 48 - r2, 48 + r2, 48 + r2), outline=c2, width=max(1, w - 3))
            # 8 radial mystic beams
            for k in range(8):
                a = math.radians(k * 45 + f * 12)
                x1, y1 = int(48 + math.cos(a) * (r2 * 0.4)), int(48 + math.sin(a) * (r2 * 0.4))
                x2, y2 = int(48 + math.cos(a) * (r + 4)), int(48 + math.sin(a) * (r + 4))
                d.line([(x1, y1), (x2, y2)], fill=c3, width=max(1, 4 - f // 2))
            frames.append(add_outline(im))
        make_sheet(frames, f"vfx/{name}_sheet.png")
        out[name] = frames

    # 5. Heal Aura (6 frames x 64x64)
    h_frames = []
    for f in range(6):
        im = new_img(64, 64)
        d = ImageDraw.Draw(im)
        r = 12 + f * 3
        d.ellipse((32 - r, 36 - r // 2, 32 + r, 36 + r // 2), outline=PAL["emerald"], width=max(1, 4 - f // 2))
        for i in range(6):
            a = math.radians(i * 60 + f * 25)
            sx = int(32 + math.cos(a) * (r - 2))
            sy = int(38 - f * 5 + math.sin(a) * 6)
            d.line([(sx - 2, sy), (sx + 2, sy)], fill=PAL["gold_hi"])
            d.line([(sx, sy - 2), (sx, sy + 2)], fill=PAL["emerald_hi"])
        h_frames.append(im)
    make_sheet(h_frames, "vfx/fx_heal_aura_sheet.png")
    out["fx_heal_aura"] = h_frames

    # 6. Hit Spark & Dash Dust (4 frames x 32x32)
    s_frames, d_frames = [], []
    for f in range(4):
        im = new_img(32, 32)
        d = ImageDraw.Draw(im)
        r = 5 + f * 3
        for k in range(6):
            a = math.radians(k * 60 + f * 15)
            d.line([(16, 16), (int(16 + math.cos(a) * r), int(16 + math.sin(a) * r))], fill=PAL["amber_hi"], width=max(1, 3 - f // 2))
        d.ellipse((13, 13, 19, 19), fill=PAL["white"])
        s_frames.append(add_outline(im))

        dim = new_img(32, 32)
        dd = ImageDraw.Draw(dim)
        pr = max(2, 7 - f)
        dd.ellipse((14 - pr - f * 2, 16 - pr, 14 + pr - f * 2, 16 + pr), fill=PAL["cream"], outline=PAL["gold_dark"])
        dd.ellipse((18 - pr, 18 - pr // 2, 18 + pr, 18 + pr // 2), fill=PAL["steel_hi"])
        d_frames.append(dim)
    make_sheet(s_frames, "vfx/fx_hit_spark_sheet.png")
    make_sheet(d_frames, "vfx/fx_dash_dust_sheet.png")
    out["fx_hit_spark"] = s_frames
    out["fx_dash_dust"] = d_frames
    return out


# ---------------------------------------------------------------------------
# Visual Showcase Sheet
# ---------------------------------------------------------------------------

def build_showcase(hero: dict[str, Image.Image], npcs: dict[str, Image.Image], army: dict[str, Image.Image], monsters: dict[str, Image.Image], portraits: dict[str, Image.Image], vfx: dict[str, list[Image.Image]]) -> None:
    entries: list[tuple[str, Image.Image]] = []
    # Showcase hero presets styled cleanly
    entries.append(("Preset:Corsair", draw_chibi_body("midnight", "navy", PAL["violet"], eyepatch=True, hat="tricorne", companion="spirit_bird", frame=0)))
    entries.append(("Preset:Klein", draw_chibi_body("crimson", "black", PAL["amber_hi"], hat="top_hat", weapon_prop="cane", frame=0)))
    entries.append(("Preset:Audrey", draw_chibi_body("emerald", "blonde", PAL["emerald_hi"], hat="crown", companion="spectral_wisp", frame=0)))
    for k, im in npcs.items():
        entries.append((f"NPC:{k}", im))
    for k, im in army.items():
        entries.append((f"Army:{k}", im))
    for k, im in monsters.items():
        entries.append((f"Mon:{k}", im))
    for k, im in portraits.items():
        entries.append((f"Port:{k}", im))
    for k, flist in vfx.items():
        entries.append((f"VFX:{k}", flist[min(2, len(flist) - 1)]))

    cols = 6
    cw, ch = 180, 148
    rows = (len(entries) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cw, rows * ch), (20, 18, 28, 255))
    d = ImageDraw.Draw(sheet)
    font = ImageFont.load_default()
    for idx, (lbl, im) in enumerate(entries):
        cx = (idx % cols) * cw
        cy = (idx // cols) * ch
        d.rectangle((cx + 3, cy + 3, cx + cw - 4, cy + ch - 4), fill=(30, 27, 40, 255), outline=(146, 104, 40, 255))
        box = 104
        scale_w = min(box, max(48, im.width * 2))
        scale_h = int(im.height * (scale_w / float(im.width)))
        if scale_h > box:
            scale_h = box
            scale_w = int(im.width * (scale_h / float(im.height)))
        scaled = im.resize((scale_w, scale_h), Image.Resampling.NEAREST)
        sheet.paste(scaled, (cx + (cw - scale_w) // 2, cy + 8 + (box - scale_h) // 2), scaled)
        d.text((cx + 10, cy + 122), lbl[:22], fill=(244, 224, 184, 255), font=font)
    SHOWCASE_PATH.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(SHOWCASE_PATH, "PNG")
    sheet.save(CONTACT_PATH, "PNG")
    print(f"Generated {len(entries)} upgraded chibi/VFX showcases -> {SHOWCASE_PATH}")


def main() -> None:
    tiles = generate_tiles()
    hero = generate_hero_assets()
    army = generate_army()
    npcs, portraits = generate_npcs_and_portraits()
    monsters = generate_monsters()
    generate_items()
    vfx = generate_vfx()
    build_showcase(hero, npcs, army, monsters, portraits, vfx)
    print(f"Done! Tiles={len(tiles)}, HeroParts={len(hero)}, Army={len(army)}, NPCs={len(npcs)}, Monsters={len(monsters)}, VFX={len(vfx)}")


if __name__ == "__main__":
    main()
