"""Pixel icons for weapons, items and spells: 16x16 PNGs in art/icons/.

Shapes are drawn with tiny primitives on a 16x16 grid, then every empty pixel
touching a filled one becomes a dark outline, so the set reads as one style.
Run: python3 tools/make_icons.py
"""
import math
import os
from PIL import Image

N = 16
OUT = os.path.join(os.path.dirname(__file__), "..", "art", "icons")
OUTLINE = (24, 16, 20, 255)

FIRE_D = (176, 52, 20)
FIRE = (240, 110, 30)
FIRE_L = (255, 196, 70)
WHITE = (255, 246, 214)
BLUE_D = (40, 80, 170)
BLUE = (90, 160, 255)
BLUE_L = (190, 230, 255)
PURP = (150, 80, 220)
PURP_L = (210, 160, 255)
GREY = (120, 120, 132)
GREY_L = (190, 190, 200)
BROWN = (120, 72, 40)
BROWN_L = (170, 110, 60)
RED = (200, 40, 40)
GREEN = (80, 190, 110)
GOLD = (240, 190, 50)


class Icon:
    def __init__(self):
        self.px = {}

    def dot(self, x, y, c):
        x, y = int(round(x)), int(round(y))
        if 1 <= x < N - 1 and 1 <= y < N - 1:
            self.px[(x, y)] = c

    def disc(self, cx, cy, r, c):
        for y in range(N):
            for x in range(N):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                    self.dot(x, y, c)

    def ring(self, cx, cy, r, c, w=1.0):
        for y in range(N):
            for x in range(N):
                d = math.hypot(x - cx, y - cy)
                if r - w / 2 <= d <= r + w / 2:
                    self.dot(x, y, c)

    def line(self, x0, y0, x1, y1, c, w=0):
        n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
        for i in range(n + 1):
            t = i / n
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            if w:
                self.disc(x, y, w, c)
            else:
                self.dot(x, y, c)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.dot(x, y, c)

    def poly(self, pts, c):
        for y in range(N):
            for x in range(N):
                inside = False
                j = len(pts) - 1
                for i in range(len(pts)):
                    xi, yi = pts[i]
                    xj, yj = pts[j]
                    if (yi > y + 0.5) != (yj > y + 0.5) and \
                            x + 0.5 < (xj - xi) * (y + 0.5 - yi) / (yj - yi) + xi:
                        inside = not inside
                    j = i
                if inside:
                    self.dot(x, y, c)

    def save(self, name):
        img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            img.putpixel((x, y), c + (255,) if len(c) == 3 else c)
        for y in range(N):
            for x in range(N):
                if (x, y) in self.px:
                    continue
                if any((x + dx, y + dy) in self.px for dx, dy in
                       ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    img.putpixel((x, y), OUTLINE)
        img.save(os.path.join(OUT, name + ".png"))


def flame(i, cx, base, h, w):
    """A teardrop flame standing on `base`."""
    i.poly([(cx - w, base), (cx - w * 0.9, base - h * 0.5), (cx, base - h),
            (cx + w * 0.9, base - h * 0.5), (cx + w, base)], FIRE)
    i.poly([(cx - w * 0.5, base), (cx - w * 0.4, base - h * 0.45), (cx, base - h * 0.7),
            (cx + w * 0.4, base - h * 0.45), (cx + w * 0.5, base)], FIRE_L)


def make():
    os.makedirs(OUT, exist_ok=True)

    # --- weapons ---
    i = Icon()  # Fireball: orb with a trail to the lower left
    i.line(3, 12, 8, 7, FIRE_D, 1.4)
    i.line(4, 11, 8, 7, FIRE, 0.8)
    i.disc(9.5, 6.5, 3.6, FIRE)
    i.disc(10, 6, 2.2, FIRE_L)
    i.dot(10, 5, WHITE)
    i.save("bolt")

    i = Icon()  # Orbiting Flames: a dot with three flames round a ring
    i.ring(7.5, 7.5, 5, FIRE_D, 0.7)
    i.disc(7.5, 7.5, 1.6, PURP_L)
    for a in (0.3, 2.4, 4.5):
        i.disc(7.5 + 5 * math.cos(a), 7.5 + 5 * math.sin(a), 1.8, FIRE)
        i.dot(7.5 + 5 * math.cos(a), 7.5 + 5 * math.sin(a), FIRE_L)
    i.save("orbit")

    i = Icon()  # Fire Nova: burst ring with rays
    i.ring(7.5, 7.5, 5.3, FIRE, 1.4)
    i.ring(7.5, 7.5, 5.3, FIRE_L, 0.5)
    i.disc(7.5, 7.5, 1.5, WHITE)
    for k in range(8):
        a = k * math.pi / 4
        i.line(7.5 + 2.5 * math.cos(a), 7.5 + 2.5 * math.sin(a),
               7.5 + 3.6 * math.cos(a), 7.5 + 3.6 * math.sin(a), FIRE_L)
    i.save("nova")

    i = Icon()  # Storm Call: a small cloud and a big bolt
    i.disc(5, 3.5, 2, GREY)
    i.disc(9, 3, 2.4, GREY)
    i.disc(11.5, 4, 1.6, GREY)
    i.rect(4, 4, 12, 5, GREY)
    i.disc(8.5, 2.5, 1.1, GREY_L)
    i.poly([(7, 5), (11.5, 5), (9, 8.5), (12, 8.5), (5, 15), (7, 10), (4.5, 10)], GOLD)
    i.line(8.5, 6, 6.5, 9.5, WHITE)
    i.save("storm")

    i = Icon()  # Fire Trail: flames along the ground, shrinking behind
    i.rect(1, 13, 14, 13, BROWN)
    flame(i, 12, 13, 8, 2.4)
    flame(i, 7.5, 13, 6, 2.0)
    flame(i, 3.5, 13, 4, 1.6)
    i.save("trail")

    i = Icon()  # Cone of Fire: a widening cone from the left
    i.poly([(2, 7), (2, 8.5), (14, 14), (14, 1)], FIRE)
    i.poly([(2, 7), (2, 8.5), (12, 11), (12, 4)], FIRE_L)
    i.line(2, 7.5, 7, 7.5, WHITE)
    i.save("cone")

    i = Icon()  # Fire Wave (mouse 2): a wall of flame rushing right
    for y in (4, 8, 12):
        i.line(1, y, 3, y, FIRE_D)
    i.poly([(5, 14), (5, 9), (7, 6), (8, 8), (10, 3), (11, 6), (13, 2), (14, 7), (14, 14)], FIRE)
    i.poly([(7, 14), (7, 11), (9, 9), (10, 10.5), (12, 6), (13, 10), (13, 14)], FIRE_L)
    i.rect(9, 12, 12, 13, WHITE)
    i.save("wave")

    # --- items ---
    i = Icon()  # Swift Boots: boot with a wing
    i.poly([(4, 3), (8, 3), (8, 10), (13, 11), (13, 13), (4, 13)], BROWN)
    i.rect(4, 3, 8, 4, BROWN_L)
    i.poly([(8, 5), (14, 3), (13, 5), (14, 6), (12, 7), (8, 7)], WHITE)
    i.save("swift_boots")

    i = Icon()  # Quick Cast: hourglass with a spark
    i.rect(4, 2, 11, 2, BROWN_L)
    i.rect(4, 13, 11, 13, BROWN_L)
    i.poly([(5, 3), (11, 3), (8.5, 8), (11, 13), (5, 13), (7.5, 8)], BLUE_L)
    i.poly([(6, 10.5), (10, 10.5), (11, 12.6), (5, 12.6)], GOLD)
    i.dot(8, 8, GOLD)
    i.save("quick_cast")

    i = Icon()  # Thick Robe
    i.poly([(6, 2), (10, 2), (12, 6), (14, 14), (2, 14), (4, 6)], PURP)
    i.poly([(7, 2), (9, 2), (9, 14), (7, 14)], PURP_L)
    i.rect(4, 8, 12, 8, GOLD)
    i.save("thick_robe")

    i = Icon()  # Gold Magnet: horseshoe
    i.ring(8, 7, 4.5, RED, 2.4)
    i.rect(2, 7, 13, 14, (0, 0, 0, 0))
    for p in list(i.px):
        if p[1] >= 7:
            del i.px[p]
    i.rect(3, 7, 5, 11, RED)
    i.rect(11, 7, 13, 11, RED)
    i.rect(3, 12, 5, 13, GREY_L)
    i.rect(11, 12, 13, 13, GREY_L)
    i.save("magnet")

    i = Icon()  # Big Bolts: one huge orb
    i.disc(7.5, 7.5, 6, FIRE)
    i.disc(6.5, 6.5, 3.8, FIRE_L)
    i.disc(5.5, 5.5, 1.4, WHITE)
    i.save("big_bolts")

    i = Icon()  # Extra Pellets: three orbs
    for x, y in ((4.5, 10), (11, 10), (7.75, 4.5)):
        i.disc(x, y, 2.6, PURP)
        i.dot(x - 0.6, y - 0.6, PURP_L)
    i.save("extra_pellets")

    i = Icon()  # Flow Keeper: a blue swirl
    for t in range(0, 600, 4):
        a = math.radians(t)
        r = 1 + t / 600 * 5.5
        i.disc(7.5 + r * math.cos(a), 7.5 + r * math.sin(a), 0.7, BLUE if t < 400 else BLUE_L)
    i.save("flow_keeper")

    i = Icon()  # Double Jump: two up chevrons
    for y0, c in ((3, BLUE_L), (8, BLUE)):
        i.poly([(2, y0 + 5), (8, y0 - 0.5), (14, y0 + 5), (11, y0 + 5), (8, y0 + 2.5), (5, y0 + 5)], c)
    i.save("double_jump")

    i = Icon()  # Piercing Bolts: an arrow through a ring
    i.ring(9, 7.5, 3.5, GREY, 1.2)
    i.line(1, 13, 13, 2, GREY_L)
    i.poly([(14, 1), (9, 2.5), (12.5, 5.5)], WHITE)
    i.line(1, 13, 3, 11, BROWN_L, 0.6)
    i.save("piercing")

    i = Icon()  # Chain Lightning: zigzag linking dots
    pts = [(2, 12), (6, 4), (9, 11), (13, 3)]
    for a, b in zip(pts, pts[1:]):
        i.line(a[0], a[1], b[0], b[1], GOLD, 0.6)
    for x, y in pts:
        i.disc(x, y, 1.2, BLUE_L)
    i.save("chain_lightning")

    # --- batch 3 items ---
    i = Icon()  # Phoenix Feather
    i.poly([(3, 14), (6, 9), (8, 4), (12, 1), (12, 5), (10, 9), (6, 13)], FIRE)
    i.poly([(5, 12), (8, 7), (11, 3), (10, 7), (7, 11)], FIRE_L)
    i.line(2, 15, 9, 6, BROWN_L)
    i.save("phoenix_feather")

    i = Icon()  # Ember Boots: boot over flames
    flame(i, 4, 14, 5, 2)
    flame(i, 12, 14, 6, 2)
    i.poly([(5, 2), (9, 2), (9, 8), (13, 9), (13, 11), (5, 11)], BROWN)
    i.rect(5, 2, 9, 3, FIRE)
    i.save("ember_boots")

    i = Icon()  # Second Wind: a heart with a speed swoosh
    i.disc(5.5, 6, 2.7, RED)
    i.disc(10.5, 6, 2.7, RED)
    i.poly([(3, 7), (13, 7), (8, 13)], RED)
    i.dot(5, 5, WHITE)
    i.line(1, 12, 6, 12, BLUE_L)
    i.line(2, 14, 7, 14, BLUE_L)
    i.save("second_wind")

    i = Icon()  # Vampiric Bolts: blood drop on an orb
    i.disc(6, 9, 4, PURP)
    i.dot(5, 8, PURP_L)
    i.poly([(11, 2), (14, 7), (13, 9), (9, 9), (8, 7)], RED)
    i.dot(10, 6, WHITE)
    i.save("vampiric")

    i = Icon()  # Momentum: three speed chevrons
    for x0, c in ((2, BLUE), (6, BLUE_L), (10, WHITE)):
        i.poly([(x0, 3), (x0 + 2, 3), (x0 + 5, 7.5), (x0 + 2, 12), (x0, 12), (x0 + 3, 7.5)], c)
    i.save("momentum")

    i = Icon()  # Rune Breaker: a cracked rune disc
    i.disc(7.5, 7.5, 5.5, PURP)
    i.ring(7.5, 7.5, 5.5, PURP_L, 0.8)
    i.line(4, 4, 11, 11, WHITE)
    i.line(11, 4, 4, 11, WHITE)
    i.line(9, 2, 6, 8, OUTLINE[:3])
    i.line(6, 8, 9, 13, OUTLINE[:3])
    i.save("rune_breaker")

    i = Icon()  # Glass Cannon: a cracked glass orb
    i.disc(7.5, 8, 5.5, BLUE_L)
    i.disc(6, 6.5, 1.6, WHITE)
    i.line(9, 3, 8, 7, BLUE_D)
    i.line(8, 7, 11, 9, BLUE_D)
    i.line(8, 7, 7, 11, BLUE_D)
    i.save("glass_cannon")

    i = Icon()  # Lucky Coin: a gold coin with a clover mark
    i.disc(7.5, 7.5, 6, GOLD)
    i.ring(7.5, 7.5, 4.6, (200, 140, 30), 0.8)
    for dx, dy in ((0, -1.6), (1.6, 0), (0, 1.6), (-1.6, 0)):
        i.disc(7.5 + dx, 7.5 + dy, 1.1, GREEN)
    i.dot(5, 4, WHITE)
    i.save("lucky_coin")

    i = Icon()  # Dash/slide, for later use
    i.save("blank")


if __name__ == "__main__":
    make()
    # A contact sheet, 8x scale, for checking by eye.
    names = sorted(f[:-4] for f in os.listdir(OUT) if f.endswith(".png") and f != "blank.png")
    sheet = Image.new("RGBA", (len(names) * 140, 150), (60, 60, 70, 255))
    for k, n in enumerate(names):
        im = Image.open(os.path.join(OUT, n + ".png")).resize((128, 128), Image.NEAREST)
        sheet.paste(im, (k * 140 + 6, 11), im)
    sheet.save(os.environ.get("SHEET", "/tmp/icons_sheet.png"))
    print(" ".join(names))
