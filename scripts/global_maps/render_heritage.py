"""東欧・バルカン半島の「世界遺産巡り」古地図を描く（Natural Earth の国境・海岸・河川・湖のデータを使う）。

    python3 render_heritage.py [easterneurope balkans ...]

都市の古地図（render_world.py）と違って、国をまたぐ広域の古地図なので、道路や建物ではなく
国境・海岸・河川・湖から、羊皮紙に彩色した18世紀の地図帳のような様式で描く。
チェックポイントの座標は catalog/historic_sites.json から読む（地図の範囲は catalog/old_maps.json）。

必要なデータ（初回に data/ へ自動で取得する）:
  https://github.com/nvkelso/natural-earth-vector の geojson/ne_50m_{admin_0_countries,rivers_lake_centerlines,lakes}.geojson
出力: web/public/old-maps/old_map_<name>.jpg と Komap/Resources/Assets.xcassets/OldMap_<Name>.imageset/old_map_<name>.jpg
"""
import json
import math
import os
import random
import sys
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
DATA = os.path.join(HERE, "data")
NE = "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/"
FILES = ["ne_50m_admin_0_countries", "ne_50m_rivers_lake_centerlines", "ne_50m_lakes"]

WIDTH = 2400  # 出力の幅(px)
SS = 2        # 描画は2倍で行って縮小する（ジャギー対策）
BAND = 34     # 外枠の幅(px、出力基準)

FONT_SERIF = "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf"
FONT_SERIF_B = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"
FONT_ITALIC = "/usr/share/fonts/truetype/liberation/LiberationSerif-Italic.ttf"
FONT_JP = ["/System/Library/Fonts/ヒラギノ明朝 ProN.ttc", "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"]


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


INK = rgb("3a2a1a")
PAPER = (238, 224, 190)
SEA = (176, 196, 190)
SEA_LINE = rgb("5a7a78")
LAND_OTHER = (232, 218, 184)
RED = rgb("a8322a")

MAPS = {
    "easterneurope": dict(
        id="easterneurope-heritage", asset="OldMap_EasternEurope", file="old_map_eastern_europe.jpg",
        target=["Czechia", "Poland", "Slovakia"],
        tints={"Czechia": rgb("d9b8a8"), "Poland": rgb("e6cf8e"), "Slovakia": rgb("b9cfa6")},
        countries={"Czechia": "ČESKO", "Poland": "POLSKA", "Slovakia": "SLOVENSKO", "Germany": "DEUTSCHLAND",
                   "Austria": "ÖSTERREICH", "Hungary": "MAGYARORSZÁG", "Ukraine": "УКРАЇНА", "Belarus": "БЕЛАРУСЬ",
                   "Lithuania": "LIETUVA", "Russia": "KALININGRAD", "Denmark": "DANMARK", "Sweden": "SVERIGE"},
        title=["POLONIA · BOHEMIA · SLOVENSKO", "Tabula Hereditatis Mundi", "東欧3ヶ国 10の世界遺産めぐり", "KOMAP · EUROPE"],
        labels={"prague": "Praha", "cesky-krumlov": "Český Krumlov", "kutna-hora": "Kutná Hora", "telc": "Telč",
                "warsaw": "Warszawa", "krakow": "Kraków", "malbork": "Malbork", "spis": "Spišský hrad",
                "banska-stiavnica": "Banská Štiavnica", "vlkolinec": "Vlkolínec"},
        bar=(200, "200 km"), cart="tl",
    ),
    "balkans": dict(
        id="balkans-heritage", asset="OldMap_Balkans", file="old_map_balkans.jpg",
        target=["Slovenia", "Croatia", "Bosnia and Herz.", "Serbia", "Montenegro", "Kosovo", "Albania",
                "North Macedonia", "Bulgaria"],
        tints={"Slovenia": rgb("c9d6a6"), "Croatia": rgb("e6c9a0"), "Bosnia and Herz.": rgb("c4c9dc"),
               "Serbia": rgb("e3b9a8"), "Montenegro": rgb("e0d08c"), "Kosovo": rgb("cfb6d2"),
               "Albania": rgb("b9d4c4"), "North Macedonia": rgb("e6c28e"), "Bulgaria": rgb("c9dba8")},
        countries={"Slovenia": "SLOVENIJA", "Croatia": "HRVATSKA", "Bosnia and Herz.": "BOSNA I HERCEGOVINA",
                   "Serbia": "SRBIJA", "Montenegro": "CRNA GORA", "Kosovo": "KOSOVË", "Albania": "SHQIPËRIA",
                   "North Macedonia": "MAKEDONIJA", "Bulgaria": "БЪЛГАРИЯ", "Romania": "ROMÂNIA",
                   "Greece": "ELLÁS", "Italy": "ITALIA", "Hungary": "MAGYARORSZÁG", "Turkey": "TÜRKIYE",
                   "Austria": "ÖSTERREICH"},
        title=["BALCANI", "Peninsula Balcanica · Patrimonium Mundi", "バルカン半島 世界遺産めぐり", "KOMAP · EUROPE"],
        labels={"skocjan": "Škocjan", "plitvice": "Plitvice", "split": "Split", "trogir": "Trogir", "sibenik": "Šibenik",
                "dubrovnik": "Dubrovnik", "mostar": "Mostar", "visegrad": "Višegrad", "studenica": "Studenica",
                "stari-ras": "Stari Ras", "gamzigrad": "Gamzigrad", "kotor": "Kotor", "durmitor": "Durmitor",
                "decani": "Dečani", "ohrid": "Ohrid", "berat": "Berat", "gjirokaster": "Gjirokastër",
                "butrint": "Butrint", "rila": "Rila", "boyana": "Boyana", "kazanlak": "Kazanlak",
                "nessebar": "Nesebăr"},
        bar=(100, "100 km"), cart="bl",
        label_pos={"Croatia": (16.0, 45.45), "Bosnia and Herz.": (17.7, 44.25), "Serbia": (20.9, 44.4),
                   "Montenegro": (19.35, 42.9), "Kosovo": (21.05, 42.6), "Albania": (19.95, 41.85),
                   "North Macedonia": (21.7, 41.6), "Bulgaria": (25.0, 43.45), "Slovenia": (14.8, 45.9)},
        small=["Bosnia and Herz.", "Montenegro", "Kosovo", "Albania", "North Macedonia", "Slovenia"],
    ),
    "ottoman": dict(
        id="ottoman-conquest", asset="OldMap_Ottoman", file="old_map_ottoman.jpg",
        target=["Turkey", "Bulgaria", "Serbia", "Kosovo", "North Macedonia", "Greece", "Albania", "Bosnia and Herz.",
                "Montenegro", "Hungary", "Austria"],
        tints={"Turkey": rgb("b7cf9a"), "Bulgaria": rgb("b7cf9a"), "Serbia": rgb("b7cf9a"), "Kosovo": rgb("b7cf9a"),
               "North Macedonia": rgb("b7cf9a"), "Greece": rgb("b7cf9a"), "Albania": rgb("b7cf9a"),
               "Bosnia and Herz.": rgb("b7cf9a"), "Montenegro": rgb("b7cf9a"), "Hungary": rgb("e6c28e"),
               "Austria": rgb("e6cf8e"), "Croatia": rgb("e6cf8e"), "Romania": rgb("c8d6b0"), "Slovakia": rgb("e6cf8e"),
               "Moldova": rgb("c8d6b0"), "Slovenia": rgb("e6cf8e")},
        countries={"Bulgaria": "BULGARIA", "Serbia": "SERBIA", "Hungary": "HUNGARIA",
                   "Austria": "AUSTRIA", "Romania": "WALACHIA", "Greece": "RUMELI", "Albania": "ARNAVUTLUK",
                   "Croatia": "CROATIA", "Bosnia and Herz.": "BOSNA", "Italy": "ITALIA", "Slovakia": "SLOVAKIA",
                   "Ukraine": "POLONIA", "Moldova": "MOLDAVIA"},
        label_pos={"Turkey": (31.0, 40.2), "Romania": (25.0, 45.0), "Greece": (22.2, 39.9), "Bulgaria": (24.9, 42.55),
                   "Hungary": (19.3, 47.3), "Serbia": (20.6, 44.0)},
        small=["Albania", "Bosnia and Herz.", "Croatia", "Slovakia", "Moldova", "Serbia", "Bulgaria"],
        title=["IMPERIUM OTTOMANICUM", "Expansio in Europam · 1361 — 1541", "オスマン帝国の征服をたどる10か所", "KOMAP · EUROPE"],
        labels={"edirne": "Edirne 1361", "sofia": "Sofia 1382", "kosovo-polje": "Kosovo Polje 1389",
                "nicopolis": "Nikopol 1396", "varna": "Varna 1444", "istanbul": "Konstantiniyye 1453",
                "belgrade": "Belgrad 1521", "mohacs": "Mohács 1526", "vienna": "Wien 1529", "buda": "Buda 1541"},
        bar=(200, "200 km"), cart="bl",
    ),
}


def load(name):
    os.makedirs(DATA, exist_ok=True)
    path = os.path.join(DATA, name + ".geojson")
    if not os.path.exists(path):
        urllib.request.urlretrieve(NE + name + ".geojson", path)
    with open(path, encoding="utf8") as f:
        return json.load(f)["features"]


def font(path, size, index=0):
    for p in (path if isinstance(path, list) else [path]):
        if os.path.exists(p):
            return ImageFont.truetype(p, int(size), index=index)
    return ImageFont.load_default()


class Proj:
    """Webメルカトル（MapKit・Google Mapsの地図に重ねても位置がずれない）。"""

    def __init__(self, bounds, w, h):
        (s, w0, n, e) = bounds
        self.w, self.h = w, h
        self.x0, self.x1 = w0, e
        self.y0, self.y1 = self.my(n), self.my(s)

    @staticmethod
    def my(lat):
        return math.log(math.tan(math.pi / 4 + math.radians(lat) / 2))

    def __call__(self, lon, lat):
        x = (lon - self.x0) / (self.x1 - self.x0) * self.w
        y = (self.my(lat) - self.y0) / (self.y1 - self.y0) * self.h
        return (x, y)


def rings(geom):
    if geom["type"] == "Polygon":
        yield geom["coordinates"]
    elif geom["type"] == "MultiPolygon":
        yield from geom["coordinates"]


def lines(geom):
    if geom["type"] == "LineString":
        yield geom["coordinates"]
    elif geom["type"] == "MultiLineString":
        yield from geom["coordinates"]


def paper_texture(w, h, rng):
    noise = rng.normal(0, 1, (h // 8 + 1, w // 8 + 1))
    big = Image.fromarray(((noise * 12) + 128).clip(0, 255).astype("uint8")).resize((w, h), Image.BICUBIC)
    fine = rng.normal(0, 5, (h, w))
    arr = (np.asarray(big, dtype="float32") - 128) * 0.8 + fine
    base = np.zeros((h, w, 3), dtype="float32") + np.array(PAPER, dtype="float32")
    # 周辺を少し焼けた色にする
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
    vig = np.clip((d - 0.75) / 0.5, 0, 1)[..., None] * np.array([-34, -48, -66], dtype="float32")
    return Image.fromarray((base + arr[..., None] + vig).clip(0, 255).astype("uint8"))


def draw_map(key):
    cfg = MAPS[key]
    old = json.load(open(os.path.join(ROOT, "catalog/old_maps.json"), encoding="utf8"))
    meta = next(m for m in old["maps"] if m["id"] == cfg["id"])
    south, west = meta["southWest"]
    north, east = meta["northEast"]
    sites = [s for s in json.load(open(os.path.join(ROOT, "catalog/historic_sites.json"), encoding="utf8"))["sites"]
             if s["overlayMapID"] == cfg["id"]]
    proj_probe = Proj((south, west, north, east), 1, 1)
    h_out = round(WIDTH * abs(proj_probe.y1 - proj_probe.y0) / math.radians(east - west))
    W, H = WIDTH * SS, h_out * SS
    proj = Proj((south, west, north, east), W, H)
    rng = np.random.default_rng(7)
    random.seed(7)

    img = Image.new("RGB", (W, H), SEA)
    d = ImageDraw.Draw(img)
    countries = load(FILES[0])
    # 海は薄い波線の模様でうめる
    for _ in range(int(W * H / 90000)):
        x, y = random.randint(0, W), random.randint(0, H)
        r = random.randint(14, 30) * SS
        d.arc([x, y, x + r * 2, y + r], 200, 340, fill=(158, 182, 178), width=2 * SS)

    # 国の塗り
    for f in countries:
        name = f["properties"]["NAME"]
        tint = cfg["tints"].get(name, LAND_OTHER)
        for poly in rings(f["geometry"]):
            pts = [proj(*p[:2]) for p in poly[0]]
            d.polygon(pts, fill=tint)
            for hole in poly[1:]:
                d.polygon([proj(*p[:2]) for p in hole], fill=SEA)
    # 湖
    for f in load(FILES[2]):
        for poly in rings(f["geometry"]):
            d.polygon([proj(*p[:2]) for p in poly[0]], fill=SEA, outline=SEA_LINE)
    # 河川
    for f in load(FILES[1]):
        wd = max(2, 5 - int(f["properties"].get("scalerank", 5)) // 3) * SS
        for line in lines(f["geometry"]):
            d.line([proj(*p[:2]) for p in line], fill=SEA_LINE, width=wd, joint="curve")

    # 国境と海岸: 目的の国は太く二重線に、そのほかは細く
    for f in countries:
        name = f["properties"]["NAME"]
        main = name in cfg["target"]
        for poly in rings(f["geometry"]):
            pts = [proj(*p[:2]) for p in poly[0]]
            d.line(pts + pts[:1], fill=INK if main else (140, 118, 88), width=(4 if main else 2) * SS, joint="curve")
    # 海岸線の外側を青い縁でぼかす（版画の水彩ぼかし風）
    mask = Image.new("L", (W, H), 0)
    md = ImageDraw.Draw(mask)
    for f in countries:
        for poly in rings(f["geometry"]):
            md.polygon([proj(*p[:2]) for p in poly[0]], fill=255)
    halo = mask.filter(ImageFilter.MaxFilter(15 * SS // 2 * 2 + 1)).filter(ImageFilter.GaussianBlur(10 * SS))
    halo_edge = ImageChops_subtract(halo, mask)
    img.paste(Image.new("RGB", (W, H), (150, 178, 176)), (0, 0), halo_edge.point(lambda v: int(v * 0.6)))
    d = ImageDraw.Draw(img)

    # 国名（字間を広げて地図帳風に）
    for f in countries:
        name = f["properties"]["NAME"]
        label = cfg["countries"].get(name)
        if not label:
            continue
        main = name in cfg["target"]
        lon, lat = cfg.get("label_pos", {}).get(name) or representative(f)
        if not (west < lon < east and south < lat < north):
            continue
        small = name in cfg.get("small", [])
        spaced = " ".join(label) if main and not small else label
        fnt = font(FONT_SERIF_B if main else FONT_ITALIC, (24 if small else 34 if main else 40) * SS)
        cx, cy = proj(lon, lat)
        tw = d.textlength(spaced, font=fnt)
        d.text((cx - tw / 2, cy - 18 * SS), spaced, font=fnt, fill=rgb("6a1f1a") if main else (130, 108, 80))

    # 方位記号・縮尺・題名・チェックポイント
    pins(img, d, proj, sites, cfg, (south, west, north, east))
    compass(d, W - 300 * SS, 300 * SS, 150 * SS)
    scale_bar(d, proj, cfg, south, west, east, W, H)
    cartouche(img, d, cfg, W, H)
    frame(d, W, H)

    out = img.resize((WIDTH, h_out), Image.LANCZOS)
    out = out.filter(ImageFilter.UnsharpMask(radius=1.2, percent=60))
    # 紙のきめ（出力側で重ねる）
    tex = paper_texture(WIDTH, h_out, rng)
    out = Image.blend(out, Image.fromarray(
        (np.asarray(out, dtype="float32") * 0.88 + np.asarray(tex, dtype="float32") * 0.12).clip(0, 255).astype("uint8")), 1.0)
    return out, cfg


def ImageChops_subtract(a, b):
    from PIL import ImageChops
    return ImageChops.subtract(a, b)


def representative(feature):
    """国名を置く位置（最大のポリゴンの重心。MultiPolygonの最大部分）。"""
    best, area = None, -1
    for poly in rings(feature["geometry"]):
        ring = poly[0]
        xs = [p[0] for p in ring]
        ys = [p[1] for p in ring]
        a = (max(xs) - min(xs)) * (max(ys) - min(ys))
        if a > area:
            area, best = a, ring
    xs = [p[0] for p in best]
    ys = [p[1] for p in best]
    return ((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2)


def pins(img, d, proj, sites, cfg, bounds):
    fnt = font(FONT_SERIF_B, 27 * SS)
    placed = []
    for s in sites:
        px, py = proj(s["lng"], s["lat"])
        placed.append((px - 16 * SS, py - 16 * SS, px + 16 * SS, py + 16 * SS))
    for i, s in enumerate(sites):
        slug = s["id"].split("-", 1)[1]
        text = cfg["labels"].get(slug, s["name"])
        x, y = proj(s["lng"], s["lat"])
        r = 13 * SS
        tw = d.textlength(text, font=fnt)
        th = 30 * SS
        gap = r + 6 * SS
        cands = [(gap, -th - 2), (gap, -th / 2), (-gap - tw, -th / 2), (-gap - tw, -th - 2), (gap, 4 * SS),
                 (-gap - tw, 4 * SS), (-tw / 2, -th - gap), (-tw / 2, gap)]
        choice = cands[0]
        for dx, dy in cands:
            box = (x + dx - 4 * SS, y + dy - 2 * SS, x + dx + tw + 4 * SS, y + dy + th + 2 * SS)
            if not any(overlap(box, p) for p in placed) and box[0] > 40 * SS and box[2] < img.width - 40 * SS \
                    and box[1] > 40 * SS and box[3] < img.height - 40 * SS:
                choice = (dx, dy)
                break
        dx, dy = choice
        placed.append((x + dx - 4 * SS, y + dy - 2 * SS, x + dx + tw + 4 * SS, y + dy + th + 2 * SS))
        # 文字の周りに紙色の縁取りを付けて読みやすくする
        for ox in (-2, 0, 2):
            for oy in (-2, 0, 2):
                d.text((x + dx + ox * SS, y + dy + oy * SS), text, font=fnt, fill=(246, 236, 208))
        d.text((x + dx, y + dy), text, font=fnt, fill=INK)
        d.ellipse([x - r, y - r, x + r, y + r], fill=RED, outline=INK, width=3 * SS)
        d.ellipse([x - r / 3, y - r / 3, x + r / 3, y + r / 3], fill=(246, 226, 180))


def overlap(a, b):
    return not (a[2] < b[0] or b[2] < a[0] or a[3] < b[1] or b[3] < a[1])


def compass(d, cx, cy, r):
    for k in range(16):
        a = math.radians(k * 22.5 - 90)
        L = r if k % 4 == 0 else (r * 0.62 if k % 2 == 0 else r * 0.42)
        w = 0.17 if k % 4 == 0 else 0.1
        p0 = (cx + math.cos(a + w) * r * 0.16, cy + math.sin(a + w) * r * 0.16)
        p1 = (cx + math.cos(a - w) * r * 0.16, cy + math.sin(a - w) * r * 0.16)
        tip = (cx + math.cos(a) * L, cy + math.sin(a) * L)
        d.polygon([p0, tip, p1], fill=INK if k % 4 == 0 else (120, 96, 70), outline=INK)
    d.ellipse([cx - r * 1.05, cy - r * 1.05, cx + r * 1.05, cy + r * 1.05], outline=INK, width=3 * SS)
    d.ellipse([cx - r * 0.12, cy - r * 0.12, cx + r * 0.12, cy + r * 0.12], fill=RED, outline=INK, width=2 * SS)
    f = font(FONT_SERIF_B, 34 * SS)
    for t, (ox, oy) in {"N": (0, -1.28), "S": (0, 1.28), "E": (1.3, 0), "W": (-1.3, 0)}.items():
        tw = d.textlength(t, font=f)
        d.text((cx + ox * r - tw / 2, cy + oy * r - 20 * SS), t, font=f, fill=INK)


def scale_bar(d, proj, cfg, south, west, east, W, H):
    km, label = cfg["bar"]
    mid = (south + (south + 1)) / 2
    px_per_deg = W / (east - west)
    px = km / (111.32 * math.cos(math.radians(mid))) * px_per_deg
    x, y = (90 * SS if cfg["cart"] == "tl" else W - px - 120 * SS), H - 110 * SS
    d.rectangle([x, y, x + px / 2, y + 14 * SS], fill=INK, outline=INK)
    d.rectangle([x + px / 2, y, x + px, y + 14 * SS], fill=PAPER, outline=INK, width=2 * SS)
    f = font(FONT_ITALIC, 30 * SS)
    d.text((x, y + 20 * SS), "0", font=f, fill=INK)
    d.text((x + px - d.textlength(label, font=f) / 2, y + 20 * SS), label, font=f, fill=INK)


def cartouche(img, d, cfg, W, H):
    """題名の枠（左上）。"""
    w, h = 880 * SS, 330 * SS
    x, y = 90 * SS, (90 * SS if cfg["cart"] == "tl" else H - h - 90 * SS)
    d.rectangle([x, y, x + w, y + h], fill=(244, 232, 200), outline=INK, width=5 * SS)
    d.rectangle([x + 14 * SS, y + 14 * SS, x + w - 14 * SS, y + h - 14 * SS], outline=INK, width=2 * SS)
    t = cfg["title"]
    big = font(FONT_SERIF_B, 56 * SS if len(t[0]) < 20 else 42 * SS)
    sub = font(FONT_ITALIC, 36 * SS)
    jp = font(FONT_JP, 44 * SS)
    small = font(FONT_SERIF, 24 * SS)
    cx = x + w / 2
    for text, fnt, dy, col in [(t[0], big, 52, rgb("6a1f1a")), (t[1], sub, 140, INK), (t[2], jp, 200, INK), (t[3], small, 268, (110, 88, 62))]:
        tw = d.textlength(text if fnt is not small else " ".join(text), font=fnt)
        d.text((cx - tw / 2, y + dy * SS), text if fnt is not small else " ".join(text), font=fnt, fill=col)


def frame(d, W, H):
    b = BAND * SS
    d.rectangle([0, 0, W - 1, H - 1], outline=rgb("5a3e22"), width=b)
    d.rectangle([b, b, W - 1 - b, H - 1 - b], outline=INK, width=3 * SS)
    # 外枠を白黒の方眼で飾る
    step = 70 * SS
    for i in range(0, W, step):
        if (i // step) % 2 == 0:
            d.rectangle([i, 0, min(i + step, W), b // 2], fill=PAPER)
            d.rectangle([i, H - b // 2, min(i + step, W), H], fill=PAPER)
    for j in range(0, H, step):
        if (j // step) % 2 == 0:
            d.rectangle([0, j, b // 2, min(j + step, H)], fill=PAPER)
            d.rectangle([W - b // 2, j, W, min(j + step, H)], fill=PAPER)


def main(names):
    for key in names or MAPS:
        img, cfg = draw_map(key)
        for path in (os.path.join(ROOT, "web/public/old-maps", cfg["file"]),
                     os.path.join(ROOT, "Komap/Resources/Assets.xcassets", cfg["asset"] + ".imageset", cfg["file"])):
            os.makedirs(os.path.dirname(path), exist_ok=True)
            img.save(path, quality=86, optimize=True)
            print(path, img.size, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main(sys.argv[1:])
