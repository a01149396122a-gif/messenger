-- ROLLBACK لـpatch_214: رجّع صف app_config (id=1) لقيم 373 اللي كانت قبل الترحيل.
select public.publish_app_update(
  373,
  '0.3.373',
  'https://github.com/a01149396122a-gif/messenger-releases/releases/download/v0.3.373.373-arm64/kokly-0.3.373-arm64-v8a-a51106f.apk',
  '28a2699a495dafd5c283da1ce197f6bce8f5934293a8f51ea468055bd8d13154',
  27284156,
  'الجلسة الميتة: شاشة «جلستك خلصت» بدل لوب طلبات فاشلة · دوسة «حاول تاني» على الميديا بقت طلب واحد · الشات بيفتح على آخر رسالة'
);
