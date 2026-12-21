import re, sys
# usage: parse_tap_last.py <ui.xml> <substring> [<substring> ...]
# بيرجّع آخر عنصر مطابق **وقابل للدوس**. شاشة الدخول فيها «دخول» مرتين:
# تاب فوق (غير قابل للدوس) وزر تحت (قابل للدوس) — وده اللي لازم يتداس.
path = sys.argv[1]
wants = sys.argv[2:] or ['دخول']
try:
    xml = open(path, encoding='utf-8', errors='replace').read()
except Exception:
    print('160 484')
    sys.exit(0)
nodes = re.findall(r'<node[^>]*>', xml)
all_hits = []
click_hits = []
for n in nodes:
    t = re.search(r'text="([^"]*)"', n)
    d = re.search(r'content-desc="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    clk = re.search(r'clickable="(true|false)"', n)
    if not b:
        continue
    label = ((t.group(1) if t else '') + ' ' + (d.group(1) if d else '')).strip()
    if not label:
        continue
    if not any(w in label for w in wants):
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    if x2 <= x1 or y2 <= y1:
        continue
    xy = ((x1 + x2) // 2, (y1 + y2) // 2)
    all_hits.append(xy)
    if clk and clk.group(1) == 'true':
        click_hits.append(xy)
pick = click_hits[-1] if click_hits else (all_hits[-1] if all_hits else None)
if pick:
    print(*pick)
else:
    print('160 484')
