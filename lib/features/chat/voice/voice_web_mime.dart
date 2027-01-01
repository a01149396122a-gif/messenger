/// نوع الرسالة الصوتية اللي الباكيت بيقبلها، وامتداد اسمها.
///
/// المتصفح بيرجّع نوع التسجيل مع البايتس، ونوعه بيسيب فيه باراميتر كوديك
/// (`audio/mp4;codecs=mp4a`). الباكيت عنده قائمة أنواع صريحة (`audio/mp4`،
/// `audio/aac`، `audio/ogg`، `audio/mpeg`)، فبنشيل الباراميتر قبل الإرسال:
/// السيرفر بيعمل نفس الشي في `media-upload-url`، والعميل بيوقّع الرفع بنفس
/// النوع، فالاتنين لازم يتفقوا على نفس النص.
///
/// أي نوع تاني (زي `audio/webm` اللي كروم القديم بيسجل بيه) بيرجع null:
/// الباكيت بيرفضه، فالأصدق إننا نقول للمستخدم إن المتصفح مش مدعوم بدل ما
/// نرفع ملف هيرجع 415.
({String mime, String ext})? voiceUploadType(String? recordedType) {
  final String declared =
      (recordedType ?? '').split(';').first.trim().toLowerCase();
  return switch (declared) {
    'audio/mp4' => (mime: 'audio/mp4', ext: 'm4a'),
    'audio/aac' => (mime: 'audio/aac', ext: 'aac'),
    'audio/ogg' => (mime: 'audio/ogg', ext: 'ogg'),
    'audio/mpeg' => (mime: 'audio/mpeg', ext: 'mp3'),
    _ => null,
  };
}
