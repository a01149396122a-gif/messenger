#!/usr/bin/env python3
"""يحط بيانات Supabase و Firebase من متغيرات البيئة وقت البناء.

لو المتغيرات مش موجودة، الملفات بتفضل زي ما هي (والبناء بيكمل عادي:
التطبيق بيطلع شاشة "املا البيانات"، والإشعارات بس اللي بتتقفل).
"""
import os
import pathlib
import sys


def fill(path, pairs):
    target = pathlib.Path(path)
    if not target.exists():
        print("مش لاقي " + path)
        return
    text = target.read_text(encoding="utf-8")
    changed = False
    for placeholder, value in pairs.items():
        if value and placeholder in text:
            text = text.replace("'" + placeholder + "'", "'" + value + "'")
            changed = True
    if changed:
        target.write_text(text, encoding="utf-8")
        print("اتظبط " + path)
    else:
        print(path + ": مفيش تغيير")


supabase_url = os.environ.get("SUPABASE_URL", "").strip()
supabase_key = os.environ.get("SUPABASE_ANON_KEY", "").strip()

if supabase_url and supabase_key:
    fill("lib/supabase_config.dart", {
        "PUT_SUPABASE_URL": supabase_url,
        "PUT_SUPABASE_ANON_KEY": supabase_key,
    })
else:
    print("SUPABASE_URL / SUPABASE_ANON_KEY مش موجودين — سايب supabase_config.dart زي ما هو.")

fill("lib/firebase_options.dart", {
    "PUT_FIREBASE_PROJECT_ID": os.environ.get("FIREBASE_PROJECT_ID", "").strip(),
    "PUT_FIREBASE_API_KEY": os.environ.get("FIREBASE_API_KEY", "").strip(),
    "PUT_FIREBASE_APP_ID": os.environ.get("FIREBASE_APP_ID", "").strip(),
    "PUT_FIREBASE_SENDER_ID": os.environ.get("FIREBASE_SENDER_ID", "").strip(),
})

sys.exit(0)
