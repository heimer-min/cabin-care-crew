"""앱 아이콘 생성 — 하늘색 그라디언트 + 흰 비행기(이륙) + 활주로

실행: python3 tool/make_icons.py [--preview 경로]   (Pillow 필요)

디자인을 코드로 그려서 배경·전경 레이어를 따로 얻는다:
- iOS: 배경+전경 합성(RGB, 알파 없음)
- Android: 적응형(배경/전경/테마 단색) + 레거시 + 알림용 흰 실루엣(ic_stat_crew)
- docs/app-icon-1024.png: 합성 원본(참고용)

좌표계: 아이콘 보이는 영역을 0~1 로 본다. Android 적응형 레이어는 108dp 중
가운데 72dp 가 이 영역이 되도록 inset 18/108 을 준다.
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "android/app/src/main/res"
IOS = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"

SKY_TOP = (120, 205, 245)     # 왼쪽 위: 밝은 하늘색
SKY_BOTTOM = (22, 140, 214)   # 오른쪽 아래: 진한 하늘색
WHITE = (255, 255, 255)

SS = 4  # 슈퍼샘플링 배율 (안티앨리어싱)
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
ANDROID_INSET = 18 / 108


# ───────── 도형 (아이콘 좌표 0~1, 기수는 오른쪽) ─────────

def quad(p0, p1, p2, n=24):
    """2차 베지어 곡선 점들 (p0 포함, p2 포함)"""
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t ** 2 * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t ** 2 * p2[1])
            for t in (i / n for i in range(n + 1))]


def capsule(x0, x1, yc, r, n=12):
    """양 끝이 둥근 막대"""
    pts = [(x0 + r - r * math.sin(math.pi * i / n), yc - r * math.cos(math.pi * i / n)) for i in range(n + 1)]
    pts += [(x1 - r + r * math.sin(math.pi * i / n), yc + r * math.cos(math.pi * i / n)) for i in range(n + 1)]
    return pts


def plane_polygons():
    """옆에서 본 비행기 (기수 +x, 원점 중심, 길이 약 1)"""
    h = 0.085
    body = [(-0.42, -h), (0.36, -h)]
    body += quad((0.36, -h), (0.52, -h), (0.52, 0.0))                # 둥근 기수 위
    body += quad((0.52, 0.0), (0.52, h), (0.36, h))                  # 둥근 기수 아래
    body += [(-0.30, h)]
    body += quad((-0.30, h), (-0.44, h), (-0.50, -0.02))             # 꼬리 원뿔
    body += [(-0.50, -h)]
    fin = [(-0.26, -h + 0.01), (-0.44, -0.34), (-0.54, -0.34), (-0.50, -h + 0.01)]
    wing = [(0.18, 0.02), (-0.12, 0.17), (-0.24, 0.17), (-0.04, 0.02)]       # 주날개: 뒤로 젖혀짐(아래로 처지지 않게)
    stab = [(-0.32, 0.02), (-0.50, 0.12), (-0.56, 0.12), (-0.46, 0.02)]
    return [body, fin, wing, stab]


def rotate(pts, deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return [(x * c - y * s, x * s + y * c) for x, y in pts]


PLANE_ANGLE = -22   # 기수를 들어 이륙 (음수 = 반시계, 화면 좌표)


def shape_polygons():
    """흰색으로 채울 도형들 (아이콘 좌표 0~1): 이륙하는 비행기 + 활주로"""
    cx, cy, k = 0.50, 0.42, 0.62
    polys = [[(cx + k * x, cy + k * y) for x, y in rotate(p, PLANE_ANGLE)] for p in plane_polygons()]
    polys.append(capsule(0.20, 0.80, 0.78, 0.032))                   # 활주로
    return polys


def to_px(u, v, size, inset, place):
    k, dx, dy = place
    u, v = u * k + dx, v * k + dy
    span = 1 - 2 * inset
    return ((inset + u * span) * size, (inset + v * span) * size)


MAIN = (1.0, 0.0, 0.0)               # (배율, x 이동, y 이동)
NOTIFY = (1.22, -0.11, -0.12)        # 알림: 24dp 칸에 꽉 차게


# ───────── 레이어 ─────────

def background(size, inset=0.0):
    img = Image.new("RGB", (size, size))
    px = img.load()
    span = 1 - 2 * inset
    for y in range(size):
        for x in range(size):
            u = (x / size - inset) / span
            v = (y / size - inset) / span
            t = max(0.0, min(1.0, (u + v) / 2))
            px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(SKY_TOP, SKY_BOTTOM))
    return img


def shape_mask(size, inset=0.0, place=MAIN):
    big = size * SS
    m = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(m)
    for poly in shape_polygons():
        d.polygon([to_px(u, v, big, inset, place) for u, v in poly], fill=255)
    return m.resize((size, size), Image.LANCZOS)


def foreground(size, inset=0.0):
    """흰 도형 + 은은한 그림자"""
    shape = shape_mask(size, inset)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow_a = shape.filter(ImageFilter.GaussianBlur(size * 0.012)).point(lambda a: a * 0.22)
    shadow = Image.new("RGBA", (size, size), (10, 60, 110, 0))
    shadow.putalpha(shadow_a)
    off = round(size * 0.012)
    out.alpha_composite(shadow, (off, off))
    layer = Image.new("RGBA", (size, size), (*WHITE, 0))
    layer.putalpha(shape)
    out.alpha_composite(layer)
    return out


def composite(size):
    img = background(size).convert("RGBA")
    img.alpha_composite(foreground(size))
    return img.convert("RGB")


def notify_icon(size):
    icon = Image.new("RGBA", (size, size), (*WHITE, 0))
    icon.putalpha(shape_mask(size, 0.0, NOTIFY))
    return icon


# ───────── 출력 ─────────

def main():
    if "--preview" in sys.argv:
        composite(512).save(sys.argv[sys.argv.index("--preview") + 1])
        return

    master = composite(1024)
    master.save(ROOT / "docs/app-icon-1024.png")

    # iOS
    contents = json.loads((IOS / "Contents.json").read_text())
    for e in contents["images"]:
        px = round(float(e["size"].split("x")[0]) * int(e["scale"].rstrip("x")))
        master.resize((px, px), Image.LANCZOS).save(IOS / e["filename"])

    # Android 적응형 + 레거시
    for name, d in DENSITIES.items():
        folder = RES / f"mipmap-{name}"
        folder.mkdir(exist_ok=True)
        layer = round(108 * d)
        background(layer, ANDROID_INSET).save(folder / "ic_launcher_background.png")
        foreground(layer, ANDROID_INSET).save(folder / "ic_launcher_foreground.png")
        mono = Image.new("RGBA", (layer, layer), (*WHITE, 0))
        mono.putalpha(shape_mask(layer, ANDROID_INSET))
        mono.save(folder / "ic_launcher_monochrome.png")
        master.resize((round(48 * d),) * 2, Image.LANCZOS).save(folder / "ic_launcher.png")

    anydpi = RES / "mipmap-anydpi-v26"
    anydpi.mkdir(exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
        '</adaptive-icon>\n'
    )

    # 알림 small icon
    for name, d in DENSITIES.items():
        folder = RES / f"drawable-{name}"
        folder.mkdir(exist_ok=True)
        notify_icon(round(24 * d)).save(folder / "ic_stat_crew.png")

    print("done")


if __name__ == "__main__":
    main()
