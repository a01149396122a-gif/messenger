/// منطق الفيديو النقي: الامتدادات، الأنواع، والحد الأقصى.
///
/// الملف ده من غير أي بلاجن ولا استدعاء نظام، عشان يتختبر على طول ومن غير
/// جهاز. اللي بيتكلم مع الكاميرا والمنتقي في [VideoService]، واللي بيرفع
/// في [MediaService].
class VideoMedia {
  VideoMedia._();

  /// حد الفيديو الواحد: ٥٠ ميجا.
  ///
  /// أصغر من حد الملفات العادي (١٥٠ ميجا) لأن الفيديو هو اللي بيتضغط:
  /// اللي أكبر من ٥٠ بيتضغط تحت السقف، واللي لسه أكبر بيتحوّل لمرفق عادي
  /// بدل ما يبقى رسالة فاشلة.
  static const int maxBytes = 50 * 1024 * 1024;

  /// الامتدادات اللي منتقي الفيديو بيرجعها على أندرويد وiOS.
  static const List<String> extensions = <String>['mp4', 'mov', 'm4v'];

  /// نوع الفيديو من امتداد الاسم، أو null لو مش فيديو معروف.
  ///
  /// النوع لازم يبقى نوع حقيقي مش application/octet-stream: الباكت بيرفض
  /// أي نوع مش في قائمته بـ 415.
  static String? mimeFor(String name) {
    final dot = name.lastIndexOf('.');
    final ext = dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';
    switch (ext) {
      case 'mp4':
      case 'm4v':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      default:
        return null;
    }
  }

  /// هل القيمة دي مسار تخزين فعلًا (`chat/<chat>/<uid>/<file>`)؟
  ///
  /// مهم لأن المسار هو هوية الملف: أي حاجة تانية — زي اسم ملف لوحده
  /// (`clip.mp4`) — بترجع `400 bad_path` من `media-read-url` ومفيش ميديا
  /// هتشتغل بيها. بنرفضها هنا بدل ما نبعت طلب فاشل.
  static bool looksLikeStoragePath(String value) {
    final v = value.trim();
    if (v.isEmpty || v.length > 512) return false;
    if (v.contains(' ') || v.contains(r'\') || v.contains(':')) return false;
    final parts = v.split('/');
    return parts.length >= 2 && parts.every((part) => part.isNotEmpty);
  }

  /// هل النوع ده فيديو؟
  static bool isVideoMime(String? mime) =>
      mime != null && mime.toLowerCase().startsWith('video/');

  /// الاسم اللي بيتعرض في الفقاعة والرد والملاحظات.
  static String displayName(String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty ? 'فيديو' : trimmed;
  }

  /// أقصى مدة تنفع لو الفيديو المضغوط لسه أكبر من الحد.
  ///
  /// الحجم بيتناسب مع المدة بنفس الجودة، فالمدة المسموحة = مدة الأصل ×
  /// (الحد ÷ حجم المضغوط). بنقرّب لتحت وبأقل دقيقة، عشان الرقم اللي بنقوله
  /// للمستخدم يبقى مضمون مش متفائل.
  static Duration? allowedDuration({
    required Duration? original,
    required int compressedBytes,
    required int maxBytes,
  }) {
    if (original == null || original.inMilliseconds <= 0) return null;
    if (compressedBytes <= 0 || maxBytes <= 0) return null;
    final seconds = original.inSeconds * (maxBytes / compressedBytes);
    if (seconds < 60) return null;
    final minutes = (seconds / 60).floor();
    if (minutes < 1) return null;
    return Duration(minutes: minutes);
  }
}
