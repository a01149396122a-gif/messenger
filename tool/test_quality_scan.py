import glob, re, os, json, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

DEAD = re.compile(r'\bexpect(?:Later)?\s*\(')
TEST = re.compile(r'\btest(?:Widgets)?\s*\(')
ACTION = re.compile(r'\b(await\s+tester\.(?:tap|pump|pumpWidget|drag|enterText|longPress)|await\s+\w+\.(?:send|mark|load|save|retry|clear)|StreamController|\.add\()')
EVENT = re.compile(r'StreamController|Stream<|emit\(|addStream|watchMessages|messageChanges|chatListChanges|reconnections')

def strip_comments(src):
    src = re.sub(r'/\*.*?\*/', '', src, flags=re.S)
    src = re.sub(r'//[^\n]*', '', src)
    return src


def classify(path):
    src = strip_comments(open(path, encoding='utf-8', errors='ignore').read())
    tests = len(TEST.findall(src))
    expects = len(DEAD.findall(src))
    # ملف مساعدة (فيه helper/imports بس) مش «تست ميت»: الميت = فيه test()
    # ومفيش ولا expect.
    if tests == 0:
        return 'support', tests, expects
    if expects == 0:
        return 'dead', tests, expects
    has_event = bool(EVENT.search(src))
    has_action = bool(ACTION.search(src))
    if has_event and has_action:
        return 'behavior+events', tests, expects
    if has_action:
        return 'behavior', tests, expects
    if 'pumpWidget' in src or 'pump(' in src:
        # بيرسم الشاشة وبيتفرج عليها من غير أي فعل: بيأكد شكل، مش سلوك.
        return 'render-only', tests, expects
    # بيأكد قيم/ثوابت من غير أي فعل أو حدث
    return 'data', tests, expects

def main():
    files = sorted(glob.glob(os.path.join(ROOT, 'test', '**', '*.dart'), recursive=True))
    rows = []
    for f in files:
        kind, tests, expects = classify(f)
        rows.append({'file': os.path.relpath(f, ROOT), 'kind': kind,
                     'tests': tests, 'expects': expects})
    from collections import Counter
    c = Counter(r['kind'] for r in rows)
    total_tests = sum(r['tests'] for r in rows)
    out = {'files': len(rows), 'tests': total_tests, 'kinds': dict(c)}
    if len(sys.argv) > 1 and sys.argv[1] == '--list':
        for kind in ('dead', 'data'):
            out[kind] = [r['file'] for r in rows if r['kind'] == kind]
    if len(sys.argv) > 1 and sys.argv[1] == '--json':
        print(json.dumps(out, ensure_ascii=False, indent=1))
        return
    print(f"files={len(rows)} tests={total_tests}")
    for k, v in c.most_common():
        print(f"  {k}: {v}")
    for kind in ('dead', 'data'):
        print(f"\n== {kind} ==")
        for r in rows:
            if r['kind'] == kind:
                print(f"  {r['file']}  (tests={r['tests']}, expects={r['expects']})")

main()
