import re, sys
# usage: parse_tap_last.py <ui.xml> <label> [<label> ...]
# بيرجّع آخر عنصر مطابق **وقابل للدوس**، ويفضّل المطابقة الكاملة على
# الاحتواء. شاشة الدخول فيها: «الدخول بجوجل» (زر فوق)، «دخول» (تاب، مش
# قابل للدوس)، و«دخول» (الزر المطلوب تحت). المطابقة بالاحتواء كانت بتختار
# «الدخول بجوجل» وتفتح حوار جوجل — فالترتيب: تطابق كامل ← احتواء بدون
# «جوجل»، والأخير (الأوطى على الشاشة) هو الزر.
path = sys.argv[1]
wants = sys.argv[2:] or ['دخول']
try:
    xml = open(path, encoding='utf-8', errors='replace').read()
except Exception:
    print('160 484')
    sys.exit(0)

exact_click, exact_any, loose_click, loose_any = [], [], [], []
for n in re.findall(r'<node[^>]*>', xml):
    t = re.search(r'text="([^"]*)"', n)
    d = re.search(r'content-desc="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    clk = re.search(r'clickable="(true|false)"', n)
    if not b:
        continue
    text = (t.group(1) if t else '').strip()
    desc = (d.group(1) if d else '').strip()
    labels = [x for x in (text, desc) if x]
    if not labels:
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    if x2 <= x1 or y2 <= y1:
        continue
    xy = ((x1 + x2) // 2, (y1 + y2) // 2)
    clickable = bool(clk and clk.group(1) == 'true')
    for label in labels:
        if label in wants:
            (exact_click if clickable else exact_any).append(xy)
        elif any(w in label for w in wants) and 'جوجل' not in label:
            (loose_click if clickable else loose_any).append(xy)

for bucket in (exact_click, exact_any, loose_click, loose_any):
    if bucket:
        x, y = bucket[-1]
        print(x, y)
        sys.exit(0)
print('160 484')
