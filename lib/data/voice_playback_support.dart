/// نوع الرسالة الصوتية: إيه اللي المشغّل بيعرف يشغّله، وإزاي نعرف النوع
/// لما المخزّن يبقى فاضي أو غريب.
///
/// **ليه الملف ده:** الرسالة الصوتية بتتخزن بنوع الملف اللي الإنكودر طلعه،
/// و`just_audio` (Media3 على أندرويد، AVFoundation على iOS، `<audio>` على
/// الويب) بيفك الترميز من المحتوى نفسه. المشكلة كانت في الطبقات اللي فوق:
/// الرسايل القديمة اتخزنت بـ`audio/mpeg` (٣ رسايل) أو بنوع فاضي (٢) على
/// القاعدة، والقايمة اللي كان الكود بيعتمد عليها (`mp4`/`aac`/`ogg`) مش
/// فيهم `mpeg` — فالنوع كان بيعدّي من غير ما حد يشغّله.
///
/// القاعدة هنا:
/// 1. النوع المخزّن لو `audio/*` هو الأولوية (بعد شيل الباراميتر والمرادفات).
/// 2. لو مش صوت أو فاضي → بنستنتجه من امتداد `media_path`.
/// 3. لو لسه مش معروف → **بنجرّب التشغيل** بدل ما نرفض من الأول: المشغّل
///    بيرجّع خطأ مفهوم، وده أصدق من زرار تشغيل غايب.
///
/// الملف ده نقي (مفيش أي import) عشان يشتغل على الويب والموبايل ويتختبر
/// من غير Flutter.
library;

/// الأنواع اللي المشغّل بيعرف يشغّلها، بعد [normalizeAudioMime].
///
/// كلها أنواع صوتية حقيقية بيفكّها Media3/AVFoundation. المتصفح بيفكّها كلها
/// ما عدا `3gpp`/`amr`/`caf` (بيوقفها على المتصفح نفسه، مش على التطبيق)،
/// فالقايمة بتقول «الشات بيعرض زرار تشغيل» والمشغّل هو اللي بيقول رأيه
/// الأخير في التشغيل.
const Set<String> voicePlayableMimes = <String>{
  'audio/mp4',
  'audio/aac',
  'audio/aacp',
  'audio/mpeg',
  'audio/ogg',
  'audio/opus',
  'audio/wav',
  'audio/webm',
  'audio/3gpp',
  'audio/amr',
  'audio/x-caf',
};

/// الامتداد (من غير نقطة، بحروف صغيرة) → النوع.
///
/// ده اللي بيغطي الرسايل اللي الـmime بتاعها فاضي: الملف نفسه على التخزين
/// اسمه فيه امتداد، والامتداد دليل أقوى من ميتاداتا ضايعة.
const Map<String, String> audioMimeByExtension = <String, String>{
  'mp3': 'audio/mpeg',
  'mp2': 'audio/mpeg',
  'mpga': 'audio/mpeg',
  'm4a': 'audio/mp4',
  'm4b': 'audio/mp4',
  'mp4': 'audio/mp4',
  'aac': 'audio/aac',
  'ogg': 'audio/ogg',
  'oga': 'audio/ogg',
  'opus': 'audio/ogg',
  'wav': 'audio/wav',
  'webm': 'audio/webm',
  'weba': 'audio/webm',
  '3gp': 'audio/3gpp',
  '3gpp': 'audio/3gpp',
  'amr': 'audio/amr',
  'caf': 'audio/x-caf',
};

/// امتدادات الصوت المعروفة — نفس مفاتيح [audioMimeByExtension].
///
/// مكتوبة صريحة (مش متولّدة من الخريطة) عشان تفضل `const` وتتقرا في مكان
/// واحد من غير حساب وقت تشغيل.
const Set<String> voiceAudioExtensions = <String>{
  'mp3',
  'mp2',
  'mpga',
  'm4a',
  'm4b',
  'mp4',
  'aac',
  'ogg',
  'oga',
  'opus',
  'wav',
  'webm',
  'weba',
  '3gp',
  '3gpp',
  'amr',
  'caf',
};

/// النوع المخزّن بشكله القياسي: من غير باراميتر الكوديك، بحروف صغيرة،
/// والمرادفات على اسم واحد.
///
/// المتصفح بيرجّع `audio/mp4;codecs=mp4a`، ونظام الملفات بيرجّع
/// `audio/x-m4a` و`audio/mp3` — كلهم نفس الحاجة، ولو ماوحّدناهمش القايمة
/// مش هتلاقيهم.
String normalizeAudioMime(String? raw) {
  final String declared = (raw ?? '').split(';').first.trim().toLowerCase();
  if (declared.isEmpty) return '';
  return switch (declared) {
    'audio/mp3' ||
    'audio/x-mp3' ||
    'audio/x-mpeg' ||
    'audio/mpeg3' => 'audio/mpeg',
    'audio/m4a' ||
    'audio/x-m4a' ||
    'audio/x-mp4' ||
    'audio/mp4a-latm' => 'audio/mp4',
    'audio/x-wav' || 'audio/wave' || 'audio/vnd.wave' => 'audio/wav',
    'audio/x-ogg' || 'audio/vorbis' => 'audio/ogg',
    'audio/x-aac' => 'audio/aac',
    'audio/x-3gpp' || 'audio/3gp' => 'audio/3gpp',
    _ => declared,
  };
}

/// امتداد المسار (من غير نقطة، بحروف صغيرة)، أو فاضي لو مفيش امتداد.
///
/// بيتعامل مع الروابط: بيشيل `?query` و`#fragment` قبل ما يقرا الامتداد.
String audioPathExtension(String? path) {
  final String raw = (path ?? '').trim();
  if (raw.isEmpty) return '';
  String clean = raw.split('?').first.split('#').first;
  // الرابط الموقّع ممكن ينتهي بشرطة مائلة: مش امتداد.
  while (clean.endsWith('/')) {
    clean = clean.substring(0, clean.length - 1);
  }
  final int dot = clean.lastIndexOf('.');
  final int slash = clean.lastIndexOf('/');
  if (dot <= slash || dot == clean.length - 1) return '';
  return clean.substring(dot + 1).toLowerCase();
}

/// النوع من امتداد المسار، أو فاضي لو الامتداد مش صوت معروف.
String audioMimeFromPath(String? path) =>
    audioMimeByExtension[audioPathExtension(path)] ?? '';

/// النوع اللي التشغيل هيمشي بيه: المخزّن لو صوت، وإلا اللي المسار بيقوله.
///
/// `null` معناها «مفيش أي دليل» — مش «مش صوت».
String? voicePlaybackMime({String? storedMime, String? path}) {
  final String stored = normalizeAudioMime(storedMime);
  if (stored.startsWith('audio/')) return stored;
  final String byPath = audioMimeFromPath(path);
  return byPath.isEmpty ? null : byPath;
}

/// النوع ده من الأنواع اللي المشغّل بيعرفها؟
bool isVoicePlaybackMime(String? mime) =>
    voicePlayableMimes.contains(normalizeAudioMime(mime));

/// النوع معروف إنه **مش** صوت (صورة/فيديو/مستند)؟
///
/// `application/octet-stream` مستثنى: ده «مش عارف» مش «مش صوت» — بعض
/// الأجهزة والمتصفحات بتبعته لكل ملف، والرسالة الصوتية بتبقى سليمة.
bool isKnownNonAudioMime(String? raw) {
  final String mime = normalizeAudioMime(raw);
  if (mime.isEmpty || mime.startsWith('audio/')) return false;
  if (mime == 'application/octet-stream') return false;
  return mime.startsWith('image/') ||
      mime.startsWith('video/') ||
      mime.startsWith('application/') ||
      mime.startsWith('text/');
}

/// هل نجرّب تشغيل الرسالة دي؟
///
/// بنجرّب في كل الحالات إلا لما النوع يقول صورة/فيديو/مستند والمسار كمان
/// مش بيقول صوت. النوع المجهول (فاضي أو غريب) **بيتجرّب**: ده كان سبب ٥
/// رسايل صوت بتظهر في الشات ومفيش فيها زرار تشغيل يعمل حاجة.
bool shouldAttemptVoicePlayback({String? storedMime, String? path}) {
  if (path == null || path.trim().isEmpty) return false;
  if (voicePlaybackMime(storedMime: storedMime, path: path) != null) {
    return true;
  }
  return !isKnownNonAudioMime(storedMime);
}

/// الامتداد اللي بيتحفظ بيه الملف المسجّل عشان يطابق نوعه.
///
/// `audio/mpeg` اسمه `mp3`، و`audio/mp4` اسمه `m4a` — والاسم الغلط كان
/// بيخلي ملف MP3 اسمه `.m4a`، وده بيلخبط أي حاجة بتعتمد على الامتداد
/// (المشاركة، الحفظ على الجهاز، المتصفح).
String audioExtensionForMime(String? mime) {
  final String normalized = normalizeAudioMime(mime);
  return switch (normalized) {
    'audio/mpeg' => 'mp3',
    'audio/mp4' => 'm4a',
    'audio/aac' || 'audio/aacp' => 'aac',
    'audio/ogg' || 'audio/opus' => 'ogg',
    'audio/wav' => 'wav',
    'audio/webm' => 'webm',
    'audio/3gpp' => '3gp',
    'audio/amr' => 'amr',
    'audio/x-caf' => 'caf',
    // الإنكودر الافتراضي في التطبيق AAC جوه mp4، والنوع الفاضي بياخد
    // نفس الامتداد بدل اسم من غير امتداد.
    _ => 'm4a',
  };
}
