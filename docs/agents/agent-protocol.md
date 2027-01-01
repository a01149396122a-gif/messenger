# بروتوكول الوكلاء المتوازيين — كوكلي

الغرض: ١٠+ وكيل يشتغلوا على نفس الفرع من غير ما دلتا واحدة تتكسر لأن وكيل
تاني عدّى على نفس الملف. القاعدة الذهبية: **وكيل واحد = worktree واحد = فرع
قصير العمر `agent/<name>/<task>`**، والدمج في مكان واحد بس (الـIntegrator).

## دورة المهمة

1. **حجز النطاق قبل أي كتابة** — ابعت قالب `[CLAIM]` في قناة التنسيق.
2. **worktree معزول:**
   ```bash
   ./scripts/agent_worktree.sh create a1 chat-mark-read
   # فرع أساس مختلف: BASE_BRANCH=origin/ui/polish-294 ./scripts/agent_worktree.sh create ...
   ```
3. **لو محتاج باتش SQL** — ممنوع تخترع رقم بإيدك:
   ```bash
   ./scripts/new_sql_patch.sh mark_read_fix
   ```
   بياخد أعلى رقم من الشجرة + كل الفروع + `supabase/patch_reservations.txt`،
   ويكتب الملف والـ`_ROLLBACK.sql` مع بعض، ويسجّل الحجز.
4. **قبل الـPR:**
   ```bash
   python3 scripts/agent_conflict_check.py --base origin/integration/next
   python3 scripts/verify_sql_patches.py   --base origin/integration/next
   bash    scripts/release_gate_selftest.sh
   ```
   نفس التلاتة بيشغّلهم `.github/workflows/agent-guard.yml` على كل PR، فلو
   عدّوا عندك هيعدّوا في الـCI.
5. **ترتيب الدمج (Integrator واحد):**
   SQL (Staging → فحص ٣ مستخدمين → Prod) ← الموديلات ← المستودعات ← الديزاين ←
   الشاشات. بعد كل دمج: `./scripts/agent_worktree.sh sync <agent> <task>` ثم
   `flutter analyze` والتستات الحساسة.
6. **بعد الدمج** — ابعت `[DELTA]`، وأي تعارض بترفع `[CONFLICT]` مش بتحلّه لوحدك.

## طبقات الملكية

| الطبقة | النطاق | وكلاء في نفس الوقت |
|---|---|---|
| ٠ السكيما | `supabase/patch_NNN_*.sql` | ١ (Integrator) |
| ١ الموديلات | `lib/domain/models/`, `lib/data/chat_repository.dart` | ١ |
| ٢ المستودعات | `lib/data/supabase_chat_repository.dart` (قفل)، باقي `lib/data/` | ١ على الساخن |
| ٣ التوكنز | `lib/theme/`, `lib/design/`, `lib/core/` | ١ |
| ٤ الشاشات | `lib/features/<feature>/` | ١٠+ (ميزة لكل وكيل) |
| ٥ النشر | `scripts/release_gate_symbols.txt`, `android/`, `pubspec.yaml` | ١ |

الملفات الساخنة اللي بتوقف الدمج: `chat_screen.dart`، `chat_list_screen.dart`،
`supabase_chat_repository.dart`، `design_tokens.dart`، `pubspec.yaml`.
`scripts/agent_conflict_check.py` بيطلّعها WARN، والـCODEOWNERS بيطلب مراجعة
المالك عليها.

## قوالب الرسايل

### [CLAIM] — بداية مهمة
```
- Agent: <agent_name>
- Branch: agent/<agent_name>/<task_slug>
- Base SHA: <git rev-parse --short origin/integration/next>
- Files OWNED (لا أحد يلمسها لحد الدمج):
  - lib/features/...
- Hotspots touched? (chat_screen / chat_list / supabase_chat_repository / design_tokens / pubspec): [نعم/لا]
- SQL patch reserved: [لا / patch_NNN_slug.sql]
- Expected PR size: <عدد الملفات> files / ~<عدد السطور> lines
```

### [DELTA] — تسليم قبل الدمج
```
- Branch / PR: agent/<agent_name>/<task_slug> (#PR)
- Files changed + سبب كل ملف:
  1. path/to/file.dart — السبب
- Symbols added to scripts/release_gate_symbols.txt: [اسم أو "لا يوجد"]
- Exceptions added to scripts/release_gate_exceptions.txt: ["النص | السبب" أو "لا يوجد"]
- SQL status: [لا يوجد / DRAFT (الكلاينت فيها fallback لـPGRST202/42883) / APPLIED + rolled-back test passed]
- Verification:
  - agent_conflict_check.py: OK
  - verify_sql_patches.py: OK
  - flutter analyze: 0 new errors
  - flutter test: <عدد الاختبارات> green (0 new skips)
```

### [CONFLICT] — تصعيد تعارض
```
- Between: agent/<A>/<taskA> <-> agent/<B>/<taskB>
- File / Function: <المسار أو اسم الدالة SQL>
- Overlapping lines: A(<start>-<end>) vs B(<start>-<end>)
- Proposed merge order: <A ثم B> (السبب: الطبقة الأدنى أولاً)
- Action needed from owner: <تأكيد الترتيب / نقل دالة لملف مساعد>
```

## قواعد ثابتة

- `scripts/release_gate_symbols.txt` هو الملف الوحيد بـ`merge=union` في
  `.gitattributes`. ممنوع union على كود — بيدمج سطور متضاربة ويطلع كود مكسور.
- رقم الباتش بيتسجل في `supabase/patch_reservations.txt` عن طريق
  `new_sql_patch.sh` بس. رقم محجوز باسم تاني = البوابة بترفض.
- `test/shots/` (اللقطات المرجعية) تتحدّث في CI بس — ممنوع `--update-goldens`
  على جهاز وكيل (KNOWN_BUGS #10).
- كود Dart بينادي RPC لسه `STATUS: DRAFT` لازم يمسك `PGRST202`/`42883`
  بـfallback صريح، والـfallback مايتشالش غير بعد ما الباتش يبقى `APPLIED`.
