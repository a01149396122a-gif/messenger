-- patch_097_touch_last_seen_throttle.sql
-- touch_last_seen() كانت بتعمل UPDATE على profiles في كل نداء، والعميل بينبض
-- كل ٢٠ ثانية وهو مفتوح (PresenceService interval = 20s) + مرة عند فتح
-- التطبيق. يعني كل مستخدم نشط = ٣ UPDATEs في الدقيقة، وكل واحد بيشغّل
-- تريجر profiles_privacy_defaults.
--
-- القياس (2026-12-21، جلسة مستخدم حقيقي، EXPLAIN ANALYZE BUFFERS):
--   مسار الـUPDATE: 8.33ms / 471 buffers
--   مسار التخطي بعد الباتش: 0.40ms / 3 buffers
--   وقبل الباتش كل نداء كان بيدخل مسار الـUPDATE: 4.87ms دافي (15.96ms بارد)
-- يعني نص النداءات بقت شبه مجانية، ومعدل الـUPDATEs نزل للنص تقريبًا
-- (كل ~٤٠ ثانية بدل كل ٢٠).
--
-- اللي بيتأثر: آخر ظهور ممكن يتأخر لحد ٢٥ ثانية عن اللحظة الحقيقية.
-- العرض بدقة دقيقة (date_trunc في chat_presence) والأونلاين حده دقيقتين،
-- فالتأخير ده جوّه الدقة المعروضة. اتأكدنا بعد التطبيق: chat_presence
-- رجّعت نفس الدقيقة و is_online = true.
--
-- آمن يتعاد تشغيله.

begin;

create or replace function public.touch_last_seen()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then return; end if;

  -- آخر ظهور بيتحدث بس لو أقدم من ٢٥ ثانية.
  update public.profiles
     set last_seen_at = now()
   where id = v_me
     and (last_seen_at is null or last_seen_at < now() - interval '25 seconds');

  -- نشاط حقيقي: صف واحد كل ١٠ دقايق كحد أقصى.
  if not exists (
    select 1 from public.activity_pings
     where user_id = v_me and created_at > now() - interval '10 minutes'
  ) then
    insert into public.activity_pings (source, user_id) values ('app', v_me);
  end if;
end;
$$;

commit;
