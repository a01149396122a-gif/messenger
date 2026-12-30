#!/usr/bin/env python3
"""أدوات مشتركة لأي سيناريو QA على محاكي أندرويد.

قواعد اتعلمناها بالطريقة الصعبة (من `tools/e2e`):
 - كل نداء adb ملفوف بـ timeout. `adb logcat -d` بيعلّق للأبد لو الجهاز ساب.
 - مفيش تخمين إحداثيات: الشجرة هي اللي بتقول العنصر فين.
 - اللقطات بتتحفظ في مكان معروف قبل أي حاجة ممكن تعلّق.
"""
from __future__ import annotations

import hashlib
import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET

PKG = os.environ.get("QA_PKG", "com.abdullah.messenger")
SERIAL = os.environ.get("QA_SERIAL", "")


def adb(*args: str, timeout: int = 60, serial: str | None = None) -> subprocess.CompletedProcess:
    cmd = ["adb"]
    s = serial if serial is not None else SERIAL
    if s:
        cmd += ["-s", s]
    cmd += list(args)
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return subprocess.CompletedProcess(cmd, 124, "", "adb timeout")


def shell(cmd: str, timeout: int = 60, serial: str | None = None) -> str:
    return adb("shell", cmd, timeout=timeout, serial=serial).stdout


class Node:
    """عنصر واحد من شجرة uiautomator."""

    __slots__ = ("text", "desc", "cls", "rid", "bounds", "clickable", "long_clickable",
                 "scrollable", "checkable", "checked", "enabled", "focused", "selected")

    def __init__(self, el: ET.Element):
        a = el.attrib

        def b(v: str) -> bool:
            return v == "true"

        self.text = a.get("text", "")
        self.desc = a.get("content-desc", "")
        self.cls = a.get("class", "")
        self.rid = a.get("resource-id", "")
        self.bounds = parse_bounds(a.get("bounds", ""))
        self.clickable = b(a.get("clickable", "false"))
        self.long_clickable = b(a.get("long-clickable", "false"))
        self.scrollable = b(a.get("scrollable", "false"))
        self.checkable = b(a.get("checkable", "false"))
        self.checked = b(a.get("checked", "false"))
        self.enabled = b(a.get("enabled", "true"))
        self.focused = b(a.get("focused", "false"))
        self.selected = b(a.get("selected", "false"))

    @property
    def label(self) -> str:
        return (self.text or self.desc or self.rid or self.cls).strip()

    @property
    def center(self) -> tuple[int, int] | None:
        if not self.bounds:
            return None
        x1, y1, x2, y2 = self.bounds
        if x2 <= x1 or y2 <= y1:
            return None
        return (x1 + x2) // 2, (y1 + y2) // 2

    @property
    def action(self) -> str:
        """نوع الإيماءة المناسب للعنصر."""
        if self.long_clickable and not self.clickable:
            return "long"
        if self.scrollable:
            return "swipe"
        if self.clickable:
            return "tap"
        return "none"


def parse_bounds(s: str) -> tuple[int, int, int, int] | None:
    m = re.match(r"\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]", s or "")
    if not m:
        return None
    return tuple(int(x) for x in m.groups())  # type: ignore[return-value]


def dump_tree(tries: int = 3, serial: str | None = None) -> tuple[str, list[Node]]:
    """بيرجّع (xml, nodes). فاضي لو الشجرة مش متاحة."""
    for _ in range(tries):
        adb("shell", "uiautomator", "dump", "/sdcard/qa.xml", timeout=45, serial=serial)
        xml = adb("shell", "cat", "/sdcard/qa.xml", timeout=30, serial=serial).stdout
        if xml and "<hierarchy" in xml:
            try:
                root = ET.fromstring(xml)
            except ET.ParseError:
                time.sleep(1)
                continue
            return xml, [Node(e) for e in root.iter("node")]
        time.sleep(1)
    return "", []


def screen_signature(nodes: list[Node]) -> str:
    """بصمة الشاشة: كل نص ووصف وحدود ظاهرة. بتتغيّر مع أي تغيير مرئي في المحتوى."""
    parts = []
    for n in nodes:
        if not n.bounds:
            continue
        x1, y1, x2, y2 = n.bounds
        if y1 < 40:  # شريط الحالة: الساعة بتغيّر من غير ما الشاشة تتغيّر
            continue
        if n.text or n.desc:
            parts.append(f"{n.text}|{n.desc}|{x1},{y1},{x2},{y2}")
    parts.sort()
    return hashlib.sha1("\n".join(parts).encode("utf-8")).hexdigest()[:16]


def screencap(path: str, serial: str | None = None) -> str | None:
    """لقطة PNG. بترجع md5 للملف، أو None لو فشلت."""
    try:
        r = subprocess.run(
            # `serial or SERIAL` في الشرط وفي القيمة الاتنين: الشرط كان
            # بيتحقق من SERIAL وبيحط `serial` (None) في الأمر، فـPopen
            # بيرمي TypeError ويوقف الزحف كله عند أول لقطة.
            ["adb"] + (["-s", serial or SERIAL] if (serial or SERIAL) else [])
            + ["exec-out", "screencap", "-p"],
            capture_output=True, timeout=90,
        )
    except subprocess.TimeoutExpired:
        return None
    data = r.stdout or b""
    if len(data) < 1000:
        return None
    with open(path, "wb") as f:
        f.write(data)
    return hashlib.md5(data).hexdigest()


def tap(x: int, y: int, serial: str | None = None) -> None:
    adb("shell", f"input tap {x} {y}", timeout=30, serial=serial)


def long_press(x: int, y: int, serial: str | None = None) -> None:
    adb("shell", f"input swipe {x} {y} {x} {y} 800", timeout=30, serial=serial)


def swipe(x1: int, y1: int, x2: int, y2: int, ms: int = 300, serial: str | None = None) -> None:
    adb("shell", f"input swipe {x1} {y1} {x2} {y2} {ms}", timeout=30, serial=serial)


def back(serial: str | None = None) -> None:
    adb("shell", "input keyevent KEYCODE_BACK", timeout=30, serial=serial)


def home(serial: str | None = None) -> None:
    adb("shell", "input keyevent KEYCODE_HOME", timeout=30, serial=serial)


def foreground_package(serial: str | None = None) -> str:
    out = shell("dumpsys window | grep -E 'mCurrentFocus|mFocusedApp'", timeout=30, serial=serial)
    m = re.search(r"([a-zA-Z0-9_.]+)/", out or "")
    return m.group(1) if m else ""


def app_alive(serial: str | None = None) -> bool:
    out = shell(f"pidof {PKG}", timeout=20, serial=serial)
    return bool((out or "").strip())


def crash_dialog(nodes: list[Node]) -> bool:
    for n in nodes:
        low = (n.text + " " + n.desc).lower()
        if ("has stopped" in low or "keeps stopping" in low or "isn't responding" in low
                or "توقف" in low or "لا يستجيب" in low):
            return True
    return False


def screen_size(serial: str | None = None) -> tuple[int, int]:
    out = shell("wm size", timeout=20, serial=serial)
    m = re.search(r"(\d+)x(\d+)", out or "")
    if not m:
        return 1080, 2400
    return int(m.group(1)), int(m.group(2))
