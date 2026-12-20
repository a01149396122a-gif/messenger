# مسودات محلولة محل غيرها — متشغّلهاش

الملفات دي كانت في المستودع قبل ما نوثّق اللي اتشغّل فعلاً في الإنتاج.
**متشغّلهاش على قاعدة جديدة.** البديل الحالي مذكور في كل سطر:

| المسودة | البديل اللي اتشغّل فعلاً |
| --- | --- |
| `schema_draft.sql` | `../000a_schema.sql` |
| `00_private_schema_draft.sql` | `../000b_private_schema_push_config.sql` |
| `patch_005_attachments_draft.sql` | `../005_file_voice_migration.sql` |

الفرق بين `schema_draft.sql` و `000a_schema.sql` حاجتين بس:

1. ترويسة توضّح إن 000a هو اللي اتشغّل.
2. **`000a` مفيهوش `begin … exception when others then null; end;` حوالين
   `realtime.send` في `tg_broadcast_message` و `tg_member_removed`.** يعني في
   الإنتاج، لو `realtime.send` رمى استثناء، الطرد نفسه (أو حذف العضو) بيفشل.
   المسودة كانت معزولة، واللي اتشغّل مش معزول. متعمّدش الفرق ده في أي ملف
   جديد — لو عايزين نرجّع العزل، ده ترحيل جديد مش تعديل على 000a.
