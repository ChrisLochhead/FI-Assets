# Orbitron "j" for MonoGame SpriteFonts (see README.txt): MonoGame's importer draws every glyph's ink from the pen
# position, so a glyph that overhangs to the left (negative left side bearing) runs into the next letter. The j's foot
# hangs 187 units left of the origin; this shortens the foot to FOOT units and moves the glyph right so nothing overhangs.
import sys
from fontTools.ttLib import TTFont
src, dst, family = sys.argv[1], sys.argv[2], sys.argv[3]
FOOT = -50   # where the j's foot now ends (was -187)
f = TTFont(src)
glyf, hmtx = f['glyf'], f['hmtx']
name = f.getBestCmap()[ord('j')]
g = glyf[name]
adv, lsb = hmtx[name]
coords = g.coordinates
for i, (x, y) in enumerate(coords):
    if x == lsb:
        coords[i] = (FOOT, y)
coords.translate((-FOOT, 0))
g.recalcBounds(glyf)
hmtx[name] = (adv - FOOT, 0)
print(f"j: foot {lsb}->{FOOT}, advance {adv}->{adv - FOOT}, lsb -> 0")
for rec in f['name'].names:
    if rec.nameID != 0:
        rec.string = rec.toUnicode().replace('Orbitron', family)
f.save(dst)
