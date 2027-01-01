-- patch_046_match_contacts_rate_limit.sql
-- حد معدل لـ match_contacts: من غير كده أي مستخدم مدعو يقدر يستخدمها كأوراكل
-- يعرف بيها مين مسجل برقم معيّن، على مهل.
--
-- اللي بيتغيّر:
--   1. جدول خاص private.contact_match_log (user_id, at) — مستقل تمامًا عن
--      private.bump_rate اللي مش موجود في المستودع.
--   2. match_contacts بقت VOLATILE (لأنها بتكتب) وبترفض بعد 20 نداء/دقيقة
--      أو 200/ساعة لنفس المستخدم، وبتمسح سجلها الأقدم من ساعة في كل نداء.
--   3. باقي المنطق زي ما هو بالحرف: نفس التوقيع، نفس الـ pepper من
--      private.app_secrets، وترجّع بصمة المستدعي هو مش المخزّنة.
--
-- اللي ممكن يتأثر:
--   - عميل بيعمل مزامنة جهات اتصال كتير: كل نداء بياخد 500 بصمة، فـ20 نداء
--     في الدقيقة = 10 آلاف بصمة في الدقيقة. لو التطبيق بيقسّم دفعات كبيرة،
--     لازم يبطّأ شوية أو يزوّد الحد من السطرين اللي فوق.
--   - STABLE → VOLATILE: PostgREST بينفّذ VOLATILE في معاملة قراءة-كتابة،
--     وده المطلوب هنا (نفس درس patch_031c مع search_messages).
--
-- التحقق بعد التطبيق:
--   -- 21 نداء ورا بعض من نفس الحساب → آخر واحد يرمي too many requests
--   select public.match_contacts(array['<64 hex>']);
--   select count(*) from private.contact_match_log where user_id = auth.uid();

begin;

create table if not exists private.contact_match_log (
  user_id uuid not null,
  at      timestamptz not null default now()
);

create index if not exists contact_match_log_user_at_idx
  on private.contact_match_log (user_id, at desc);

alter table private.contact_match_log enable row level security;
revoke all on private.contact_match_log from anon, authenticated;

create or replace function public.match_contacts(p_hashes text[])
returns table (
  user_id      uuid,
  username     text,
  display_name text,
  phone_hash   text
)
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
declare
  v_me      uuid := (select auth.uid());
  v_pepper  text;
  v_list    text[];
  v_minute  int;
  v_hour    int;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;

  -- حد المعدل: 20 في الدقيقة و200 في الساعة لكل مستخدم
  delete from private.contact_match_log
   where user_id = v_me and at < now() - interval '1 hour';

  select count(*) into v_minute
    from private.contact_match_log
   where user_id = v_me and at > now() - interval '1 minute';
  if v_minute >= 20 then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  select count(*) into v_hour
    from private.contact_match_log
   where user_id = v_me;
  if v_hour >= 200 then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  insert into private.contact_match_log (user_id) values (v_me);

  select array_agg(distinct h) into v_list
    from (
      select lower(trim(x)) as h
        from unnest(coalesce(p_hashes, array[]::text[])) as x
       where lower(trim(x)) ~ '^[0-9a-f]{64}$'
       limit 500
    ) s;

  if v_list is null or array_length(v_list, 1) is null then
    return;
  end if;

  select v into v_pepper from private.app_secrets where k = 'phone_hash_pepper';
  if v_pepper is null then raise exception 'server pepper missing'; end if;

  return query
    select p.id,
           p.username,
           p.display_name,
           h.client_hash
      from private.phone_hashes ph
      join public.profiles p on p.id = ph.user_id
      cross join lateral (
        select x as client_hash
          from unnest(v_list) as x
         where encode(hmac(x, v_pepper, 'sha256'), 'hex') = ph.peppered
      ) h
     where p.id <> v_me
       and p.onboarded = true
     order by h.client_hash;
end;
$$;

revoke execute on function public.match_contacts(text[]) from public, anon;
grant  execute on function public.match_contacts(text[]) to authenticated;

commit;
