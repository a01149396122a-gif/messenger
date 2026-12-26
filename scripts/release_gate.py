#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""بوابة النشر: بتمنع بناء ناقص إنه يتنشر.

الحكاية: بناء ٢٥٤ كاد ينشر وهو ناقص شغل موجود في ٢٥٣ (إصلاحات مكالمات وملكية
مجموعات)، والكشف حصل بالصدفة وباليد. البوابة دي بتعمل الفحصين آليًا:

  ١) رموز الميزات — كل رمز في scripts/release_gate_symbols.txt لازم يكون موجود
     في شجرة المصدر. الرموز دي بتميّز ميزات اتعملت؛ غياب رمز = الميزة رجعت
     لورا (نفس اللي حصل: callDurationFor و endStatusForSide و p_heir اختفوا).
  ٢) السلاسل العربية — كل سلسلة عربية في الباندل اللايف السابق (main.dart.js)
     لازم تكون موجودة في الباندل الجديد. سلسلة ناقصة = نص/شاشة اختفت، إلا لو
     فيه سطر استثناء مكتوب فيه السبب في scripts/release_gate_exceptions.txt.

أي فحص بيفشل ⇒ exit code غير صفر. مفيش نشر.

الاستخدام:
  python3 scripts/release_gate.py --new-bundle build/web/main.dart.js
  python3 scripts/release_gate.py --new-bundle build/web/main.dart.js \\
      --previous-bundle /tmp/live-main.dart.js --previous-label "live build 253"
  python3 scripts/release_gate.py --skip-strings      # فحص الرموز بس (سريع)
  python3 scripts/release_gate.py --list-strings      # يطبع السلاسل المستخرجة

كل المسارات نسبية لجذر الريبو (--source-root).
"""

from __future__ import annotations

import argparse
import hashlib
import os
import re
import sys
import unicodedata
import urllib.error
import urllib.request

LIVE_BUNDLE_URL = "https://a01149396122a-gif.github.io/messenger-web/main.dart.js"
LIVE_VERSION_URL = "https://a01149396122a-gif.github.io/messenger-web/version.json"

# جذور البحث عن الرموز: Dart + SQL (أسماء دوال الـRPC زي p_heir و leave_chat)
# + Kotlin (جسر الإشعارات) + الويب.
SYMBOL_ROOTS = ("lib", "supabase", "android", "web")

SKIP_DIRS = {".git", "build", ".dart_tool", "node_modules", ".idea", "Pods",
             ".gradle", "coverage", ".pub-cache"}
TEXT_EXT = {".dart", ".sql", ".kt", ".java", ".js", ".mjs", ".html", ".json",
            ".yaml", ".yml", ".md", ".gradle", ".kts", ".swift", ".xml",
            ".txt", ".sh", ".py", ".ts", ".toml", ".properties", ""}

# أطول literal نعتبره نص واجهة. أطول من كده يبقى بلوك كود اتقرا غلط، ومش
# عايزينه يبقى سلسلة مطلوبة.
MAX_LITERAL = 1200

# ------------------------------------------------------------------ الباندل

_ARABIC_BLOCKS = (
    (0x0600, 0x06FF),  # عربي أساسي
    (0x0750, 0x077F),  # عربي تكميلي
    (0x08A0, 0x08FF),  # عربي ممتد-أ
    (0xFB50, 0xFDFF),  # أشكال عرض-أ
    (0xFE70, 0xFEFF),  # أشكال عرض-ب
)


def _is_arabic(ch: str) -> bool:
    o = ord(ch)
    return any(lo <= o <= hi for lo, hi in _ARABIC_BLOCKS)


def _is_arabic_letter(ch: str) -> bool:
    """حرف عربي حقيقي — مش رقم ولا علامة ترقيم."""
    return _is_arabic(ch) and unicodedata.category(ch).startswith("L")


_SIMPLE_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "b": "\b", "f": "\f",
                   "v": "\v", "0": "\0", "\\": "\\", "'": "'", '"': '"',
                   "$": "$", "/": "/", "`": "`"}
_HEXDIGITS = set("0123456789abcdefABCDEF")


def _join_surrogates(parts: list[str]) -> str:
    """الايموجي في الباندل مكتوب \\uD83D\\uDE00 — لازم يتجمّع حرف واحد،
    والسيروجيت اليتيم (اللي ملوش قرين) بيتشال بدل ما يخبّط الطباعة."""
    text = "".join(parts)
    out = []
    i, n = 0, len(text)
    while i < n:
        o = ord(text[i])
        if 0xD800 <= o <= 0xDBFF and i + 1 < n and 0xDC00 <= ord(text[i + 1]) <= 0xDFFF:
            out.append(chr(0x10000 + ((o - 0xD800) << 10) + (ord(text[i + 1]) - 0xDC00)))
            i += 2
            continue
        if 0xD800 <= o <= 0xDFFF:
            i += 1
            continue
        out.append(text[i])
        i += 1
    return "".join(out)


def unescape_js(s: str) -> str:
    r"""فك ترميز \uXXXX و \xNN اللي dart2js بيكتب بيهم العربي في الباندل.

    المسح مرة واحدة من الشمال لليمين: `\\u0627` (باك سلاش حقيقي + u0627)
    لازم يطلع `\u0627` نصًّا، مش حرف عربي. عشان كده مش بنعمل replace متكرر.
    """
    out = []
    i, n = 0, len(s)
    while i < n:
        c = s[i]
        if c != "\\" or i + 1 >= n:
            out.append(c)
            i += 1
            continue
        nxt = s[i + 1]
        if nxt == "u":
            if i + 2 < n and s[i + 2] == "{":
                j = s.find("}", i + 3)
                if j != -1:
                    body = s[i + 3:j]
                    if body and all(h in _HEXDIGITS for h in body):
                        try:
                            out.append(chr(int(body, 16)))
                            i = j + 1
                            continue
                        except (ValueError, OverflowError):
                            pass
            else:
                body = s[i + 2:i + 6]
                if len(body) == 4 and all(h in _HEXDIGITS for h in body):
                    out.append(chr(int(body, 16)))
                    i += 6
                    continue
        elif nxt == "x":
            body = s[i + 2:i + 4]
            if len(body) == 2 and all(h in _HEXDIGITS for h in body):
                out.append(chr(int(body, 16)))
                i += 4
                continue
        elif nxt in _SIMPLE_ESCAPES:
            out.append(_SIMPLE_ESCAPES[nxt])
            i += 2
            continue
        # \u مش مكتمل أو escape غريب: نخلي الباك سلاش زي ما هو
        out.append(c)
        i += 1
    return _join_surrogates(out)


def iter_js_literals(src: str):
    """يمشي على الباندل ويرجّع محتوى كل literal نصي (بين " أو ' أو `).

    الباندل مضغوط فمفيش طريقة تعتمد على المسافات أو الأسماء؛ القارئ ده بيتعامل
    مع الـescapes (بيعدّيها ومش بيقفل على quote مهروب)، وبيقفل عند نهاية السطر
    لو الـliteral مفتوح (JS ما بتسمحش بسطر جديد جوه literal).
    """
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if c not in "\"'`":
            i += 1
            continue
        quote = c
        i += 1
        buf = []
        while i < n:
            ch = src[i]
            if ch == "\\":
                buf.append(src[i:i + 2])
                i += 2
                continue
            if ch == quote:
                i += 1
                break
            if ch == "\n":
                break
            buf.append(ch)
            i += 1
        yield "".join(buf)


# التطبيع: نفس النص ممكن يتكتب بـ«،» أو «,» وبـ«—» أو «-». الفرق في الترقيم
# مش فقدان ميزة، فبنوحّد قبل المقارنة. الأرقام العربية (٠١٢) مش بتتوحّد عن
# قصد: «١٢ رسالة» و«12 رسالة» اختلاف ظاهر للمستخدم.
_TRANSLATE = str.maketrans({
    "،": ",", "؛": ";", "؟": "?", "٪": "%", "٫": ".", "٬": ",",
    "—": "-", "–": "-", "−": "-", "ـ": None,
    "\u200e": None, "\u200f": None, "\u061c": None, "\u200b": None,
    "\u00a0": " ",
})


def normalize(text: str) -> str:
    return re.sub(r"\s+", " ", text.translate(_TRANSLATE)).strip()


def squeeze(text: str) -> str:
    return re.sub(r"\s+", "", text)


def extract_arabic_strings(bundle: str) -> list[str]:
    """كل السلاسل العربية في الباندل: من الـliterals بس، مفكوكة ومطبّعة.

    السلاسل اللي فيها استيفاء (`$x`) dart2js بيقسّمها لـliterals متجاورة،
    فبناخد كل جزء فيه حرفين عربيين على الأقل، والتكرار بيتشال.
    """
    found: dict[str, None] = {}
    for raw in iter_js_literals(bundle):
        if len(raw) > MAX_LITERAL:
            continue
        piece = normalize(unescape_js(raw))
        if sum(1 for c in piece if _is_arabic_letter(c)) >= 2:
            found[piece] = None
    return sorted(found)


def load_bundle(path: str | None, url: str | None, retries: int = 3) -> tuple[str, str]:
    if path:
        with open(path, "rb") as fh:
            return fh.read().decode("utf-8", "replace"), path
    if not url:
        raise RuntimeError("محتاج --previous-bundle أو --previous-url")
    last = ""
    for attempt in range(1, retries + 1):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "rasael-release-gate"})
            with urllib.request.urlopen(req, timeout=45) as resp:
                return resp.read().decode("utf-8", "replace"), url
        except (urllib.error.URLError, TimeoutError, OSError) as exc:  # noqa: PERF203
            last = str(exc)
            print(f"  محاولة {attempt}/{retries} لتحميل الباندل اللايف فشلت: {last}",
                  file=sys.stderr)
    raise RuntimeError(f"مش قادر أحمّل الباندل اللايف ({url}): {last}")


# ------------------------------------------------------------------- الرموز

def load_symbols(path: str) -> list[tuple[str, str]]:
    out = []
    with open(path, encoding="utf-8") as fh:
        for raw in fh:
            line = raw.split("#", 1)[0].strip()
            if not line:
                continue
            note = raw.split("#", 1)[1].strip() if "#" in raw else ""
            out.append((line, note))
    return out


def iter_source_files(root: str):
    for base in SYMBOL_ROOTS:
        start = os.path.join(root, base)
        if not os.path.isdir(start):
            continue
        for dirpath, dirnames, filenames in os.walk(start):
            dirnames[:] = sorted(d for d in dirnames
                                 if d not in SKIP_DIRS and not d.startswith("."))
            for name in sorted(filenames):
                if os.path.splitext(name)[1].lower() not in TEXT_EXT:
                    continue
                yield os.path.join(dirpath, name)


def scan_symbols(root: str, symbols: list[tuple[str, str]]) -> dict[str, str]:
    """يرجّع مكان كل رمز موجود. اللي مش في النتيجة = ناقص."""
    wanted = {sym for sym, _ in symbols}
    where: dict[str, str] = {}
    if not wanted:
        return where
    needles = sorted(wanted, key=len, reverse=True)
    for path in iter_source_files(root):
        try:
            with open(path, "r", encoding="utf-8", errors="replace") as fh:
                body = fh.read()
        except OSError:
            continue
        if not any(n in body for n in needles):
            continue
        rel = os.path.relpath(path, root)
        for sym in needles:
            if sym not in where and sym in body:
                where[sym] = rel
        if len(where) == len(wanted):
            break
    return where


# --------------------------------------------------------------- الاستثناءات

def die(msg: str) -> None:
    """خطأ في البوابة نفسها (ملف استثناءات غلط) — مش فحص فشل. exit 2."""
    print(msg, file=sys.stderr)
    raise SystemExit(2)


def load_exceptions(path: str) -> dict[str, str]:
    if not os.path.exists(path):
        return {}
    out: dict[str, str] = {}
    with open(path, encoding="utf-8") as fh:
        for lineno, raw in enumerate(fh, 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if "|" not in line:
                die(f"{path}:{lineno}: الاستثناء لازم يكون «السلسلة | السبب» — "
                    "السبب إجباري، عشان محدش يعفي سلسلة من غير تفسير.")
            text, reason = line.split("|", 1)
            text, reason = normalize(text), reason.strip()
            if not text or not reason:
                die(f"{path}:{lineno}: سلسلة أو سبب فاضي.")
            out[text] = reason
    return out


# ------------------------------------------------------------------ التشغيل

def read_build(root: str) -> str:
    try:
        with open(os.path.join(root, "pubspec.yaml"), encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("version:"):
                    return line.split(":", 1)[1].strip()
    except OSError:
        pass
    return "؟"


def live_version(url: str) -> str:
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "rasael-release-gate"})
        with urllib.request.urlopen(req, timeout=20) as resp:
            body = resp.read().decode("utf-8", "replace")
        m = re.search(r'"build_number"\s*:\s*"(\d+)"', body)
        if m:
            return m.group(1)
    except Exception:  # noqa: BLE001 — الرقم للتقارير بس، مش للفحص
        pass
    return "؟"


def finish(failures: list[str]) -> int:
    if failures:
        print(f"النتيجة: FAIL — {'، '.join(failures)}. مفيش نشر.")
        return 1
    print("النتيجة: PASS — البناء كامل، ينفع ينشر.")
    return 0


def main(argv: list[str]) -> int:
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser(add_help=True, description="بوابة النشر — رسايل")
    ap.add_argument("--source-root", default=os.path.dirname(here))
    ap.add_argument("--symbols", default=os.path.join(here, "release_gate_symbols.txt"))
    ap.add_argument("--exceptions", default=os.path.join(here, "release_gate_exceptions.txt"))
    ap.add_argument("--new-bundle", help="main.dart.js الجديد (مخرج flutter build web)")
    ap.add_argument("--previous-bundle", help="main.dart.js اللايف السابق (ملف محلي)")
    ap.add_argument("--previous-url", default=LIVE_BUNDLE_URL)
    ap.add_argument("--previous-version-url", default=LIVE_VERSION_URL)
    ap.add_argument("--previous-label", help="اسم المرجع في التقرير (مثال: live build 253)")
    ap.add_argument("--skip-strings", action="store_true", help="فحص الرموز بس")
    ap.add_argument("--max-report", type=int, default=25,
                    help="أقصى عدد بنود تتطبع لكل فحص (الافتراضي ٢٥)")
    ap.add_argument("--list-strings", action="store_true",
                    help="يطبع السلاسل العربية المستخرجة من الباندل السابق وينتهي")
    args = ap.parse_args(argv)

    root = os.path.abspath(args.source_root)
    print(f"بوابة النشر — شجرة {read_build(root)}")

    failures: list[str] = []

    # ---------------------------------------------------------- ١) الرموز
    symbols = load_symbols(args.symbols)
    where = scan_symbols(root, symbols)
    missing_syms = [(sym, note) for sym, note in symbols if sym not in where]
    if not symbols:
        print("١) رموز الميزات: FAIL — ملف الرموز فاضي، يعني البوابة مش بتفحص حاجة")
        failures.append("ملف الرموز فاضي")
    elif missing_syms:
        print(f"١) رموز الميزات: FAIL — {len(missing_syms)} من {len(symbols)} ناقص")
        for sym, note in missing_syms[:args.max_report]:
            print(f"   ✗ {sym}" + (f"  ({note})" if note else ""))
        if len(missing_syms) > args.max_report:
            print(f"   … و{len(missing_syms) - args.max_report} كمان")
        failures.append(f"{len(missing_syms)} رمز ميزة ناقص")
    else:
        print(f"١) رموز الميزات: OK — {len(symbols)} رمز موجود في الشجرة")

    # -------------------------------------------------------- ٢) السلاسل
    if args.skip_strings:
        print("٢) السلاسل العربية: متخطّى (--skip-strings)")
        return finish(failures)

    try:
        previous_text, previous_src = load_bundle(args.previous_bundle, args.previous_url)
    except (RuntimeError, OSError) as exc:
        print(f"٢) السلاسل العربية: FAIL — {exc}")
        print("   البوابة مش بتعدّي فحص ما اشتغلش. استخدم --previous-bundle لو معاك نسخة.")
        failures.append("الباندل السابق مش متاح")
        return finish(failures)

    previous = extract_arabic_strings(previous_text)
    if args.list_strings:
        for s in previous:
            print(s)
        return 0

    if not args.new_bundle:
        print("٢) السلاسل العربية: FAIL — محتاج --new-bundle (الباندل الجديد)")
        failures.append("مفيش باندل جديد يتفحص")
        return finish(failures)
    if not os.path.exists(args.new_bundle):
        print(f"٢) السلاسل العربية: FAIL — مش لاقي الباندل الجديد: {args.new_bundle}")
        failures.append("الباندل الجديد مش موجود")
        return finish(failures)

    with open(args.new_bundle, "rb") as fh:
        raw_new = fh.read()
    digest = hashlib.sha256(raw_new).hexdigest()
    new_norm = normalize(unescape_js(raw_new.decode("utf-8", "replace")))
    new_squeezed = squeeze(new_norm)

    prev_label = (args.previous_label
                  or (os.path.basename(previous_src) if args.previous_bundle
                      else f"live build {live_version(args.previous_version_url)}"))
    exceptions = load_exceptions(args.exceptions)

    lost: list[str] = []
    excused = 0
    used_exc: set[str] = set()
    for s in previous:
        if s in new_norm or squeeze(s) in new_squeezed:
            continue
        if s in exceptions:
            excused += 1
            used_exc.add(s)
            continue
        lost.append(s)

    print(f"   الباندل الجديد: {os.path.basename(args.new_bundle)} · sha256 {digest[:16]}…")
    if lost:
        print(f"٢) السلاسل العربية: FAIL — {len(lost)} سلسلة من {len(previous)} "
              f"مش موجودة في الباندل الجديد (المرجع: {prev_label})")
        for s in lost[:args.max_report]:
            print(f"   ✗ {s}")
        if len(lost) > args.max_report:
            print(f"   … و{len(lost) - args.max_report} كمان")
        print("   الحل: رجّع النص/الشاشة، أو اكتب سطر في "
              "scripts/release_gate_exceptions.txt بالشكل «السلسلة | السبب»")
        failures.append(f"{len(lost)} سلسلة عربية ناقصة")
    else:
        extra = f" ({excused} مستثناة)" if excused else ""
        print(f"٢) السلاسل العربية: OK — {len(previous)} سلسلة من {prev_label} "
              f"كلها موجودة{extra}")

    stale = sorted(set(exceptions) - used_exc)
    if stale:
        print(f"   ملاحظة: {len(stale)} استثناء مش مستخدم (السلسلة رجعت أو "
              "الباندل المرجعي اتغيّر) — ينفع يتشال من الملف")

    return finish(failures)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
