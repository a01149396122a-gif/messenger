# fixture السكيما — اللي تستات RLS بتشتغل عليه

`schema.sql` هنا = نسخة **سكيما فقط** (بدون بيانات) من القاعدة الحقيقية.
الـCI بيرجّعها في قاعدة فاضية، وبعدها يشغّل `supabase/tests/001_rls_and_rpc.sql`.

## ليه fixture مش إعادة بناء من الباتشات

جرّبنا إعادة البناء من `000a_schema.sql` + ١٣٧ ملف باتش على Postgres حقيقي:
**٥ ملفات بتفشل على تطبيق من الصفر**، وده معناه إن السكيما مش قابلة لإعادة
البناء من الريبو لوحده. لو خليت الـCI يمشي على إعادة البناء، إما يبقى أحمر
على طول، أو (أسوأ) نبلع الأخطاء ويختبر سكيما ناقصة.

الملفات الخمسة وأسبابها (لما يتصلّحوا، الـfixture ممكن يتشال):

| الملف | السبب |
|---|---|
| `patch_031c_search_and_account_rate.sql` | `alter function public.search_messages(text, integer)` والدالة بنسخة الوسيطين مش موجودة؛ اللايف الحقيقي عنده نسخة ٦ وسائط (patch_108). |
| `patch_036_link_previews_lockdown.sql` | `polroles && array['authenticated'::regrole, ...]` — مفيش operator بين `oid[]` و`regrole[]`. |
| `patch_085_perf_indexes.sql` | بيعمل index على `public.allowed_emails` والجدول ده مش موجود في أي باتش. |
| `patch_105_search_in_chat.sql` | `ar_norm_digits` بتستخدم `ar_norm` قبل ما تتعمل في نفس الملف. |
| `patch_128_remote_config_admin.sql` | `invalid input syntax for type json` جوّه إدخال الإعدادات الافتراضية. |

## إعادة توليده

```bash
SUPABASE_DB_URL='postgres://...' ./scripts/dump_schema_fixture.sh
```

رجّعه بعد أي باتش بيمس SQL (جداول، سياسات، دوال، grants). الملف بيتحفظ في
الريبو عشان الـCI مايحتاجش سر قاعدة البيانات.
