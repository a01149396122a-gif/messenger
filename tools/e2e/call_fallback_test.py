#!/usr/bin/env python3
"""إثبات إن شبكة الأمان للمكالمات لسه بترن لما البث يضيع.

السيناريو:
1) التطبيق مسجّل دخول وفاتح (من الهارنس الأساسي).
2) بنقطع الشبكة ٨ ثواني — قناة الـ realtime بتموت.
3) بنرجّع الشبكة، وبنحط صف مكالمة "بيرن" من حساب الطرف التاني على طول،
   قبل ما القناة تكون رجعت أكيد.
4) لو الشاشة رنّت، يبقى الاحتياطي شغال: القراءة الدورية التقطت المكالمة
   من غير البث.

بيستخدم REST مباشرة (من غير SDK): تسجيل دخول، ثم إدخال صف في call_sessions
بصلاحية الطرف التاني، وRLS هي اللي بتحكم.
"""
import json
import os
import re
import sys
import time
import urllib.request
import urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import android_e2e as E  # noqa: E402

SUPABASE = os.environ.get("SUPABASE_URL") or "https://mgfjceiordojeptwtspy.supabase.co"
ANON = os.environ.get("SUPABASE_ANON") or ""
OUT = os.environ.get("PERF_OUT", "perf-artifacts")
os.makedirs(OUT, exist_ok=True)

APP_EMAIL = os.environ.get("E2E_EMAIL") or "e2e.android@example.com"
PEER_EMAIL = os.environ.get("E2E_PEER_EMAIL") or "e2e.peer@example.com"
APP_PASSWORD = os.environ.get("E2E_PASSWORD") or ""
PEER_PASSWORD = os.environ.get("E2E_PEER_PASSWORD") or APP_PASSWORD
INVITE = (os.environ.get("E2E_INVITE") or "").strip().upper()


def log(*a):
    print(*a, flush=True)


def http(method, path, body=None, token=None, extra=None):
    url = SUPABASE.rstrip("/") + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("apikey", ANON)
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    for k, v in (extra or {}).items():
        req.add_header(k, v)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read().decode()
            return r.status, (json.loads(raw) if raw.strip() else None)
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def sign_in(email, password):
    st, body = http("POST", "/auth/v1/token?grant_type=password",
                    {"email": email, "password": password})
    if st != 200:
        log("sign-in failed", email, st, str(body)[:200])
        return None, None
    return body.get("access_token"), body.get("user", {}).get("id")


def find_uid(token):
    st, body = http("GET", "/auth/v1/user", token=token)
    return body.get("id") if st == 200 else None


def find_chat(peer_token, me, peer):
    st, rows = http("GET", "/rest/v1/chat_members?select=chat_id,user_id", token=peer_token)
    if st != 200 or not isinstance(rows, list):
        return None
    mine = {r["chat_id"] for r in rows if r.get("user_id") == me}
    theirs = {r["chat_id"] for r in rows if r.get("user_id") == peer}
    common = mine & theirs
    return sorted(common)[0] if common else None


def app_shows_call():
    ns = E.nodes(E.ui("call"))
    labels = ("رد", "رفض", "مكالمة واردة", "مكالمة صوتية", "Answer", "Decline")
    for n in ns:
        t = (n["t"] or "") + (n["d"] or "")
        for l in labels:
            if l in t:
                return l
    return None


def main():
    if not ANON or not APP_PASSWORD:
        log("RESULT SKIP missing supabase anon key or password")
        return 1
    me_token, me = sign_in(APP_EMAIL, APP_PASSWORD)
    peer_token, peer = sign_in(PEER_EMAIL, PEER_PASSWORD)
    if not me_token or not peer_token:
        log("RESULT FAIL sign-in")
        return 1
    me = me or find_uid(me_token)
    peer = peer or find_uid(peer_token)
    chat = find_chat(peer_token, me, peer)
    log("me", me, "peer", peer, "chat", chat)
    if not chat:
        log("RESULT FAIL no shared chat between the two test accounts")
        return 1

    # نتأكد إن التطبيق قدام
    E.shell("input keyevent 3")
    time.sleep(1)
    E.shell(f"monkey -p {E.PKG} -c android.intent.category.LAUNCHER 1")
    time.sleep(6)

    log("cutting network for 8s")
    E.shell("svc wifi disable")
    E.shell("svc data disable")
    time.sleep(8)
    E.shell("svc wifi enable")
    E.shell("svc data enable")
    time.sleep(1.5)

    # صف مكالمة بيرن من الطرف التاني
    st, body = http("POST", "/rest/v1/call_sessions", {
        "chat_id": chat,
        "caller_id": peer,
        "callee_id": me,
        "status": "ringing",
        "kind": "audio",
    }, token=peer_token, extra={"Prefer": "return=representation"})
    log("insert call row", st, str(body)[:200])
    if st not in (200, 201):
        log("RESULT FAIL insert rejected")
        return 1
    row = body[0] if isinstance(body, list) else body
    call_id = row.get("id") if isinstance(row, dict) else None

    t0 = time.time()
    seen = None
    while time.time() - t0 < 25:
        seen = app_shows_call()
        if seen:
            break
        time.sleep(1.0)
    took = round(time.time() - t0, 1)
    log("PERF call_fallback delay=%ss seen=%s" % (took, seen))

    if call_id:
        http("PATCH", "/rest/v1/call_sessions?id=eq.%s" % call_id,
             {"status": "ended"}, token=peer_token,
             extra={"Prefer": "return=minimal"})

    result = {"rang": bool(seen), "delay_s": took, "label": seen, "call_id": call_id}
    with open(os.path.join(OUT, "call-fallback.json"), "w") as f:
        json.dump(result, f, indent=2)
    log("RESULT", "PASS" if seen else "FAIL", json.dumps(result))
    return 0 if seen else 1


if __name__ == "__main__":
    sys.exit(main())
