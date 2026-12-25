"""Sofia Sans kesimlerine ₺ işaretini ekler (yazı tipinde yok)."""
import glob
from fontTools.ttLib import TTFont
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.boundsPen import BoundsPen
for f in sorted(glob.glob('assets/fonts/SofiaSans_*.ttf')):
    t = TTFont(f); cmap = t.getBestCmap(); gs = t.getGlyphSet()
    if 0x20BA in cmap: continue
    b = BoundsPen(gs); gs[cmap[ord('I')]].draw(b); s = b.bounds[2]-b.bounds[0]
    b = BoundsPen(gs); gs[cmap[ord('1')]].draw(b); cap = b.bounds[3]
    adv = t['hmtx'][cmap[ord('0')]][0]
    x = adv*.24; bar = s*.72; r = adv*.92; p = TTGlyphPen(None)
    R = lambda *q: [(round(a), round(c)) for a, c in q]
    def poly(pts):
        pts = R(*pts); p.moveTo(pts[0]); [p.lineTo(q) for q in pts[1:]]; p.closePath()
    # gövde ve sağa kıvrılan alt
    p.moveTo(R((x, 0))[0]); p.lineTo(R((x, cap))[0]); p.lineTo(R((x+s, cap))[0]); p.lineTo(R((x+s, s*.95))[0])
    p.qCurveTo(*R((r-s*1.02, s*.95), (r-s*.98, cap*.42))); p.lineTo(R((r, cap*.42))[0])
    p.qCurveTo(*R((r, 0), (x+s*1.5, 0))); p.closePath()
    for y in (cap*.40, cap*.60):
        poly([(x-s*.75, y), (x-s*.75, y+bar), (r*.80, y+bar+cap*.17), (r*.80, y+cap*.17)])
    g = p.glyph(); n = 'uni20BA'
    t.setGlyphOrder(t.getGlyphOrder()+[n]); t['glyf'].glyphs[n] = g; g.recalcBounds(t['glyf'])
    t['hmtx'][n] = (adv, g.xMin)
    for c in t['cmap'].tables:
        if c.isUnicode(): c.cmap[0x20BA] = n
    if 'post' in t: t['post'].formatType = 3.0
    t.save(f); print(f, s, cap, adv)
