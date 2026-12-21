import re, sys
# usage: parse_field.py <ui.xml> <index>   -> "x y" لأي حقل إدخال (EditText)
# بنختار بالترتيب لأن حقول الدخول بتتحرك مع الكيبورد والتصميم، والإحداثيات
# الثابتة كانت بتضرب في الفراغ.
path = sys.argv[1]
idx = int(sys.argv[2]) if len(sys.argv) > 2 else 0
try:
    xml = open(path, encoding='utf-8', errors='replace').read()
except Exception:
    print('160 353'); sys.exit(0)
nodes = re.findall(r'<node[^>]*>', xml)
fields = []
for n in nodes:
    cls = re.search(r'class="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not cls or not b:
        continue
    if 'EditText' not in cls.group(1):
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    if x2 <= x1 or y2 <= y1:
        continue
    fields.append(((x1 + x2) // 2, (y1 + y2) // 2))
if idx < len(fields):
    print(*fields[idx])
else:
    print('160 353')
