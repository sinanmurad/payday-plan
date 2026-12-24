"""Uygulama simgesi: maaşa kadar kalan günler (noktalar) ve maaş günü (daire).
Çalıştırma: pip install cairocffi && python3 tool/icon/make_icon.py"""
import cairocffi as c, json, math, pathlib
root = pathlib.Path(__file__).resolve().parents[2]
def draw(size, bg=True, scale=1.0):
    s = c.ImageSurface(c.FORMAT_RGB24 if bg else c.FORMAT_ARGB32, size, size)
    x = c.Context(s); x.scale(size / 1024, size / 1024)
    if bg:
        x.set_source_rgb(0x0B/255, 0x5D/255, 0x3B/255); x.paint()
    x.translate(512, 512); x.scale(scale, scale); x.translate(-512, -512)
    # yukarı çıkan üç gün
    for i, (px, py, r) in enumerate([(214, 742, 50), (344, 668, 62), (490, 566, 78)]):
        x.arc(px, py, r, 0, 2 * math.pi)
        x.set_source_rgb(*[v/255 for v in ((0x5F,0x9E,0x80),(0x8F,0xC2,0xA8),(0xCF,0xE6,0xDA))[i]]); x.fill()
    # maaş günü
    x.arc(710, 380, 168, 0, 2 * math.pi); x.set_source_rgb(1, 0xE3/255, 0xCF/255); x.fill()
    x.set_line_width(44); x.set_line_cap(c.LINE_CAP_ROUND); x.set_line_join(c.LINE_JOIN_ROUND)
    x.move_to(636, 384); x.line_to(690, 438); x.line_to(788, 330)
    x.set_source_rgb(0x0A/255, 0x3D/255, 0x28/255); x.stroke()
    return s
ios = root / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
contents = json.loads((ios / 'Contents.json').read_text())
contents['images'] = [i for i in contents['images'] if i.get('idiom') != 'ipad']
(ios / 'Contents.json').write_text(json.dumps(contents, indent=2) + '\n')
keep = {i['filename'] for i in contents['images']}
for i in contents['images']:
    px = round(float(i['size'].split('x')[0]) * int(i['scale'][0]))
    draw(px).write_to_png(str(ios / i['filename']))
for f in ios.glob('*.png'):
    if f.name not in keep: f.unlink()
res = root / 'android/app/src/main/res'
for d, px in dict(mdpi=48, hdpi=72, xhdpi=96, xxhdpi=144, xxxhdpi=192).items():
    draw(px).write_to_png(str(res / f'mipmap-{d}/ic_launcher.png'))
    draw(px * 108 // 48, bg=False, scale=.62).write_to_png(str(res / f'mipmap-{d}/ic_launcher_foreground.png'))
draw(512).write_to_png(str(root / 'tool/icon/preview.png'))
