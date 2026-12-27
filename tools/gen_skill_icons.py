#!/usr/bin/env python3
"""v1.3.0 스킬 아이콘 6종 생성기 (PIL 프로그래머틱, 1024px 슈퍼샘플 → 256/128px).

실행: python3 tools/gen_skill_icons.py
출력: assets/icons/skills/<skill_id>.png (128px) + <skill_id>@256.png (256px)
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "icons", "skills")

S = 1024  # 슈퍼샘플 작업 해상도
CYAN = (62, 200, 255)
MINT = (56, 224, 160)
ORANGE = (255, 154, 60)
GOLD = (255, 209, 102)
INK = (233, 238, 251)
DIM = (132, 147, 172)
DEEP = (7, 12, 22)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


def new_layer():
    return Image.new("RGBA", (S, S), (0, 0, 0, 0))


def rounded_mask(radius=170, inset=36):
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    d.rounded_rectangle([inset, inset, S - inset, S - inset], radius=radius, fill=255)
    return m


def radial_gradient(center, radius, inner, outer, power=2.0):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    px = img.load()
    cx, cy = center
    x0, x1 = max(0, int(cx - radius)), min(S, int(cx + radius))
    y0, y1 = max(0, int(cy - radius)), min(S, int(cy + radius))
    for y in range(y0, y1):
        for x in range(x0, x1):
            d = math.hypot(x - cx, y - cy) / radius
            if d >= 1.0:
                continue
            t = d ** power
            c = lerp(inner, outer, t)
            a = int(c[3] * (1.0 - d) ** 1.4) if len(c) == 4 else int(255 * (1.0 - d) ** 1.4)
            px[x, y] = (c[0], c[1], c[2], a)
    return img


def glow(img, radius=26, strength=1.0):
    g = img.filter(ImageFilter.GaussianBlur(radius))
    if strength != 1.0:
        r, gch, b, a = g.split()
        a = a.point(lambda v: min(255, int(v * strength)))
        g = Image.merge("RGBA", (r, gch, b, a))
    return Image.alpha_composite(g, img)


def draw_arc_poly(d, pts, color, width, closed=False):
    if closed:
        pts = pts + [pts[0]]
    d.line(pts, fill=color, width=width, joint="curve")
    r = width // 2
    for p in pts:
        d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=color)


def arc_points(cx, cy, rx, ry, a0, a1, n=64, rot=0.0):
    pts = []
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        x = rx * math.cos(a)
        y = ry * math.sin(a)
        if rot:
            xr = x * math.cos(rot) - y * math.sin(rot)
            yr = x * math.sin(rot) + y * math.cos(rot)
            x, y = xr, yr
        pts.append((cx + x, cy + y))
    return pts


def rounded_portal(d, cx, cy, w, h, color, width, n=96, k=5.0):
    """둥근 사각(초타원) 포탈 링."""
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        ca, sa = math.cos(a), math.sin(a)
        x = cx + (w / 2) * (abs(ca) ** (2.0 / k)) * (1 if ca >= 0 else -1)
        y = cy + (h / 2) * (abs(sa) ** (2.0 / k)) * (1 if sa >= 0 else -1)
        pts.append((x, y))
    draw_arc_poly(d, pts, color, width, closed=True)
    return pts


def base_card(accent, accent2):
    layers = []
    # 어두운 유리 카드 바탕 + 대각선 그라데이션
    bg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    bd = ImageDraw.Draw(bg)
    bd.rounded_rectangle([36, 36, S - 36, S - 36], radius=170, fill=rgba(DEEP, 248))
    # 위쪽 광원 그라데이션
    grad = radial_gradient((S * 0.5, S * 0.32), S * 0.62, rgba(accent, 80), rgba(accent, 0))
    layers.append(bg)
    layers.append(grad)
    # 하단 보조 색 광원
    grad2 = radial_gradient((S * 0.78, S * 0.80), S * 0.38, rgba(accent2, 60), rgba(accent2, 0))
    layers.append(grad2)
    # 미세한 격자 무늬
    grid = new_layer()
    gd = ImageDraw.Draw(grid)
    for i in range(0, S, 64):
        gd.line([(i, 36), (i, S - 36)], fill=(255, 255, 255, 8), width=2)
        gd.line([(36, i), (S - 36, i)], fill=(255, 255, 255, 8), width=2)
    layers.append(grid)
    return layers


def finish(layers, accent, accent2, glow_img):
    card = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    for l in layers + [glow_img]:
        card = Image.alpha_composite(card, l)
    # 카드 테두리 (액센트 발광)
    border = new_layer()
    bd = ImageDraw.Draw(border)
    bd.rounded_rectangle([36, 36, S - 36, S - 36], radius=170, outline=rgba(lerp(accent, INK, 0.35), 235), width=10)
    bd.rounded_rectangle([62, 62, S - 62, S - 62], radius=146, outline=rgba(accent, 70), width=4)
    # 모서리 브래킷
    for (cx, cy, dx, dy) in [(112, 112, 1, 1), (S - 112, 112, -1, 1), (112, S - 112, 1, -1), (S - 112, S - 112, -1, -1)]:
        bd.line([(cx, cy), (cx + dx * 86, cy)], fill=rgba(accent2, 230), width=12)
        bd.line([(cx, cy), (cx, cy + dy * 86)], fill=rgba(accent2, 230), width=12)
    border = glow(border, 12, 0.8)
    # 카드 밖으로 새지 않게 마스크
    card = Image.alpha_composite(card, border)
    mask = rounded_mask(170, 36)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(card, (0, 0), mask)
    return out


def icon_portal_transit():
    accent, accent2 = CYAN, (120, 235, 255)
    layers = base_card(accent, accent2)
    art = new_layer()
    d = ImageDraw.Draw(art)
    # 좌우 포탈 링 2개 (원근감 있게 좌측은 크게, 우측은 얇게)
    rounded_portal(d, 320, 512, 250, 420, rgba(CYAN, 255), 26)
    rounded_portal(d, 320, 512, 186, 356, rgba(lerp(CYAN, INK, 0.5), 190), 8)
    rounded_portal(d, 704, 512, 200, 340, rgba(lerp(CYAN, INK, 0.45), 220), 18)
    rounded_portal(d, 704, 512, 146, 286, rgba(MINT, 180), 7)
    # 링 내부 어두운 에너지
    d.ellipse([320 - 84, 512 - 168, 320 + 84, 512 + 168], outline=None)
    # 통과 궤적 (점선 아치)
    arc = arc_points(512, 512, 260, 150, math.pi * 1.08, math.pi * 1.92, 40)
    for i in range(0, len(arc) - 2, 4):
        draw_arc_poly(d, arc[i:i + 3], rgba(INK, 230), 12)
    # 화살촉
    tip = arc[-1]
    d.polygon([(tip[0] + 22, tip[1] + 32), (tip[0] - 34, tip[1] + 26), (tip[0] - 4, tip[1] - 26)], fill=rgba(INK, 245))
    # 작은 플레이어 실루엣(점 + 궤적)
    d.ellipse([490, 340, 566, 416], fill=rgba(GOLD, 255))
    d.ellipse([506, 356, 550, 400], fill=rgba(DEEP, 230))
    # 속도선
    for i, y in enumerate([300, 512, 724]):
        d.line([(196, y), (268, y)], fill=rgba(CYAN, 120), width=8)
    return finish(layers, accent, accent2, glow(art, 22, 0.9))


def icon_portal_place():
    accent, accent2 = CYAN, MINT
    layers = base_card(accent, accent2)
    art = new_layer()
    d = ImageDraw.Draw(art)
    # 중앙 포탈 링
    rounded_portal(d, 512, 520, 330, 470, rgba(CYAN, 255), 30)
    rounded_portal(d, 512, 520, 250, 390, rgba(lerp(CYAN, INK, 0.55), 200), 9)
    # 내부 볼텍스 나선
    for k in range(3):
        pts = []
        for i in range(40):
            t = i / 39
            a = k * 2.1 + t * math.pi * 1.7
            r = 24 + t * 104
            pts.append((512 + r * math.cos(a) * 0.72, 520 + r * math.sin(a) * 0.92))
        draw_arc_poly(d, pts, rgba(MINT, 210 - k * 50), 10)
    # 조준 브래킷 4모서리
    for (cx, cy, dx, dy) in [(258, 286, 1, 1), (766, 286, -1, 1), (258, 754, 1, -1), (766, 754, -1, -1)]:
        d.line([(cx, cy), (cx + dx * 70, cy)], fill=rgba(MINT, 255), width=20)
        d.line([(cx, cy), (cx, cy + dy * 70)], fill=rgba(MINT, 255), width=20)
    # 회전(retina) 조준 링 + + 표식
    d.ellipse([512 - 22, 520 - 22, 512 + 22, 520 + 22], fill=rgba(INK, 255))
    for a in range(0, 360, 90):
        r0, r1 = 40, 66
        ar = math.radians(a + 45)
        d.line([(512 + r0 * math.cos(ar), 520 + r0 * math.sin(ar)), (512 + r1 * math.cos(ar), 520 + r1 * math.sin(ar))], fill=rgba(INK, 230), width=10)
    # 우상단 + 배지
    d.ellipse([690, 190, 862, 362], fill=rgba(DEEP, 240), outline=rgba(GOLD, 255), width=14)
    d.line([(776, 228), (776, 324)], fill=rgba(GOLD, 255), width=22)
    d.line([(728, 276), (824, 276)], fill=rgba(GOLD, 255), width=22)
    return finish(layers, accent, accent2, glow(art, 22, 0.9))


def icon_object_manip():
    accent, accent2 = MINT, (150, 255, 200)
    layers = base_card(accent, accent2)
    art = new_layer()
    d = ImageDraw.Draw(art)
    # 등각 큐브 (상단면·좌면·우면)
    cx, cy, r = 512, 540, 168
    top = [(cx, cy - r), (cx + r * 0.87, cy - r * 0.5), (cx, cy), (cx - r * 0.87, cy - r * 0.5)]
    left = [(cx - r * 0.87, cy - r * 0.5), (cx, cy), (cx, cy + r), (cx - r * 0.87, cy + r * 0.5)]
    right = [(cx + r * 0.87, cy - r * 0.5), (cx, cy), (cx, cy + r), (cx + r * 0.87, cy + r * 0.5)]
    d.polygon(top, fill=rgba(lerp(MINT, INK, 0.55), 255))
    d.polygon(left, fill=rgba(lerp(MINT, DEEP, 0.45), 255))
    d.polygon(right, fill=rgba(lerp(MINT, DEEP, 0.15), 255))
    for poly in (top, left, right):
        draw_arc_poly(d, poly, rgba(DEEP, 220), 12, closed=True)
    # 큐브 하이라이트 선
    draw_arc_poly(d, [top[0], top[1]], rgba(INK, 255), 14)
    draw_arc_poly(d, [top[0], top[3]], rgba(INK, 255), 14)
    # 염력장(아래에서 감싸는 두 개의 에너지 아크) + 입자
    for i, (rx, ry, a0, a1, w) in enumerate([(300, 120, 0.15, math.pi - 0.15, 22), (250, 86, 0.2, math.pi - 0.2, 12)]):
        pts = arc_points(512, 700 + i * 42, rx, ry, a0, a1, 48)
        draw_arc_poly(d, pts, rgba(lerp(MINT, INK, 0.3 + i * 0.2), 245 - i * 40), w)
    # 위로 향하는 화살표 (끌어올림)
    d.line([(512, 360), (512, 190)], fill=rgba(GOLD, 255), width=24)
    d.polygon([(512, 136), (452, 222), (572, 222)], fill=rgba(GOLD, 255))
    # 옆 에너지 점 4개
    for (x, y, rr) in [(268, 402, 16), (760, 420, 20), (320, 596, 12), (716, 620, 14), (410, 232, 12), (620, 238, 10)]:
        d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=rgba(INK, 230))
    return finish(layers, accent, accent2, glow(art, 22, 0.9))


def icon_portal_recall():
    accent, accent2 = CYAN, GOLD
    layers = base_card(accent, accent2)
    art = new_layer()
    d = ImageDraw.Draw(art)
    # 바깥 포탈 링 + 안쪽으로 수렴하는 화살표 3개
    rounded_portal(d, 512, 512, 360, 520, rgba(CYAN, 255), 30)
    rounded_portal(d, 512, 512, 280, 440, rgba(lerp(CYAN, INK, 0.5), 200), 8)
    # 수렴 나선
    for k in range(3):
        a0 = k * 2 * math.pi / 3 - math.pi / 2
        pts = []
        for i in range(26):
            t = i / 25
            a = a0 + t * 1.55
            r = 168 - t * 120
            pts.append((512 + r * math.cos(a) * 0.74, 512 + r * math.sin(a) * 0.94))
        draw_arc_poly(d, pts, rgba(GOLD, 235), 18)
        tip = pts[-1]
        # 화살촉 (진행 방향 기준)
        prev = pts[-2]
        ang = math.atan2(tip[1] - prev[1], tip[0] - prev[0])
        for da in (2.6, -2.6):
            d.line([(tip[0], tip[1]), (tip[0] + 56 * math.cos(ang + da), tip[1] + 56 * math.sin(ang + da))], fill=rgba(GOLD, 245), width=16)
    # 중앙 코어 (빨려드는 점)
    d.ellipse([512 - 52, 512 - 52, 512 + 52, 512 + 52], fill=rgba(lerp(INK, GOLD, 0.4), 255))
    d.ellipse([512 - 26, 512 - 26, 512 + 26, 512 + 26], fill=rgba(DEEP, 235))
    # Q 키 캡
    d.rounded_rectangle([676, 690, 858, 838], radius=34, fill=rgba(DEEP, 245), outline=rgba(CYAN, 255), width=14)
    d.ellipse([744, 736, 792, 792], fill=rgba(CYAN, 255))
    d.line([(786, 770), (800, 806)], fill=rgba(CYAN, 255), width=16)
    return finish(layers, accent, accent2, glow(art, 22, 0.9))


def icon_scale_shift():
    accent, accent2 = ORANGE, CYAN
    layers = base_card(accent, accent2)
    art = new_layer()
    d = ImageDraw.Draw(art)
    # 작은 링 (좌하) · 큰 링 (우상)
    rounded_portal(d, 336, 620, 170, 250, rgba(CYAN, 235), 18)
    rounded_portal(d, 684, 420, 300, 440, rgba(ORANGE, 255), 28)
    rounded_portal(d, 684, 420, 228, 362, rgba(lerp(ORANGE, INK, 0.5), 200), 8)
    # 확대 대각선 화살표 (작은→큰)
    d.line([(420, 540), (560, 440)], fill=rgba(INK, 255), width=20)
    d.polygon([(612, 404), (516, 420), (566, 482)], fill=rgba(INK, 255))
    # 위/아래 조절 화살표 (우측 세로)
    d.line([(860, 520), (860, 660)], fill=rgba(ORANGE, 255), width=22)
    d.polygon([(860, 480), (812, 550), (908, 550)], fill=rgba(ORANGE, 255))
    d.line([(860, 700), (860, 820)], fill=rgba(CYAN, 255), width=22)
    d.polygon([(860, 860), (812, 790), (908, 790)], fill=rgba(CYAN, 255))
    # 배율 눈금 막대 (하단)
    d.rounded_rectangle([150, 824, 660, 868], radius=22, fill=rgba(DEEP, 230), outline=rgba(INK, 140), width=6)
    d.rounded_rectangle([150, 824, 470, 868], radius=22, fill=rgba(ORANGE, 235))
    d.line([(470, 780), (470, 892)], fill=rgba(INK, 255), width=14)
    return finish(layers, accent, accent2, glow(art, 22, 0.9))


def icon_momentum_mastery():
    accent, accent2 = GOLD, MINT
    layers = base_card(accent, accent2)
    art = new_layer()
    d = ImageDraw.Draw(art)
    # 기울어진 포탈 링 (회전 궤도)
    rounded_portal(d, 560, 520, 290, 440, rgba(GOLD, 255), 28)
    rounded_portal(d, 560, 520, 214, 360, rgba(lerp(GOLD, INK, 0.5), 200), 8)
    # 포물선 궤적: 좌하단에서 시작해 링을 관통해 우상단으로 솟구치는 상승 아치
    pts = []
    for i in range(57):
        t = i / 56
        x = 130 + t * 760
        y = 800 - (t ** 0.72) * 560
        pts.append((x, y))
    draw_arc_poly(d, pts, rgba(MINT, 250), 26)
    # 궤적 위 속도 점 (갈수록 커지며 가속)
    for t, rr in [(0.08, 11), (0.22, 14), (0.38, 18), (0.55, 23), (0.72, 28)]:
        p = pts[int(t * 56)]
        d.ellipse([p[0] - rr, p[1] - rr, p[0] + rr, p[1] + rr], fill=rgba(INK, 240))
    # 상승 화살촉
    tip = pts[-1]
    d.polygon([(tip[0] + 54, tip[1] - 12), (tip[0] - 58, tip[1] - 30), (tip[0] - 16, tip[1] + 56)], fill=rgba(GOLD, 255))
    # 관성을 나타내는 잔상 호 (링 뒤로 휘어지는 스트릭 2개)
    for i, off in enumerate([0, 34]):
        spts = arc_points(430, 700, 300 - i * 40, 210 - i * 24, -0.55, 0.35, 30)
        draw_arc_poly(d, spts, rgba(lerp(GOLD, INK, 0.25 + i * 0.25), 200 - i * 70), 12 - i * 4)
    # 카메라 롤 안정화 호 (좌우 대칭 청록 아크)
    for a0, a1 in [(-2.62, -2.12), (0.52, 1.02)]:
        pts2 = arc_points(512, 512, 398, 398, a0, a1, 24)
        draw_arc_poly(d, pts2, rgba(CYAN, 230), 16)
    # 반짝임
    for (x, y, r) in [(792, 190, 14), (850, 268, 9), (284, 188, 10)]:
        d.line([(x - r * 2, y), (x + r * 2, y)], fill=rgba(INK, 240), width=7)
        d.line([(x, y - r * 2), (x, y + r * 2)], fill=rgba(INK, 240), width=7)
    return finish(layers, accent, accent2, glow(art, 22, 0.9))


ICONS = {
    "portal_transit": icon_portal_transit,
    "portal_place": icon_portal_place,
    "object_manip": icon_object_manip,
    "portal_recall": icon_portal_recall,
    "scale_shift": icon_scale_shift,
    "momentum_mastery": icon_momentum_mastery,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in ICONS.items():
        img = fn()
        img256 = img.resize((256, 256), Image.LANCZOS)
        img128 = img.resize((128, 128), Image.LANCZOS)
        img256.save(os.path.join(OUT, f"{name}@256.png"))
        img128.save(os.path.join(OUT, f"{name}.png"))
        print("wrote", name)


if __name__ == "__main__":
    main()
