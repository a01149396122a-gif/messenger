-- patch_status_video.sql
-- إضافة نوع «فيديو» للحالات.
--
-- الحالة الحالية (migration 067) بتسمح بـ kind in ('text','image') بس، والقيد
-- statuses_payload بيربط الصورة بـ media_path. الفيديو زي الصورة بالحرف:
-- media_path إجباري، وبيتقرا من B2 عن طريق media-read-url.
--
-- بيتطبق بعد 067، وبيتعاد بأمان (idempotent).

begin;

alter table public.statuses drop constraint if exists statuses_kind_check;
alter table public.statuses add constraint statuses_kind_check
  check (kind in ('text', 'image', 'video'));

alter table public.statuses drop constraint if exists statuses_payload;
alter table public.statuses add constraint statuses_payload check (
  (
    kind = 'text'
    and text_content is not null
    and char_length(text_content) between 1 and 700
    and media_path is null
    and background_color is not null
  )
  or (
    kind in ('image', 'video')
    and media_path is not null
    and char_length(media_path) between 1 and 300
    and text_content is null
  )
);

commit;

-- التحقق بعد التطبيق:
--   select conname, pg_get_constraintdef(oid) from pg_constraint
--    where conrelid = 'public.statuses'::regclass;
