#!/usr/bin/env python3
"""زاحف الشاشات: بيدوس كل زرار وكل إيماءة، بيصوّر، ويفشل لو الزرار ميّت.

ليه ده موجود
------------
عبدالله بيشتكي إن نفس العيوب بترجع وإن فيه «أزرار زينة» بتدوس ومفيش حاجة
بتحصل. التستات اللي عندنا widget tests بتتأكد إن الـwidget موجود، مش إن
الضغطة عملت حاجة. الزاحف ده بيشتغل على التطبيق الحقيقي على المحاكي، وبيسأل
سؤال واحد: **لما أدوس، الشاشة بتتغيّر ولا لأ؟**

إزاي بيشتغل
----------
1. بيقرا شجرة الـUI (uiautomator) وبيطلع منها بصمة للشاشة.
2. لكل عنصر قابل للدوس/اللمس المطوّل/السحب: بيدوسه، بيستنى، بياخد بصمة
   جديدة + لقطة. لو البصمة واللقطة ما اتغيّرش خالص → الزرار **ميّت**.
3. الشاشات الجديدة بتتضاف لطابور الاستكشاف (BFS) لحد ما مفيش جديد.
4. التطبيق اللي وقع، أو اللي خرج من المقدمة، أو ظهرت رسالة كراش → عيب فورًا.

المخرجات (كلها artifacts، بترفع قبل أي لوج):
  qa-report/report.json      كل خطوة: الشاشة، العنصر، النتيجة
  qa-report/report.md        ملخص مرتب بالأثر
  qa-report/shots/*.png      لقطة قبل/بعد لكل عنصر
  qa-report/index.html       معرض بلقطات يتفتح من غير أي حاجة

الاستخدام:
  python3 qa/android/crawl_all.py --out qa-report [--strict] [--max-screens 40]
                                  [--dead-baseline qa/baseline/dead_controls.json]

`--strict` (الافتراضي في البوابة): يخرج بكود 1 لو فيه عيب جديد مش في
البيسلاين. من غير `--strict`: بيخرج 0 وبيعمل التقرير بس.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import time
from collections import deque

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import qa_common as q  # noqa: E402

MAX_STEPS_PER_SCREEN = 60
SETTLE = 1.2          # ثانية بعد كل ضغطة قبل ما نقرا الشاشة
SETTLE_LONG = 2.5     # للمكالمات والشيتس اللي بتفتح ببطء


# ---------- استثناءات معروفة (مش عيوب منتج) ----------
#
# من غير القوايم دي التقرير بيطلع ١٣ «عيب» منهم ١١ ضوضاء، وأي حد يقراه
# بيفقد الثقة في التقرير كله. كل سطر هنا له سبب، والسبب مش «مزعج».
# قيم تُكتب في الحقول قبل الحكم على أي زرار.
# السبب: «ابعت الكود» و«إنشاء حساب» بيرفضوا بهدوء لو الحقول فاضية، فالزاحف
# كان بيحسبهم أزرار ميتة. الحكم على زرار معتمد على مدخلات لازم يكون بعد
# ما المدخلات تتكتب.
FILL_VALUES = (
    "qa.test@example.com", "QaPass!2026", "qatester", "QA Test", "123456",
)

IGNORE_DEAD_CONTROL = (
    # الدوس على خانة كتابة مش المفروض يغيّر الشاشة — بيفتح الكيبورد بس.
    "android.widget.EditText",
    # سحب قايمة مش بيغيّر شجرة الـUI لما المحتوى نفسه ميتحركش.
    "android.widget.ScrollView",
    # إظهار/إخفاء كلمة السر بيغيّر حروف الحقل، والـsignature مبني على
    # النص والأوصاف مش على نوع الحقل — فبيبان «مفيش تغيير» وهو غلط.
    "إظهار كلمة السر",
    "إخفاء كلمة السر",
)
IGNORE_LEFT_APP = (
    # الدخول بجوجل بيفتح خدمات جوجل بلاي — ده السلوك الصح مش خروج من التطبيق.
    "الدخول بجوجل",
)


class Crawler:
    def __init__(self, out: str, max_screens: int = 40):
        self.out = out
        self.shots = os.path.join(out, "shots")
        os.makedirs(self.shots, exist_ok=True)
        self.max_screens = max_screens
        self.steps: list[dict] = []
        self.defects: list[dict] = []
        self.visited: dict[str, str] = {}   # signature -> اسم الشاشة
        self.n = 0
        self.step_no = 0

    # ---------- أدوات ----------
    def shot(self, tag: str) -> str | None:
        self.n += 1
        path = os.path.join(self.shots, f"{self.n:04d}-{tag}.png")
        q.screencap(path)
        return path if os.path.exists(path) else None

    def defect(self, kind: str, label: str, screen: str, detail: str, before: str | None = None,
               after: str | None = None) -> None:
        self.defects.append({
            "kind": kind, "label": label, "screen": screen,
            "detail": detail, "before": before, "after": after,
        })
        print(f"DEFECT [{kind}] {screen} :: {label} :: {detail}", flush=True)

    def read(self):
        xml, nodes = q.dump_tree()
        return xml, nodes, q.screen_signature(nodes)

    def wait_settled(self, sig: str, seconds: float = SETTLE, tries: int = 6):
        """بيستنى لحد ما الشاشة تثبت (بصمة متكررة مرتين)."""
        last, same = sig, 0
        deadline = time.time() + seconds * tries
        nodes: list[q.Node] = []
        while time.time() < deadline:
            time.sleep(seconds / 2)
            xml, nodes, sig2 = self.read()
            if sig2 == last:
                same += 1
                if same >= 2:
                    return nodes, sig2
            else:
                same = 0
                last = sig2
        return nodes, last

    def in_app(self) -> bool:
        fg = q.foreground_package()
        return fg == q.PKG or fg == ""

    def recover(self) -> bool:
        """بيرجّع التطبيق للمقدمة بعد أي انحراف. بيرجع False لو مش قادر."""
        for _ in range(4):
            if self.in_app() and q.app_alive():
                return True
            if not q.app_alive():
                q.adb("shell", f"am start -n {q.PKG}/.MainActivity", timeout=40)
                time.sleep(4)
            else:
                q.adb("shell", f"am start -n {q.PKG}/.MainActivity", timeout=40)
                time.sleep(3)
        return self.in_app() and q.app_alive()

    def return_to(self, sig: str, nodes: list[q.Node], depth: int = 6) -> bool:
        """يرجع لنفس الشاشة بالضغط على Back. False لو ضاع الطريق."""
        for _ in range(depth):
            if q.screen_signature(nodes) == sig:
                return True
            q.back()
            time.sleep(1.0)
            if not self.in_app():
                q.adb("shell", f"am start -n {q.PKG}/.MainActivity", timeout=40)
                time.sleep(3)
            xml, nodes, s2 = self.read()
            if s2 == sig:
                return True
        return False

    def fill_fields(self, nodes: list[q.Node]) -> int:
        """يكتب قيمة في كل حقل نصي ظاهر، عشان الأزرار اللي بتعتمد على مدخلات
        تتحكم على سلوكها الحقيقي مش على رفض «الحقل فاضي»."""
        fields = [n for n in nodes if n.cls.endswith("EditText") and n.center]
        for i, f in enumerate(fields):
            val = FILL_VALUES[min(i, len(FILL_VALUES) - 1)]
            x, y = f.center  # type: ignore[misc]
            q.tap(x, y)
            time.sleep(0.6)
            q.adb("shell", f"input text '{val}'", timeout=30)
            time.sleep(0.3)
            q.back()
            time.sleep(0.4)
        return len(fields)

    # ---------- الاستكشاف ----------
    def explore(self) -> None:
        xml, nodes, sig = self.read()
        if not nodes:
            self.defect("no-ui", "-", "startup", "شجرة الـUI فاضية — التطبيق مش ظاهر")
            return
        queue: deque[tuple[str, list[q.Node]]] = deque([(sig, nodes)])
        self.visited[sig] = f"screen-{len(self.visited) + 1}"
        name = self.visited[sig]

        while queue and len(self.visited) <= self.max_screens:
            sig, nodes = queue.popleft()
            name = self.visited.get(sig, "?")
            targets = [n for n in nodes if n.action != "none" and n.center]
            # نستبعد عناصر شريط الحالة والنافيجيشن بار
            targets = [n for n in targets if n.bounds and n.bounds[1] > 40]
            targets = targets[:MAX_STEPS_PER_SCREEN]
            print(f"== {name} ({sig}) targets={len(targets)}", flush=True)
            self.shot(f"{name}-enter")

            # الحقول الأول: زرار «ابعت الكود»/«إنشاء حساب» مش هيبان ميّت لمجرد
            # إن الحقل فاضي. بنكتب بعدين بنقرا الشجرة من جديد.
            if any(n.cls.endswith("EditText") for n in nodes):
                filled = self.fill_fields(nodes)
                if filled:
                    xml, nodes, sig_f = self.read()
                    self.shot(f"{name}-filled")
                    targets = [n for n in nodes if n.action != "none" and n.center]
                    targets = [n for n in targets if n.bounds and n.bounds[1] > 40]
                    targets = targets[:MAX_STEPS_PER_SCREEN]
                    print(f"   filled {filled} fields -> targets={len(targets)}", flush=True)

            for node in targets:
                self.step_no += 1
                x, y = node.center  # type: ignore[misc]
                label = node.label[:60]
                before_png = self.shot(f"{name}-{self.step_no:03d}-before")
                xml_b, nodes_b, sig_b = self.read()

                if node.action == "swipe":
                    w, h = q.screen_size()
                    q.swipe(x, int(h * 0.75), x, int(h * 0.30), 300)
                elif node.action == "long":
                    q.long_press(x, y)
                else:
                    q.tap(x, y)

                nodes_after, sig_after = self.wait_settled(sig_b, SETTLE_LONG if node.action == "long" else SETTLE)
                after_png = self.shot(f"{name}-{self.step_no:03d}-after")

                crash = q.crash_dialog(nodes_after)
                alive = q.app_alive()
                if crash:
                    self.defect("crash", label, name,
                                "رسالة كراش/عدم استجابة بعد الضغط", before_png, after_png)
                    self.recover()
                    continue
                if not alive:
                    self.defect("crash", label, name,
                                "التطبيق اتقفل بعد الضغط (process died)", before_png, after_png)
                    self.recover()
                    continue

                changed = sig_after != sig_b or (before_png and after_png and
                                                 open(before_png, "rb").read() != open(after_png, "rb").read())
                if not changed and any(k in label for k in IGNORE_DEAD_CONTROL):
                    # استثناء معروف: بنسجّله في الخطوات، مش في العيوب.
                    pass
                elif not changed:
                    self.defect("dead-control", label, name,
                                f"الضغط على «{label}» ({node.action}) ما غيّرش الشاشة ولا رسم",
                                before_png, after_png)
                elif not self.in_app():
                    # خرج من التطبيق (متصفح، متجر، لوحة مفاتيح…) — ده سلوك مشروع، بنسجله ونرجع
                    if any(k in label for k in IGNORE_LEFT_APP):
                        q.back()
                        time.sleep(1.5)
                        continue
                    self.defect("left-app", label, name,
                                f"«{label}» فتح تطبيق تاني ({q.foreground_package()})", before_png, after_png)
                    q.back()
                    time.sleep(1.5)

                self.steps.append({
                    "step": self.step_no, "screen": name, "label": label,
                    "action": node.action, "bounds": node.bounds,
                    "changed": bool(changed), "sig_before": sig_b, "sig_after": sig_after,
                    "before": before_png, "after": after_png,
                })

                if changed and sig_after not in self.visited and len(self.visited) < self.max_screens:
                    self.visited[sig_after] = f"screen-{len(self.visited) + 1}"
                    queue.append((sig_after, nodes_after))
                    print(f"   + new screen {self.visited[sig_after]}", flush=True)

                # نرجع لنفس الشاشة قبل العنصر اللي بعده
                if sig_after != sig_b:
                    if not self.return_to(sig_b, nodes_after):
                        if not self.recover():
                            self.defect("lost", label, name, "مقدرتش أرجع للتطبيق بعد الضغط")
                            return
                        xml_b2, nodes_b2, sig_b2 = self.read()
                        if sig_b2 != sig_b:
                            print("   ~ lost position, continue from current screen", flush=True)
                            break

    # ---------- التقرير ----------
    def write_report(self) -> dict:
        by_kind: dict[str, int] = {}
        for d in self.defects:
            by_kind[d["kind"]] = by_kind.get(d["kind"], 0) + 1
        report = {
            "generated_at": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
            "package": q.PKG,
            "screens": len(self.visited),
            "steps": len(self.steps),
            "counts": by_kind,
            "defects": self.defects,
            "screens_map": self.visited,
        }
        with open(os.path.join(self.out, "report.json"), "w", encoding="utf-8") as f:
            json.dump(report, f, ensure_ascii=False, indent=1)

        lines = ["# تقرير الزحف على التطبيق", "",
                 f"شاشات: **{len(self.visited)}** · خطوات: **{len(self.steps)}** · عيوب: **{len(self.defects)}**", ""]
        for kind, n in sorted(by_kind.items(), key=lambda kv: -kv[1]):
            lines.append(f"- {kind}: {n}")
        lines += ["", "## العيوب", ""]
        for i, d in enumerate(self.defects, 1):
            lines.append(f"{i}. **{d['kind']}** — {d['screen']} — «{d['label']}» — {d['detail']}")
            if d.get("before"):
                lines.append(f"   - قبل: `{os.path.relpath(d['before'], self.out)}`")
            if d.get("after"):
                lines.append(f"   - بعد: `{os.path.relpath(d['after'], self.out)}`")
        with open(os.path.join(self.out, "report.md"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")

        html = ["<!doctype html><meta charset=utf-8><title>QA crawl</title>",
                "<style>body{font-family:system-ui;background:#0b1012;color:#e6e6e6;margin:24px}"
                "figure{display:inline-block;margin:6px;width:300px}img{width:100%;border:1px solid #333}"
                "figcaption{font-size:12px;direction:rtl;color:#bbb}</style>",
                f"<h1>QA crawl — {len(self.defects)} عيوب / {len(self.steps)} خطوة</h1>"]
        for d in self.defects:
            html.append(f"<h3>{d['kind']} — {d['screen']} — {d['label']}</h3><p>{d['detail']}</p>")
            for tag, p in (("قبل", d.get("before")), ("بعد", d.get("after"))):
                if p and os.path.exists(p):
                    html.append(f"<figure><img src='shots/{os.path.basename(p)}'>"
                                f"<figcaption>{tag}: {os.path.basename(p)}</figcaption></figure>")
        with open(os.path.join(self.out, "index.html"), "w", encoding="utf-8") as f:
            f.write("\n".join(html))
        return report


def probe_signup_tab(c: "Crawler") -> None:
    """تاب «إنشاء حساب» في شاشة الدخول: لازم يبدّل الفورم لتسجيل (٥ حقول).

    العيب اللي بنتحقق منه: الدوس عليه ما غيّرش ولا بكسل على ٣٥٠. لو الفورم
    فعلاً مش بيتبدل، ده P0 — زرار أساسي في شاشة الدخول ميّت. ولو بيتبدل،
    يبقى الزحف كان بيصوّر بسرعة أو داس على مكان غلط، والمشكلة في الهارنس.
    """
    _, nodes, sig = c.read()
    target = next((n for n in nodes if "إنشاء حساب" in n.label and n.center), None)
    if target is None:
        print("SIGNUP|skip|مفيش تاب «إنشاء حساب» على الشاشة", flush=True)
        return
    before = c.shot("signup-tab-before")
    x, y = target.center  # type: ignore[misc]
    q.tap(x, y)
    # ٢ ثانية قبل الحكم: التبديل ممكن يكون بعد فريم أو اتنين.
    time.sleep(2.0)
    _, nodes2, sig2 = c.read()
    after = c.shot("signup-tab-after")
    fields = sum(1 for n in nodes2 if n.cls.endswith("EditText"))
    changed = bool(
        sig2 != sig
        or (before and after and open(before, "rb").read() != open(after, "rb").read())
    )
    verdict = "OK" if (changed and fields >= 5) else "FAIL"
    print(f"SIGNUP|{verdict}|changed={changed}|fields={fields}", flush=True)
    if verdict == "FAIL":
        c.defect(
            "dead-signup-tab", "إنشاء حساب", "login",
            f"تاب «إنشاء حساب» ما بدّلش الفورم (changed={changed}، حقول={fields} بدل ٥)",
            before, after,
        )


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="qa-report")
    ap.add_argument("--strict", action="store_true")
    ap.add_argument("--max-screens", type=int, default=40)
    ap.add_argument("--dead-baseline", default="qa/baseline/dead_controls.json")
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    c = Crawler(args.out, args.max_screens)
    if not q.app_alive():
        q.adb("shell", f"am start -n {q.PKG}/.MainActivity", timeout=60)
        time.sleep(8)
    if not c.recover():
        c.defect("not-running", "-", "startup", "التطبيق مش بيشتغل أصلًا على المحطة دي")
    else:
        probe_signup_tab(c)
        if not c.recover():
            c.defect("not-running", "-", "after-signup-probe", "التطبيق مش رجع بعد فحص تاب التسجيل")
        else:
            c.explore()
    report = c.write_report()
    print(json.dumps(report["counts"], ensure_ascii=False))

    if not args.strict:
        return 0
    known = set()
    if os.path.exists(args.dead_baseline):
        try:
            known = {(d.get("screen", ""), d.get("label", "")) for d in
                     json.load(open(args.dead_baseline, encoding="utf-8")).get("dead", [])}
        except Exception:
            known = set()
    new = [d for d in c.defects
           if d["kind"] in ("dead-control", "crash", "no-ui", "not-running")
           and (d["screen"], d["label"]) not in known]
    if new:
        print(f"::error::QA: {len(new)} عيب جديد مش في البيسلاين", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
