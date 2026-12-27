# Makes FinalMarks.ttf, the agents' own logos as a font, so they take any ink at any size:
#   uv run --with fonttools assets/fonts/marks.py
# Each letter is a logo of marks.json (its path in its SVG's box): A Claude, B OpenAI (Codex),
# C Antigravity, D Grok. The logos are their owners' trademarks, shown only to name their products.
import json, os
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path

here = os.path.dirname(os.path.abspath(__file__))
marks = json.load(open(here + "/marks.json"))
EM = 1000
glyphs, cmap = {".notdef": TTGlyphPen(None).glyph()}, {}
for letter, m in marks.items():
    x, y, w, h = m["box"]
    k = EM / max(w, h)
    pen = TTGlyphPen(None)
    parse_path(m["d"], TransformPen(Cu2QuPen(pen, 0.5, reverse_direction=False), (k, 0, 0, -k, -x * k + (EM - w * k) / 2, 800 + y * k - (EM - h * k) / 2)))
    glyphs[letter] = pen.glyph()
    cmap[ord(letter)] = letter
names = list(glyphs)
f = FontBuilder(EM, isTTF=True)
f.setupGlyphOrder(names)
f.setupCharacterMap(cmap)
f.setupGlyf(glyphs)
f.setupHorizontalMetrics({n: (EM, getattr(glyphs[n], "xMin", 0)) for n in names})
f.setupHorizontalHeader(ascent=800, descent=-200)
f.setupNameTable({"familyName": "Final Marks", "styleName": "Regular", "psName": "FinalMarks", "uniqueFontIdentifier": "FinalMarks", "fullName": "Final Marks"})
f.setupOS2(sTypoAscender=800, sTypoDescender=-200, usWinAscent=800, usWinDescent=200)
f.setupPost()
f.save(here + "/FinalMarks.ttf")
