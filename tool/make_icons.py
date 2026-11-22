"""앱 아이콘 생성 — 승무원 앱(하늘색 + 흰 비행기·활주로) / 고객 앱(남색 + 흰 비행기 + 골드 활주로)

실행: python3 tool/make_icons.py [--preview 경로]   (Pillow 필요)

디자인을 코드로 그려서 배경·전경 레이어를 따로 얻는다:
- iOS: 배경+전경 합성(RGB, 알파 없음)
- Android: 적응형(배경/전경/테마 단색) + 레거시 + 승무원 알림용 흰 실루엣(ic_stat_crew)
- docs/app-icon-1024.png (승무원), docs/passenger-icon-1024.png (고객): 합성 원본(참고용)

좌표계: 아이콘 보이는 영역을 0~1 로 본다. Android 적응형 레이어는 108dp 중
가운데 72dp 가 이 영역이 되도록 inset 18/108 을 준다.
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent

SKY_TOP = (120, 205, 245)     # 승무원 앱 왼쪽 위: 밝은 하늘색
SKY_BOTTOM = (22, 140, 214)   # 승무원 앱 오른쪽 아래: 진한 하늘색
NAVY_TOP = (30, 73, 118)      # 고객 앱 왼쪽 위: #1E4976
NAVY_BOTTOM = (16, 43, 72)    # 고객 앱 오른쪽 아래: #102B48
WHITE = (255, 255, 255)
GOLD = (201, 170, 115)        # 브랜드 포인트 골드: #C9AA73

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


def plane_shape_polygons():
    cx, cy, k = 0.50, 0.42, 0.62
    return [[(cx + k * x, cy + k * y) for x, y in rotate(p, PLANE_ANGLE)] for p in plane_polygons()]


def runway_polygon():
    return capsule(0.20, 0.80, 0.78, 0.032)


def shape_polygons():
    """흰색으로 채울 도형들 (아이콘 좌표 0~1): 이륙하는 비행기 + 활주로"""
    return plane_shape_polygons() + [runway_polygon()]


def to_px(u, v, size, inset, place):
    k, dx, dy = place
    u, v = u * k + dx, v * k + dy
    span = 1 - 2 * inset
    return ((inset + u * span) * size, (inset + v * span) * size)


MAIN = (1.0, 0.0, 0.0)               # (배율, x 이동, y 이동)
NOTIFY = (1.22, -0.11, -0.12)        # 알림: 24dp 칸에 꽉 차게


# ───────── 레이어 ─────────

def background(size, inset=0.0, top=SKY_TOP, bottom=SKY_BOTTOM):
    img = Image.new("RGB", (size, size))
    px = img.load()
    span = 1 - 2 * inset
    for y in range(size):
        for x in range(size):
            u = (x / size - inset) / span
            v = (y / size - inset) / span
            t = max(0.0, min(1.0, (u + v) / 2))
            px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(top, bottom))
    return img


def shape_mask(size, inset=0.0, place=MAIN, polys=None):
    big = size * SS
    m = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(m)
    for poly in (shape_polygons() if polys is None else polys):
        d.polygon([to_px(u, v, big, inset, place) for u, v in poly], fill=255)
    return m.resize((size, size), Image.LANCZOS)


def foreground(size, inset=0.0, runway_color=WHITE, shadow_rgb=(10, 60, 110)):
    """비행기(흰색) + 활주로(지정 색) + 은은한 그림자"""
    plane_m = shape_mask(size, inset, MAIN, plane_shape_polygons())
    runway_m = shape_mask(size, inset, MAIN, [runway_polygon()])
    shape = ImageChops.lighter(plane_m, runway_m)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow_a = shape.filter(ImageFilter.GaussianBlur(size * 0.012)).point(lambda a: a * 0.22)
    shadow = Image.new("RGBA", (size, size), (*shadow_rgb, 0))
    shadow.putalpha(shadow_a)
    off = round(size * 0.012)
    out.alpha_composite(shadow, (off, off))
    plane_layer = Image.new("RGBA", (size, size), (*WHITE, 0))
    plane_layer.putalpha(plane_m)
    out.alpha_composite(plane_layer)
    runway_layer = Image.new("RGBA", (size, size), (*runway_color, 0))
    runway_layer.putalpha(runway_m)
    out.alpha_composite(runway_layer)
    return out


def composite(size, top=SKY_TOP, bottom=SKY_BOTTOM, runway_color=WHITE, shadow_rgb=(10, 60, 110)):
    img = background(size, 0.0, top, bottom).convert("RGBA")
    img.alpha_composite(foreground(size, 0.0, runway_color, shadow_rgb))
    return img.convert("RGB")


def notify_icon(size):
    icon = Image.new("RGBA", (size, size), (*WHITE, 0))
    icon.putalpha(shape_mask(size, 0.0, NOTIFY))
    return icon


def generate_app(res_dir, ios_dir, doc_path, top, bottom, runway_color, shadow_rgb, make_notify=False):
    master = composite(1024, top, bottom, runway_color, shadow_rgb)
    master.save(doc_path)

    # iOS
    contents = json.loads((ios_dir / "Contents.json").read_text())
    for e in contents["images"]:
        px = round(float(e["size"].split("x")[0]) * int(e["scale"].rstrip("x")))
        master.resize((px, px), Image.LANCZOS).save(ios_dir / e["filename"])

    # Android 적응형 + 레거시
    for name, d in DENSITIES.items():
        folder = res_dir / f"mipmap-{name}"
        folder.mkdir(exist_ok=True)
        layer = round(108 * d)
        background(layer, ANDROID_INSET, top, bottom).save(folder / "ic_launcher_background.png")
        foreground(layer, ANDROID_INSET, runway_color, shadow_rgb).save(folder / "ic_launcher_foreground.png")
        mono = Image.new("RGBA", (layer, layer), (*WHITE, 0))
        mono.putalpha(shape_mask(layer, ANDROID_INSET))
        mono.save(folder / "ic_launcher_monochrome.png")
        master.resize((round(48 * d),) * 2, Image.LANCZOS).save(folder / "ic_launcher.png")

    anydpi = res_dir / "mipmap-anydpi-v26"
    anydpi.mkdir(exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
        '</adaptive-icon>\n'
    )

    if make_notify:
        for name, d in DENSITIES.items():
            folder = res_dir / f"drawable-{name}"
            folder.mkdir(exist_ok=True)
            notify_icon(round(24 * d)).save(folder / "ic_stat_crew.png")


# ───────── (시연 브랜치) 승무원 앱: 팔레트 C + 흰 비행기·짧은 활주로 + 마스코트 실루엣 (2026-11-22 사용자 결정 'N1') ─────────
PAL_SKY, PAL_MID, PAL_CREAM = (0x99, 0xCC, 0xFF), (0xCF, 0xE6, 0xFF), (0xFF, 0xFF, 0xCC)
PAL_SHADOW = (0x30, 0x60, 0x90)
MASCOT = ROOT / "docs/design/character/wave_cutout.png"   # 배경 지운 토끼 승무원 (윤곽만 씀)
DEMO_RUNWAY = (0.18, 0.58, 0.781, 0.031)                  # 짧은 활주로: x0, x1, 가운데 y, 반지름
DEMO_MASCOT = (0.67, 0.812, 0.38)                         # 왼쪽 x, 발 y(활주로 아래 끝과 같은 높이), 키


def background3(size, inset=0.0):
    """하늘색 → 연하늘 → 크림 (앱 머리 띠와 같은 팔레트 C)"""
    img = Image.new("RGB", (size, size))
    px = img.load()
    span = 1 - 2 * inset
    for y in range(size):
        for x in range(size):
            u = (x / size - inset) / span
            v = (y / size - inset) / span
            t = max(0.0, min(1.0, (u + v) / 2))
            a, b, k = (PAL_SKY, PAL_MID, t / 0.55) if t < 0.55 else (PAL_MID, PAL_CREAM, (t - 0.55) / 0.45)
            px[x, y] = tuple(round(p + (q - p) * k) for p, q in zip(a, b))
    return img


def demo_mask(size, inset=0.0):
    """흰색으로 채울 모양: 비행기 + 짧은 활주로 + 마스코트 실루엣 (발은 활주로와 떨어짐)"""
    x0, x1, yc, r = DEMO_RUNWAY
    shapes = plane_shape_polygons() + [capsule(x0, x1, yc, r)]
    m = shape_mask(size, inset, MAIN, shapes)
    alpha = Image.open(MASCOT).split()[3]
    alpha = alpha.crop(alpha.getbbox())
    left, foot, height = DEMO_MASCOT
    span = (1 - 2 * inset) * size
    h = max(1, round(height * span))
    w = max(1, round(alpha.width * h / alpha.height))
    a = alpha.resize((w, h), Image.LANCZOS)
    pos = (round(inset * size + left * span), round(inset * size + foot * span) - h)
    layer = Image.new("L", (size, size), 0)
    layer.paste(a, pos)
    return ImageChops.lighter(m, layer)


def demo_foreground(size, inset=0.0):
    shape = demo_mask(size, inset)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (size, size), (*PAL_SHADOW, 0))
    shadow.putalpha(shape.filter(ImageFilter.GaussianBlur(size * 0.01)).point(lambda a: a * 0.45))
    out.alpha_composite(shadow, (round(size * 0.01), round(size * 0.014)))
    white = Image.new("RGBA", (size, size), (*WHITE, 0))
    white.putalpha(shape)
    out.alpha_composite(white)
    return out


def generate_crew_demo(res_dir, ios_dir, doc_path):
    master = background3(1024).convert("RGBA")
    master.alpha_composite(demo_foreground(1024))
    master = master.convert("RGB")
    master.save(doc_path)
    contents = json.loads((ios_dir / "Contents.json").read_text())
    for e in contents["images"]:
        px = round(float(e["size"].split("x")[0]) * int(e["scale"].rstrip("x")))
        master.resize((px, px), Image.LANCZOS).save(ios_dir / e["filename"])
    for name, d in DENSITIES.items():
        folder = res_dir / f"mipmap-{name}"
        folder.mkdir(exist_ok=True)
        layer = round(108 * d)
        background3(layer, ANDROID_INSET).save(folder / "ic_launcher_background.png")
        demo_foreground(layer, ANDROID_INSET).save(folder / "ic_launcher_foreground.png")
        mono = Image.new("RGBA", (layer, layer), (*WHITE, 0))
        mono.putalpha(demo_mask(layer, ANDROID_INSET))
        mono.save(folder / "ic_launcher_monochrome.png")
        master.resize((round(48 * d),) * 2, Image.LANCZOS).save(folder / "ic_launcher.png")
    # 알림 아이콘(ic_stat_crew)과 적응형 xml은 그대로


# ───────── 출력 ─────────

def main():
    if "--preview" in sys.argv:
        if "--passenger" in sys.argv:
            composite(512, NAVY_TOP, NAVY_BOTTOM, GOLD, (8, 20, 38)).save(sys.argv[sys.argv.index("--preview") + 1])
        else:
            composite(512).save(sys.argv[sys.argv.index("--preview") + 1])
        return

    # (시연 브랜치) 승무원 앱만: 팔레트 C + 마스코트 — python3 tool/make_icons.py --crew-demo
    if "--crew-demo" in sys.argv:
        generate_crew_demo(ROOT / "android/app/src/main/res", ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset", ROOT / "docs/app-icon-1024.png")
        print("done (crew demo)")
        return

    # 승무원 앱 (하늘색 + 흰 비행기·활주로)
    generate_app(
        ROOT / "android/app/src/main/res",
        ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset",
        ROOT / "docs/app-icon-1024.png",
        SKY_TOP, SKY_BOTTOM, WHITE, (10, 60, 110), make_notify=True,
    )
    # 고객 앱 (남색 + 흰 비행기 + 골드 활주로)
    generate_app(
        ROOT / "passenger_app/android/app/src/main/res",
        ROOT / "passenger_app/ios/Runner/Assets.xcassets/AppIcon.appiconset",
        ROOT / "docs/passenger-icon-1024.png",
        NAVY_TOP, NAVY_BOTTOM, GOLD, (8, 20, 38), make_notify=False,
    )
    print("done")


if __name__ == "__main__":
    main()
