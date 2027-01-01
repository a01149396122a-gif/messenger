import glob, re, os, json, sys, html

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

DEAD = re.compile(r'\bexpect(?:Later)?\s*\(')
TEST = re.compile(r'\btest(?:Widgets)?\s*\(')
# ⚠️ تحفّظ معروف: ACTION بيلقط `.add(` كمان، فأي ملف بيانات بينادي List.add
# بيتصنّف «سلوك»، ورقم «الملفات اللي بتفحص فعلًا» بيبان أحسن من الحقيقة.
# مقصود نسيبها كده دلوقتي (تغييرها بيفتح شغل استثناءات كبير)، والاعتماد يبقى
# على تدقيق الملفات نفسها مش على التصنيف.
ACTION = re.compile(r'\b(await\s+tester\.(?:tap|pump|pumpWidget|drag|enterText|longPress)|await\s+\w+\.(?:send|mark|load|save|retry|clear)|StreamController|\.add\()')
EVENT = re.compile(r'StreamController|Stream<|emit\(|addStream|watchMessages|messageChanges|chatListChanges|reconnections')
# سبب مقبول مكتوب **جوه ملف التست نفسه**:
#   // test-quality: <السبب>
# الملف بيتقرا خام قبل شيل التعليقات، لأن السطر ده تعليق أصلًا.
REASON = re.compile(r'^\s*//\s*test-quality:\s*(\S.*?)\s*$', re.M)


def in_file_reason(path):
    try:
        src = open(path, encoding='utf-8', errors='ignore').read()
    except OSError:
        return ''
    m = REASON.search(src)
    return m.group(1).strip() if m else ''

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

def write_step_summary(title, lines):
    summary_path = os.environ.get('GITHUB_STEP_SUMMARY')
    if not summary_path:
        return
    with open(summary_path, 'a', encoding='utf-8') as summary:
        summary.write('## ' + title + '\n\n' + '\n'.join(lines) + '\n')


def main():
    files = sorted(glob.glob(os.path.join(ROOT, 'test', '**', '*.dart'), recursive=True))
    rows = []
    for f in files:
        kind, tests, expects = classify(f)
        rows.append({'file': os.path.relpath(f, ROOT), 'kind': kind,
                     'tests': tests, 'expects': expects,
                     'reason': in_file_reason(f)})
    from collections import Counter
    c = Counter(r['kind'] for r in rows)
    total_tests = sum(r['tests'] for r in rows)
    out = {'files': len(rows), 'tests': total_tests, 'kinds': dict(c)}
    # المخرجات المكنيّة لازم تحتوي dead/data دايمًا: الـworkflow بيقراهم من
    # --json. من غير السطر ده الفحصين بيعدّوا على طول من غير ما يفحصوا حاجة
    # (حصل مرتين: النسخة الأصلية ونسخة مراجعة جيمناي).
    if len(sys.argv) > 1 and sys.argv[1] in ('--json', '--list'):
        for kind in ('dead', 'data'):
            out[kind] = [r['file'] for r in rows if r['kind'] == kind]
        # سبب مكتوب جوه الملف بيغني عن سطر في test_quality_exceptions.txt
        out['reasons'] = {r['file']: r['reason'] for r in rows if r['kind'] == 'data' and r['reason']}
    if len(sys.argv) > 1 and sys.argv[1] == '--json':
        print(json.dumps(out, ensure_ascii=False, indent=1))
        write_step_summary('Test-quality scan', [
            f"Files scanned: {len(rows)}; tests found: {total_tests}.",
            'Classification counts: ' + ', '.join(f'{kind}={count}' for kind, count in c.most_common()) + '.',
            f"Dead test files: {len(out.get('dead', []))}; data-only files: {len(out.get('data', []))}.",
        ])
        return
    print(f"files={len(rows)} tests={total_tests}")
    for k, v in c.most_common():
        print(f"  {k}: {v}")
    for kind in ('dead', 'data'):
        print(f"\n== {kind} ==")
        for r in rows:
            if r['kind'] == kind:
                print(f"  {r['file']}  (tests={r['tests']}, expects={r['expects']})")

if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        message = f"FAIL: test quality scan failed: {type(exc).__name__}: {exc}"
        print(message)
        escaped = message.replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A')
        print(f"::error title=Test-quality scan::{escaped}")
        write_step_summary('Test-quality scan failed', [html.escape(message, quote=False)])
        raise SystemExit(1)
