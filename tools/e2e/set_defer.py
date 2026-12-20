#!/usr/bin/env python3
import sys
V = {"baseline": "", "defer_crash": "\x27crashlytics\x27", "defer_notif": "\x27notifications\x27", "defer_callkit": "\x27callkit\x27", "defer_all": "\x27crashlytics\x27,\x27notifications\x27,\x27callkit\x27"}
v = sys.argv[1]
old = "const Set<String> kDeferBootSteps = <String>{};"
new = "const Set<String> kDeferBootSteps = <String>{%s};" % V[v]
s = open("lib/main.dart").read()
if old not in s:
    print("line not found")
    sys.exit(1)
open("lib/main.dart", "w").write(s.replace(old, new, 1))
print("variant", v, "->", new)
