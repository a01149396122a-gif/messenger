/// منطق الفيديو النقي: الامتدادات، الأنواع، والحد الأقصى.
///
/// الملف ده من غير أي بلاجن ولا استدعاء نظام، عشان يتختبر على طول ومن غير
/// جهاز. اللي بيتكلم مع الكاميرا والمنتقي في [VideoService]، واللي بيرفع
/// في [MediaService].
class VideoMedia {
  VideoMedia._();

  /// حد الفيديو الواحد: ٥٠ ميجا.
  ///
  /// أكبر من حد الملفات العادي (١٠ ميجا) لأن الفيديو مش صورة: دقيقة
  /// بمقاس متوسط بتعدي الـ١٠ ميجا. اللي أكبر من كده بيتحول لمرفق عادي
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

  /// هل النوع ده فيديو؟
  static bool isVideoMime(String? mime) =>
      mime != null && mime.toLowerCase().startsWith('video/');

  /// الاسم اللي بيتعرض في الفقاعة والرد والملاحظات.
  static String displayName(String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty ? 'فيديو' : trimmed;
  }
}
