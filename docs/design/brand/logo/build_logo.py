"""Builds the موزون logo: the ن is a golden bowl that serves the word.

Lettering is Aref Ruqaa Bold (OFL licence, free for logos), turned into
shapes so the SVGs need no font installed.
Needs `pip install fonttools uharfbuzz`. Run: python build_logo.py
"""
from pathlib import Path

import uharfbuzz as hb
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

HERE = Path(__file__).parent
FONT = str(HERE / "ArefRuqaa-Bold.ttf")

# ---- knobs ---------------------------------------------------------------
WORD_WIDTH = 652    # size of موزو inside the bowl
WORD_Y = 28         # lower = word sits higher
WORD_X = -16        # lower = word sits further left
FOOD_SIZE = 134     # size of the salmon + wheat + leaves
FOOD_Y = -240       # lower = food floats higher
FOOD_X = -16        # lower = food sits further left
ICON_FOOD_SIZE = 188  # food size in the app icon (no word)
ICON_FOOD_Y = -70     # lower = food sits higher in the icon's bowl
SHINE = 0.6         # glaze line on the bowl, 0 = off
GOLD = ("#FBEBB5", "#D9A84E", "#F6DC93", "#B9822F", "#E9C574")
GOLD_ON_CREAM = ("#D9AC52", "#A9741F", "#D2A247", "#8C5C14", "#BB892F")
# name: (centre of background, edge of background, word colour, bowl gold)
MOODS = {
    "emerald": ("#1B4A39", "#071C15", "#F8EFD9", GOLD),
    "pomegranate": ("#702231", "#24060C", "#FBEFE0", GOLD),
    "midnight": ("#272B2A", "#090A0A", "#F4EEE0", GOLD),
    "cream": ("#FDF9EF", "#EFE3C8", "#0F3B2C", GOLD_ON_CREAM),
}

# The bowl of the ن, drawn like a reed-pen stroke: cut head, sharp tail.
BOWL = ("M432 -128C505 -40 510 130 380 252C260 362 90 392 -60 388C-305 380 -500 250 -500 45"
        "C-500 -62 -462 -140 -398 -196C-428 -125 -438 -58 -428 8C-410 165 -232 266 -15 266"
        "C205 266 385 172 402 42C408 -8 388 -48 346 -78Z")
SHINE_LINE = ("M-452 70C-418 214 -250 301 -40 303C150 305 310 242 392 138"
              "C308 232 150 293 -40 291C-250 289 -412 204 -452 70Z")


# ---- lettering -----------------------------------------------------------
def contours(text="موزون"):
    """Shape the word; return [(letter_index, path, bounds)] per contour."""
    font = TTFont(FONT)
    glyphs, order = font.getGlyphSet(), font.getGlyphOrder()
    buf = hb.Buffer()
    buf.add_str(text)
    buf.guess_segment_properties()
    hb.shape(hb.Font(hb.Face(hb.Blob.from_file_path(FONT))), buf)
    k, x, out = 1000 / font["head"].unitsPerEm, 0, []
    for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
        raw, placed = DecomposingRecordingPen(glyphs), DecomposingRecordingPen(glyphs)
        glyphs[order[info.codepoint]].draw(raw)
        raw.replay(TransformPen(placed, (k, 0, 0, -k, (x + pos.x_offset) * k, -pos.y_offset * k)))
        part = []
        for op, args in placed.value:
            part.append((op, args))
            if op in ("closePath", "endPath"):
                svg_pen, bounds = SVGPathPen(None), BoundsPen(None)
                for o, a in part:
                    getattr(svg_pen, o)(*a)
                    getattr(bounds, o)(*a)
                out.append((info.cluster, svg_pen.getCommands(), bounds.bounds))
                part = []
        x += pos.x_advance
    return out


def bbox(cs):
    return (min(c[2][0] for c in cs), min(c[2][1] for c in cs),
            max(c[2][2] for c in cs), max(c[2][3] for c in cs))


# ---- the food (the dot of the ن) -----------------------------------------
def leaf(x, y, length, angle, flat=None):
    L, w = length, length * .36
    body = (f"M0 0C{L*.18} {-w} {L*.68} {-w*1.05} {L} {-L*.04}"
            f"C{L*.72} {w*.86} {L*.26} {w*.9} 0 0Z")
    rib = f"M{L*.08} 0Q{L*.45} {-L*.055} {L*.86} {-L*.045}"
    line = "" if flat else (f'<path fill="none" stroke="#E7F6C4" stroke-width="{L*.022}" '
                            f'stroke-linecap="round" opacity=".85" d="{rib}"/>')
    return (f'<g transform="translate({x} {y}) rotate({angle})">'
            f'<path fill="{flat or "url(#leaf)"}" d="{body}"/>{line}</g>')


def wheat(x, y, length, angle, flat=None):
    L, fill = length, flat or "url(#wheat)"
    grain = (f"M0 0C{L*.05} {-L*.09} {L*.17} {-L*.09} {L*.26} 0"
             f"C{L*.17} {L*.065} {L*.05} {L*.06} 0 0Z")
    parts = [f'<g transform="translate({x} {y}) rotate({angle})" fill="{fill}">',
             f'<rect x="0" y="{-L*.018}" width="{L*.8}" height="{L*.036}"/>']
    for t in (.28, .46, .64):
        for side in (-1, 1):
            parts.append(f'<path transform="translate({L*t} 0) rotate({side*34})" d="{grain}"/>')
    parts.append(f'<path transform="translate({L*.77} 0)" d="{grain}"/></g>')
    return "".join(parts)


def salmon(x, y, r, angle, uid, flat=None):
    """A thick fillet slice: the chevron fat lines are what say salmon."""
    shape = (f"M{-r*1.14} {r*.06}C{-r*1.1} {-r*.3} {-r*.7} {-r*.6} {-r*.2} {-r*.66}"
             f"C{r*.4} {-r*.73} {r*.98} {-r*.6} {r*1.13} {-r*.24}"
             f"C{r*1.24} {r*.1} {r*.9} {r*.4} {r*.34} {r*.5}"
             f"C{-r*.3} {r*.61} {-r*1.0} {r*.52} {-r*1.14} {r*.06}Z")
    stripes = "".join(
        f'<path d="M{r*(o-.16)} {-r}Q{r*(o+.02)} {-r*.42} {r*(o+.27)} {-r*.1}'
        f'Q{r*(o+.33)} {-r*.02} {r*(o+.25)} {r*.07}Q{r*(o-.02)} {r*.38} {r*(o-.2)} {r}"/>'
        for o in (-.86, -.4, .06, .52))
    start = f'<g transform="translate({x} {y}) rotate({angle})">'
    if flat:  # one ink: the stripes become real holes
        return (f'{start}<mask id="{uid}"><path fill="#fff" d="{shape}"/>'
                f'<g fill="none" stroke="#000" stroke-width="{r*.11}">{stripes}</g></mask>'
                f'<path fill="{flat}" mask="url(#{uid})" d="{shape}"/></g>')
    return (f'{start}<clipPath id="{uid}"><path d="{shape}"/></clipPath>'
            f'<path fill="#B8321F" transform="translate(0 {r*.17})" d="{shape}"/>'
            f'<path fill="url(#salmon)" d="{shape}"/>'
            f'<g clip-path="url(#{uid})" fill="none" stroke="#FFE1CF" stroke-width="{r*.085}" '
            f'stroke-linejoin="round" opacity=".95">{stripes}</g></g>')


def food(uid, flat=None, size=FOOD_SIZE, y=FOOD_Y):
    """Salmon = protein, wheat = carb, leaves = fibre."""
    s = size
    ear = wheat(s*.2, y + s*.1, s*1.72, -36, flat)
    low = leaf(-s*.18, y + s*.14, s*1.5, 208, flat)
    high = leaf(-s*.12, y - s*.1, s*1.18, 250, flat)
    fish = salmon(0, y + s*.16, s*.76, -10, uid, flat)
    if flat:  # one ink: cut a thin gap around whatever sits on top
        edge = lambda part: part.replace(f'fill="{flat}"', 'fill="#000" stroke="#000" stroke-width="16"')
        gap_fish = edge(salmon(0, y + s*.16, s*.76, -10, uid + "g", flat)).replace(f' mask="url(#{uid}g)"', "")
        gap_high = edge(leaf(-s*.12, y - s*.1, s*1.18, 250, flat))

        def cut(part, name, holes):
            return (f'<mask id="{uid}{name}" maskUnits="userSpaceOnUse" x="-700" y="-700" width="1400" height="1400">'
                    f'<rect x="-700" y="-700" width="1400" height="1400" fill="#fff"/>{holes}</mask>'
                    f'<g mask="url(#{uid}{name})">{part}</g>')

        ear = cut(ear, "e", gap_fish)
        low = cut(low, "l", gap_fish + gap_high)
        high = cut(high, "h", gap_fish)
    return ear + low + high + fish


# ---- assembly ------------------------------------------------------------
def defs(gold):
    gid = "gold" if gold is GOLD else "goldc"
    stops = "".join(f'<stop offset="{o}" stop-color="{c}"/>'
                    for o, c in zip((0, .32, .55, .8, 1), gold))
    ramp = lambda i, a, b: (f'<linearGradient id="{i}" x1="0" y1="0" x2="0" y2="1">'
                            f'<stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/>'
                            f'</linearGradient>')
    return gid, (f'<linearGradient id="{gid}" x1="0" y1="0" x2="1" y2="1">{stops}</linearGradient>'
                 + ramp("salmon", "#FF9E6B", "#E4482B") + ramp("leaf", "#B8E06A", "#3C8A45")
                 + ramp("wheat", "#FFE59A", "#D99524"))


def bowl(fill, flat):
    shine = "" if flat or not SHINE else (
        f'<path fill="#FFF8DE" opacity="{SHINE}" d="{SHINE_LINE}"/>')
    return f'<path fill="{fill}" d="{BOWL}"/>{shine}'


def word(ink):
    cs = [c for c in contours() if c[0] != 4]  # every letter except the ن
    x0, y0, x1, y1 = bbox(cs)
    k = WORD_WIDTH / (x1 - x0)
    tx, ty = -(x0 + x1) / 2 * k + WORD_X, WORD_Y - (y0 + y1) / 2 * k
    return (f'<path transform="translate({tx:.1f} {ty:.1f}) scale({k:.4f})" fill="{ink}" '
            f'd="{"".join(c[1] for c in cs)}"/>')


def svg(view, definitions, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}" role="img" '
            f'aria-label="موزون"><defs>{definitions}</defs>{body}</svg>\n')


def build(mood, with_word=True, ground=True, flat=None):
    inner, outer, ink, gold = MOODS[mood]
    gid, d = defs(gold)
    side, top = (1180, -600) if with_word else (1130, -525)
    view = f"{-side/2} {top} {side} {side}"
    body = ""
    if ground and not flat:
        d += (f'<radialGradient id="bg-{mood}" cx=".5" cy=".45" r=".72">'
              f'<stop offset="0" stop-color="{inner}"/><stop offset="1" stop-color="{outer}"/>'
              f'</radialGradient>')
        body = f'<rect x="{-side/2}" y="{top}" width="{side}" height="{side}" fill="url(#bg-{mood})"/>'
    uid = f"cut-{mood}-{int(with_word)}-{(flat or 'c').strip('#')}"
    body += bowl(flat or f"url(#{gid})", flat)
    if with_word:
        body += word(flat or ink) + f'<g transform="translate({FOOD_X} 0)">{food(uid, flat)}</g>'
    else:
        body += food(uid, flat, ICON_FOOD_SIZE, ICON_FOOD_Y)
    return svg(view, d, body)


def icon(side, ground=True):
    """The mark centred on a square canvas; bigger side = more breathing room."""
    art = build("emerald", with_word=False, ground=False)
    inside = art[art.index(">") + 1:art.rindex("</svg>")]
    x, y = -side / 2, 40 - side / 2
    back = ""
    if ground:
        inner, outer = MOODS["emerald"][:2]
        back = (f'<radialGradient id="icon-bg" cx=".5" cy=".45" r=".72"><stop offset="0" stop-color="{inner}"/>'
                f'<stop offset="1" stop-color="{outer}"/></radialGradient>'
                f'<rect x="{x}" y="{y}" width="{side}" height="{side}" fill="url(#icon-bg)"/>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{x} {y} {side} {side}">'
            f'{back}{inside}</svg>')


def build_wide(mood, flat=None):
    """Long shop sign: موزو followed by the bowl-and-food ن."""
    ink, gold = MOODS[mood][2], MOODS[mood][3]
    gid, d = defs(gold)
    cs = [c for c in contours() if c[0] != 4]
    x0, y0, x1, y1 = bbox(cs)
    k = WORD_WIDTH / (x1 - x0)
    left, right = WORD_X - WORD_WIDTH / 2, WORD_X + WORD_WIDTH / 2
    bottom = WORD_Y + (y1 - y0) * k / 2
    size = .56
    mx, my = left - 40 - 505 * size, bottom - 388 * size + 22
    noon = bowl(flat or f"url(#{gid})", flat) + food(f"wide-{mood}", flat, ICON_FOOD_SIZE, ICON_FOOD_Y)
    body = word(flat or ink) + f'<g transform="translate({mx:.1f} {my:.1f}) scale({size})">{noon}</g>'
    vx = mx - 500 * size - 50
    vy = min(my - 320 * size, WORD_Y - (y1 - y0) * k / 2) - 40
    return svg(f"{vx:.0f} {vy:.0f} {right + 60 - vx:.0f} {bottom + 70 - vy:.0f}", d, body)


def main():
    files = {f"logo-{m}.svg": build(m) for m in MOODS}
    files["logo-transparent-for-dark.svg"] = build("emerald", ground=False)
    files["logo-transparent-for-light.svg"] = build("cream", ground=False)
    files["logo-one-colour.svg"] = build("cream", flat="#111312")
    files["mark-emerald.svg"] = build("emerald", with_word=False)
    files["mark-one-colour.svg"] = build("cream", with_word=False, flat="#111312")
    files["wide-for-dark.svg"] = build_wide("emerald")
    files["wide-for-light.svg"] = build_wide("cream")
    for name, text in files.items():
        (HERE / name).write_text(text, encoding="utf-8")
    print(f"wrote {len(files)} files")


if __name__ == "__main__":
    main()
