"""Pool noodle piece projectile (Bonk Deck issue #8). Origin = centre, flies end first along -Y."""
from mathutils import Vector

import weapon_lib as wl

NAME = "ProjectileNoodle"
HALF = 0.95
R = 0.34
SAG = 0.34


def build():
    b = wl.Builder()
    # a gentle banana bend, so it reads as a floppy foam noodle and its spin shows in flight
    b.warp = lambda co: Vector((co.x, co.y, co.z + SAG * (1 - (co.y / HALF) ** 2) - SAG / 2))

    def col(i, k, mid):
        if i in (0, 11):
            return "ink"
        if i in (1, 10):
            return "berry_dark"
        return "berry"

    h = HALF
    mid = [(h * (k - 3) / 3, R) for k in range(7)]   # seven rings, so the bend is a curve and not a kink
    b.lathe([(-h + 0.30, 0.0), (-h + 0.30, 0.18), (-h, 0.19)] + mid + [(h, 0.19), (h - 0.30, 0.18), (h - 0.30, 0.0)],
            8, col)
    ob = b.to_object(NAME)
    return ob, {"class_budget": 300}
