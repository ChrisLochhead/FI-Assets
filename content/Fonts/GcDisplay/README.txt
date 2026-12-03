GcDisplay is a Modified Version of Orbitron (SIL Open Font License 1.1, see OFL.txt).
Orbitron is a Reserved Font Name, so the modified files carry a different family name.

Change: only the lowercase "j". Its foot hangs 187 units left of the origin (a negative left side
bearing). MonoGame's SpriteFont importer draws each glyph's ink from the pen position, so the j's
13 px bitmap ran 5 px into the next letter: "joined" read "jpined" and "Major" read "Ma.jr".
fix_j.py shortens the foot to end at -50 and moves the glyph right by that much
(advance 239 -> 289, left side bearing 0), so nothing overhangs and the gap before the stem stays small.

Regenerate: python3 fix_j.py ../Orbitron/static/Orbitron-Bold.ttf GcDisplay-Bold.ttf GcDisplay
(same for ExtraBold). Needs fontTools.
