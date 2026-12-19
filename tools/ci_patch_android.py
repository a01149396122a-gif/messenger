#!/usr/bin/env python3
"""يصلّح حاجتين في مجلد android/ اللي بيتولّد في الـ CI:

1) صلاحية الإنترنت: Flutter بيحطها في مانيفست الـ debug/profile بس، مش في
   الـ release. من غيرها الـ APK بيتثبت وبيشتغل بس مش بيوصل للسيرفر خالص.
2) صلاحية الإشعارات (أندرويد 13+): لازم تتطلب صريح في المانيفست.
3) اسم التطبيق اللي بيظهر تحت الأيقونة.
4) minSdk 24 (firebase_messaging محتاجها، والافتراضي في Flutter أقل).
5) ذاكرة Gradle: -Xmx2048m عشان البناء ما يقعش على الـ runner.
"""
import pathlib
import sys

MANIFEST = pathlib.Path("android/app/src/main/AndroidManifest.xml")
LABEL = "رسايل"

if not MANIFEST.exists():
    print(f"مش لاقي {MANIFEST} — تأكد إن flutter create اشتغل الأول")
    sys.exit(1)

text = MANIFEST.read_text(encoding="utf-8")
original = text

PERMISSIONS = [
    "android.permission.INTERNET",
    "android.permission.POST_NOTIFICATIONS",  # أندرويد 13+ للإشعارات
]

for permission in PERMISSIONS:
    if permission in text:
        continue
    idx = text.find(">", text.find("<manifest"))
    if idx == -1:
        print("مانيفست غير متوقع — مش هعدّل")
        sys.exit(1)
    text = (
        text[: idx + 1]
        + f'\n    <uses-permission android:name="{permission}"/>'
        + text[idx + 1 :]
    )
    print(f"+ {permission}")

if 'android:label="' in text:
    import re

    text = re.sub(r'android:label="[^"]*"', f'android:label="{LABEL}"', text, count=1)
    print(f'+ app label = {LABEL}')

if text != original:
    MANIFEST.write_text(text, encoding="utf-8")
    print("اتعدّل المانيفست")
else:
    print("المانيفست سليم، مفيش تغيير")

# ---------- minSdk = 24 ----------
def patch_min_sdk():
    for name in ("android/app/build.gradle.kts", "android/app/build.gradle"):
        gradle = pathlib.Path(name)
        if not gradle.exists():
            continue
        body = gradle.read_text(encoding="utf-8")
        before = body
        body = body.replace("minSdk = flutter.minSdkVersion", "minSdk = 24")
        body = body.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 24")
        if body != before:
            gradle.write_text(body, encoding="utf-8")
            print("+ minSdk = 24 في " + name)
        else:
            print(name + ": minSdk زي ما هو")
        return
    print("مش لاقي build.gradle — minSdk ما اتظبطش")


# ---------- ذاكرة Gradle ----------
def patch_gradle_memory():
    props = pathlib.Path("android/gradle.properties")
    if not props.exists():
        print("مش لاقي android/gradle.properties")
        return
    body = props.read_text(encoding="utf-8")
    wanted = "org.gradle.jvmargs=-Xmx2048m -XX:MaxMetaspaceSize=512m"
    lines = body.splitlines()
    replaced = False
    for index, line in enumerate(lines):
        if line.startswith("org.gradle.jvmargs"):
            lines[index] = wanted
            replaced = True
            break
    if not replaced:
        lines.append(wanted)
    props.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("+ ذاكرة Gradle 2048m")


patch_min_sdk()
patch_gradle_memory()
