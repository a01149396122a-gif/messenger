/// فتح الروابط الخارجية بأمان.
///
/// كل فتح لرابط بره التطبيق لازم يعدي من هنا. قبل كده أربع مواضع كانت
/// بتنادي `launchUrl(Uri.parse(...))` على أي نص جاي من رسالة أو من
/// ميتاداتا، فـ`javascript:` و`file:` و`intent:` و`content:` كانوا
/// بيوصلوا للمنصة زي أي لينك عادي — على أندرويد `intent:` تحديدًا يقدر
/// يفتح مكوّنات تانية، وعلى الويب `javascript:` بيشتغل في سياق الصفحة.
///
/// القاعدة: http وhttps بس. أي حاجة تانية بترجع null والمستدعي بيعرض
/// رسالته العادية («اللينك مش صالح») بدل ما يفتح.
library;

/// بيرجّع الـUri لو كان رابط ويب حقيقي، وغير كده null.
Uri? externalHttpUri(String? raw) {
  if (raw == null) return null;
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final Uri? uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  // أرقام التليفون والإيميل مسموحة زي واتساب: النص اللي بعد الـscheme
  // لازم يكون فيه حاجة، ومفيش مضيف أصلاً في الحالتين دول.
  if (uri.scheme == 'tel' || uri.scheme == 'mailto') {
    return uri.path.trim().isEmpty ? null : uri;
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  // مضيف فاضي = لينك مش صالح حتى لو الـscheme صح («http://»).
  if (uri.host.isEmpty) return null;
  return uri;
}
