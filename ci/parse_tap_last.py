import re, sys
# usage: parse_tap_last.py <ui.xml> <substring> [<substring> ...]
# بيرجّع آخر عنصر مطابق — شاشة الدخول فيها «دخول» مرتين (تاب فوق وزر تحت)،
# والدوس لازم يبقى على الزر اللي تحت.
path = sys.argv[1]
wants = sys.argv[2:] or ['دخول']
try:
    xml = open(path, encoding='utf-8', errors='replace').read()
except Exception:
    print('160 484'); sys.exit(0)
nodes = re.findall(r'<node[^>]*>', xml)
hit = None
for n in nodes:
    t = re.search(r'text="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not t or not b:
        continue
    if any(w in t.group(1) for w in wants):
        hit = b.groups()
if hit:
    x1, y1, x2, y2 = map(int, hit)
    print((x1 + x2) // 2, (y1 + y2) // 2)
else:
    print('160 484')
