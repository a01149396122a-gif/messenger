import 'package:flutter/painting.dart';

/// سقف كاش الصور في الرام.
///
/// فلاتر بيبدأ بـ١٠٠ ميجا و١٠٠٠ صورة — رقم مريح على جهاز قوي وكثير على
/// جهاز ضعيف زي Infinix Hot 60 Pro: ١٠٠ ميجا من رام قليلة معناها إن النظام
/// يقتل التطبيق في الخلفية أو يرمي OOM أثناء سكرول صور.
///
/// ٤٠ ميجا / ٢٠٠ صورة بتغطي شاشة شات كاملة بالصور اللي المستخدم شايفها.
/// اللي بيطرد من الرام بيرجع من كاش القرص، والقرص هو اللي بيمنع التنزيل —
/// مش الرام.
const int kImageCacheMaxBytes = 40 << 20;
const int kImageCacheMaxEntries = 200;

/// بيتنادى مرة واحدة عند الإقلاع (main).
void applyImageCacheBudget(PaintingBinding binding) {
  final ImageCache cache = binding.imageCache;
  cache.maximumSizeBytes = kImageCacheMaxBytes;
  cache.maximumSize = kImageCacheMaxEntries;
}
