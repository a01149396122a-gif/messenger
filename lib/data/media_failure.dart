/// تصنيف فشل قراءة ميديا إلى اللي المستخدم محتاج يعرفه فعلًا.
///
/// قبل كده كل فشل (صلاحية مرفوضة، شبكة قطعت، ملف تلف) كان بيطلع نفس
/// الأيقونة ونفس النص، فالمستخدم — والمراجع — ماكانوش يقدرون يفرّقوا بين
/// «مش مسموح لك» و«جرّب تاني لما النت يرجع».
library;

enum MediaFailureKind {
  /// صلاحية/ممنوع (403): إعادة المحاولة بنفس الصلاحية مش هتنفع.
  forbidden,

  /// شبكة: إعادة المحاولة بتنفع.
  network,

  /// الملف مش موجود أصلًا (404 / اتشال).
  missing,

  /// بايتات تالفة: إعادة المحاولة هتنزّل نفس التالف.
  corrupt,

  /// مش معروف.
  unknown,

  /// الجلسة مش موجودة عند GoTrue: `media-read-url` بيرجّع 401
  /// `not_signed_in` حتى بعد محاولة تجديد الجلسة. إعادة المحاولة بنفس
  /// التوكن مش هتنجح — المستخدم محتاج يدخل تاني.
  sessionExpired
}

/// سبب الفشل كما سجّله `MediaCache` (`http_403`، `SocketException…` …).
MediaFailureKind classifyMediaFailure(String? reason) {
  final String r = (reason ?? '').toLowerCase();
  if (r.isEmpty) return MediaFailureKind.unknown;

  // التخزين بيبعت الأسباب بصيغتين تانيين غير `http_<code>`:
  //   `download_<status>` و`read_url_<status>_<code>` (media_storage.dart).
  // من غيرهم فشل 403 كان بيتصنّف «مجهول» فيطلع «مش قادر أحمّل الملف»
  // بدل «مش مسموح» — وهو نفس العيب اللي المستخدم شكا منه.
  // الجلسة المبطّلة قبل أي تصنيف تاني: `read_url_401_not_signed_in` كانت
  // بتتصنّف «forbidden» فيطلع «مش مسموح تشوف الملف ده» — والمستخدم ممنوع
  // من حاجة هو صاحبها. الصح: جلسته خلصت.
  if (r.contains('not_signed_in') || r.contains('session_expired')) {
    return MediaFailureKind.sessionExpired;
  }
  if (r.startsWith('http_403') ||
      r.startsWith('http_401') ||
      r.startsWith('download_403') ||
      r.startsWith('download_401') ||
      r.startsWith('read_url_403') ||
      r.startsWith('read_url_401') ||
      r.contains('forbidden') ||
      r.contains('unauthorized') ||
      r.contains('permission') ||
      r.contains('rls')) {
    return MediaFailureKind.forbidden;
  }
  if (r.startsWith('http_404') ||
      r.startsWith('download_404') ||
      r.startsWith('read_url_404') ||
      r == 'not_found' ||
      r.contains('not found') ||
      r.contains('missing')) {
    return MediaFailureKind.missing;
  }
  // مسار مش مدعوم أو مش في التخزين: `media-read-url` بيرجّع 400 bad_path
  // للمسارات اللي شكلها مش متعارف عليه، وB2 بيرجّع 400/`no_such_key` لملف
  // اتشال. الحالتين إعادة المحاولة فيهم بترجع نفس الرد للأبد — قبل كده
  // كانوا بيتصنّفوا «شبكة» فالمستخدم يشوف «حاول تاني» لملف عمره ما هيجي.
  if (r.startsWith('http_400') ||
      r.startsWith('download_400') ||
      r.startsWith('read_url_400') ||
      r.contains('bad_path') ||
      r.contains('unsupported') ||
      r.contains('no_such_key')) {
    return MediaFailureKind.missing;
  }
  if (r == 'corrupt_webp' ||
      r == 'short_read' ||
      r.contains('corrupt') ||
      r.contains('invalid image')) {
    return MediaFailureKind.corrupt;
  }
  if (r.startsWith('download_') ||
      r.startsWith('read_url_') ||
      r.contains('socket') ||
      r.contains('timeout') ||
      r.contains('timed out') ||
      r.contains('network') ||
      r.contains('connection') ||
      r.contains('host lookup') ||
      r.contains('clientexception') ||
      r.contains('failed host')) {
    return MediaFailureKind.network;
  }
  return MediaFailureKind.unknown;
}

/// النص اللي بيتعرض للمستخدم.
String mediaFailureLabel(MediaFailureKind kind) => switch (kind) {
      MediaFailureKind.forbidden => 'مش مسموح تشوف الملف ده',
      MediaFailureKind.network => 'مفيش اتصال — حاول تاني',
      MediaFailureKind.missing => 'الملف مش موجود',
      MediaFailureKind.corrupt => 'الملف تلف',
      MediaFailureKind.sessionExpired => 'جلستك انتهت — سجّل دخول تاني',
      MediaFailureKind.unknown => 'مش قادر أحمّل الملف',
    };

/// إعادة المحاولة مفيدة؟
bool mediaFailureRetryable(MediaFailureKind kind) =>
    kind == MediaFailureKind.network || kind == MediaFailureKind.unknown;

/// سبب مختصر يتحط تحت العنوان (بيتاخد من رسالة التخزين من غير زخرفة).
String mediaFailureHint(MediaFailureKind kind, String? reason) {
  final String r = (reason ?? '').trim();
  return switch (kind) {
    MediaFailureKind.forbidden => 'صلاحية القراءة مرفوضة',
    MediaFailureKind.network => 'الشبكة قطعت وسط التحميل',
    MediaFailureKind.missing => 'المسار مش موجود في التخزين',
    MediaFailureKind.corrupt => 'البيانات اللي نزلت مش صورة سليمة',
    MediaFailureKind.sessionExpired => 'الجلسة اتلغت من السيرفر',
    MediaFailureKind.unknown => r.isEmpty ? 'من غير سبب معروف' : r,
  };
}
