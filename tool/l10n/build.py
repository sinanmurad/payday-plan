"""tool/l10n/*.txt -> lib/l10n/app_*.arb. Metinler .txt dosyalarında düzenlenir."""
import json, pathlib, re, sys
here = pathlib.Path(__file__).parent
out = here.parent.parent / 'lib' / 'l10n'
def load(p):
    d = {}
    for n, line in enumerate(p.read_text(encoding='utf-8').splitlines(), 1):
        if not line.strip(): continue
        k, v = line.split('=', 1)
        if k in d: sys.exit(f'{p.name}:{n} tekrar: {k}')
        d[k] = v
    return d
def holders(v):
    v = re.sub(r'(=\d+|zero|one|two|few|many|other)\{', '(', v)
    return list(dict.fromkeys(re.findall(r'\{(\w+)', v)))
en = load(here / 'en.txt'); bad = 0
for p in sorted(here.glob('*.txt')):
    d = load(p); lang = p.stem
    # Bölge dosyası (en_GB) yalnızca farkları tutar; gerisi ana dilden gelir.
    if '_' in lang:
        same = [k for k in d if d[k] == en.get(k)]
        if same: print(lang, 'aynı', same); bad = 1
        d = {**load(here / f"{lang.split('_')[0]}.txt"), **d}
    for k in en:
        if k not in d: print(lang, 'eksik', k); bad = 1
        elif set(holders(d[k])) - set(holders(en[k])) or set(holders(en[k])) - set(holders(d[k])):
            print(lang, 'yer tutucu', k, d[k]); bad = 1
    for k in d:
        if k not in en: print(lang, 'fazla', k); bad = 1
    arb = {'@@locale': lang}
    for k in en:
        # ICU: metindeki tek kesme isareti tirnak sayilmasin diye ikilenmez
        # (l10n.yaml use-escaping kapali).
        arb[k] = d.get(k, '')
        h = holders(en[k])
        if lang == 'en' and h:
            arb['@' + k] = {'placeholders': {x: {'type': 'int' if x == 'days' else 'String'} for x in h}}
    (out / f'app_{lang}.arb').write_text(json.dumps(arb, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
sys.exit(bad)
