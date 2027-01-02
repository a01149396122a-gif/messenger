-- ROLLBACK لـpatch_214: رجّع صف app_config (id=1) زي ما كان قبل الترحيل.
begin;
update public.app_config c set
  latest_build     = b.latest_build,
  latest_version   = b.latest_version,
  download_url     = b.download_url,
  download_sha256  = b.download_sha256,
  download_size    = b.download_size,
  release_notes    = b.release_notes,
  updated_at       = now()
from public._patch_214_backup b
where c.id = 1;
drop table if exists public._patch_214_backup;
commit;
