"""Uygulama simgesi: Bugün ekranındaki ufuk. Çizgi hesaptaki para, nokta bugün,
doğan güneş maaş günü.
Çalıştırma: pip install cairocffi && python3 tool/icon/make_icon.py"""
import cairocffi as c, json, math, pathlib
root = pathlib.Path(__file__).resolve().parents[2]
def rgb(h): return [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
def shade(x0, y0, x1, y1, *stops):
    g = c.LinearGradient(x0, y0, x1, y1)
    for at, h in stops: g.add_color_stop_rgb(at, *rgb(h))
    return g
def draw(size, bg=True, scale=1.0):
    s = c.ImageSurface(c.FORMAT_RGB24 if bg else c.FORMAT_ARGB32, size, size)
    x = c.Context(s); x.scale(size / 1024, size / 1024)
    x.translate(512, 512); x.scale(scale, scale); x.translate(-512, -512)
    if not bg:  # Android ön katmanı: yuvarlak kesit
        x.arc(512, 512, 512, 0, 2 * math.pi); x.clip()
    x.set_source(shade(0, 0, 0, 760, (0, '17405A'), (.42, '7A5F86'), (.78, 'FF8F78'), (1, 'FFC98A'))); x.paint()
    # maaş günü
    x.arc(690, 520, 214, 0, 2 * math.pi)
    x.set_source(shade(690, 306, 690, 734, (0, 'FFF3BF'), (1, 'FFC24D'))); x.fill()
    def line():
        x.move_to(-60, 400)
        x.curve_to(190, 430, 250, 700, 470, 716)
        x.curve_to(690, 732, 800, 640, 1084, 590)
    line(); x.line_to(1084, 1084); x.line_to(-60, 1084); x.close_path()
    x.set_source(shade(0, 420, 0, 1024, (0, '24808C'), (1, '0D3640'))); x.fill()
    line(); x.set_line_width(38); x.set_line_cap(c.LINE_CAP_ROUND)
    x.set_source_rgb(*rgb('FFF4D2')); x.stroke()
    # bugün
    x.arc(262, 604, 74, 0, 2 * math.pi); x.set_source_rgb(1, 1, 1); x.fill()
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
    draw(px * 108 // 48).write_to_png(str(res / f'mipmap-{d}/ic_launcher_foreground.png'))
draw(512).write_to_png(str(root / 'tool/icon/preview.png'))
