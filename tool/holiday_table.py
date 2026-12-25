"""Resmî tatil tablosunu üretir: lib/engine/holidays.dart
Kullanım: pip install holidays && python3 tool/holiday_table.py
Yalnızca bütün ülkede geçerli olan resmî tatiller; hafta sonları yazılmaz.
Dinî günlerin ileri yılları tahminidir."""
import datetime, re, holidays
FIRST, LAST = 2026, 2035
src = open('lib/engine/money.dart', encoding='utf-8').read()
codes = set(re.findall(r"'([A-Z]{2})': '[A-Z]{3}'", src))
codes |= set(re.findall(r"'([A-Z]{2})'", src.split('_euro = [')[1].split('];')[0]))
sub = {'GB': 'ENG'}
friday = {'SA', 'QA', 'KW', 'BH', 'OM', 'JO', 'EG', 'IL'}
epoch = datetime.date(1970, 1, 1)
rows, missing = [], []
for c in sorted(codes):
    try:
        h = holidays.country_holidays(c, subdiv=sub.get(c), years=range(FIRST, LAST + 1))
    except NotImplementedError:
        missing.append(c); continue
    off = (4, 5) if c in friday else (5, 6)
    days = sorted((d - epoch).days for d in h if d.weekday() not in off and FIRST <= d.year <= LAST)
    prev, out = (datetime.date(FIRST, 1, 1) - epoch).days, []
    for d in days:
        out.append(str(d - prev)); prev = d
    rows.append(f"  '{c}': '{' '.join(out)}',")
with open('lib/engine/holidays.dart', 'w') as f:
    f.write(f"""// tool/holiday_table.py üretir; elle değiştirme.
// {FIRST}-{LAST} arası hafta içine gelen resmî tatiller: her sayı bir öncekinden
// kaç gün sonra olduğudur. Dinî günlerin ileri yılları tahminidir.
import 'day.dart';

final Map<String, Set<Day>> _parsed = {{}};

Set<Day> holidaysOf(String country) => _parsed[country] ??= _parse(country);

Set<Day> _parse(String country) {{
  var day = Day({FIRST}, 1, 1);
  return {{
    for (final step in (_steps[country] ?? '').split(' '))
      if (step.isNotEmpty) day = day.addDays(int.parse(step)),
  }};
}}

const Map<String, String> _steps = {{
""" + '\n'.join(rows) + '\n};\n')
print(len(rows), 'ülke; yok:', missing)
