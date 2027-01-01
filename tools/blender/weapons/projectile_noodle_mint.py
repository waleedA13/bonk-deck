"""Mint noodle piece, the shot of the Noodle Sniper's mint skin (Bonk Deck issue #270): projectile_noodle.py's shape in
the skin's colours, so gun and shot match."""
import projectile_noodle
import weapon_lib as wl

NAME = "ProjectileNoodleMint"
SWAP = {"berry": "mint", "berry_dark": "mint_dark"}


class MintBuilder(wl.Builder):
    def _key_id(self, name):
        return super()._key_id(SWAP.get(name, name))


def build():
    plain = wl.Builder
    wl.Builder = MintBuilder
    try:
        ob, meta = projectile_noodle.build()
    finally:
        wl.Builder = plain
    ob.name = ob.data.name = NAME
    ob.data.materials[0].name = NAME + "_VertexColour"
    return ob, meta
