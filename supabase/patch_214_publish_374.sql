-- patch_214: نشر تحديث 374 في صف app_config (id=1).
--
-- الطلب: مين (2027-01-02) — نفس القيم اللي اتكتبت في update.json على gh-pages
-- بالحرف: build 374 · version 0.3.374 · نفس اللينك ونفس sha256 ونفس الحجم.
--
-- min_supported_build ما بيتغيّرش (فضل 370) — publish_app_update مش بتمسّه.
-- القيم اللي كانت قبل الترحيل (373) مكتوبة في ملف الـROLLBACK صراحةً،
-- عشان ده ملف كتابة واحد ومفيش create table هنا.

select public.publish_app_update(
  374,
  '0.3.374',
  'https://github.com/a01149396122a-gif/messenger/releases/download/v0.3.374.374/kokly-0.3.374-arm64-v8a-0d297ccf.apk',
  '40bbb949c6bbbb9714ccf6bd1cb34817c0164707f9a805665bd7985477df506f',
  27305904,
  'المكالمات: صوت أوضح وثابت · شاشات الدخول بشكل جديد · قايمة المحادثات: علامات للجروب والطابور · الملف فوق السقف بقى يقول السبب'
);

-- تحقق: الصف بقى 374 واللينك والحجم مطابقين.
do $$
declare r record;
begin
  select latest_build, latest_version, download_size, download_sha256
    into r from public.app_config where id = 1;
  if r.latest_build <> 374 then
    raise exception 'app_config.latest_build = % (المتوقّع 374)', r.latest_build;
  end if;
  if r.download_size <> 27305904 then
    raise exception 'download_size = % (المتوقّع 27305904)', r.download_size;
  end if;
  if lower(r.download_sha256) <> '40bbb949c6bbbb9714ccf6bd1cb34817c0164707f9a805665bd7985477df506f' then
    raise exception 'download_sha256 مش مطابق: %', r.download_sha256;
  end if;
  raise notice 'ok: build=% version=% size=%', r.latest_build, r.latest_version, r.download_size;
end $$;
