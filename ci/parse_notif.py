import json
import re
import sys

# usage: parse_notif.py <dumpsys-notification.txt> <marker>
# prints JSON about the app's notifications; exit 2 when the marker is absent.

path, marker = sys.argv[1], sys.argv[2]
try:
    txt = open(path, encoding='utf-8', errors='replace').read()
except Exception:
    print(json.dumps({'error': 'unreadable'}))
    sys.exit(1)

starts = [m.start() for m in re.finditer(r'(?m)^\s*NotificationRecord\(', txt)]
blocks = []
for i, s in enumerate(starts):
    e = starts[i + 1] if i + 1 < len(starts) else len(txt)
    blocks.append(txt[s:e])

app_blocks = [b for b in blocks if 'pkg=com.abdullah.messenger' in b]
hit = [b for b in app_blocks if marker in b]

out = {'app_notifications': len(app_blocks), 'match': len(hit)}
if hit:
    b = hit[0]

    def g(pat, default=None):
        m = re.search(pat, b)
        return m.group(1) if m else default

    out.update({
        'when': int(g(r'when=(\d+)', '0') or 0),
        'channel': g(r'channel=([^\s]+)'),
        'importance': g(r'importance=(\d+)'),
        'number': g(r'\bnumber=(\d+)'),
        'groupKey': g(r'groupKey=([^\n]*)'),
        'title': g(r'android\.title=String \((.*)\)'),
        'text': g(r'android\.text=String \((.*)\)'),
        'bigText': g(r'android\.bigText=String \((.*)\)'),
        'flags': g(r'\bflags=(0x[0-9a-f]+)'),
        'recordSound': g(r'\bsound=([^\s]+)'),
        'recordVibrate': g(r'\bvibrate=([^\s]+)'),
        'channelImportance': g(r'mImportance=(\d+)'),
        'channelSound': g(r'mSound=(\S+?)[,}]'),
        'channelVibrationEnabled': g(r'mVibrationEnabled=(true|false)'),
        'channelVibrationPattern': g(r'mVibration=(null|\{[^}]*\})'),
        'channelShowBadge': g(r'mShowBadge=(true|false)'),
        'channelLocked': g(r'mUserLockedFields=(\d+)'),
        'bubble': g(r'channel=([^\s]+).*?mAllowBubbles=(-?\d+)'),
    })
print(json.dumps(out, ensure_ascii=False))
sys.exit(0 if hit else 2)
