import '../domain/models/status.dart';
import 'status_media.dart';

/// بيانات الشريط كاملة: الحالات الظاهرة، أصحابها، واللي أنا شفته.
///
/// الشاشة بتاخد الكائن ده زي ما هو وتجمّعه بـ [buildStatusGroups] — الطبقة دي
/// مبتعرفش حاجة عن الشكل النهائي، والاختبارات بتضرب الاتنين لوحدهم.
class StatusFeed {
  const StatusFeed({
    required this.items,
    required this.authors,
    required this.mySeenIds,
  });

  const StatusFeed.empty()
      : items = const <StatusItem>[],
        authors = const <String, StatusAuthor>{},
        mySeenIds = const <String>{};

  final List<StatusItem> items;
  final Map<String, StatusAuthor> authors;
  final Set<String> mySeenIds;

  bool get isEmpty => items.isEmpty;
}

/// كل الوصول لبيانات الحالات بيعدّي من هنا.
///
/// نفس قاعدة باقي التطبيق: الشاشات مبتعرفش Supabase خالص، وده اللي خلّى
/// الاختبارات تشتغل من غير شبكة (شوف FakeStatusRepository في test/).
abstract class StatusRepository {
  /// الحالات اللي لسه شغالة والمسموح لي أشوفها + حالاتي، مع أصحابها واللي شفته.
  Future<StatusFeed> loadFeed();

  /// نشر حالة نصية. [backgroundColor] قيمة ARGB.
  Future<StatusItem> publishText({
    required String text,
    required int backgroundColor,
  });

  /// نشر صورة أو فيديو (بيرفع الأول على B2) مع تعليق اختياري.
  ///
  /// [abort] بيقطع الرفع لو المستخدم لغى أو قفل الشاشة: بعد الإلغاء مفيش
  /// صف بيتكتب ومفيش ملف بيفضل على التخزين.
  Future<StatusItem> publishMedia({
    required StatusMediaBytes media,
    String? caption,

    /// مدة الفيديو بالملي ثانية لو عرفناها وقت النشر. null مسموح.
    int? durationMs,

    /// مقاس الفيديو الأصلي (بيكسلات) — العارض بيستخدمه لنسبة العرض.
    int? width,
    int? height,
    StatusUploadAbort? abort,
  });

  /// تسجيل مشاهدة — مرة واحدة لكل حالة (المفتاح الأساسي بيمنع التكرار).
  /// بيسكت بهدوء لو الحالة انتهت أو اتشالت قبل ما نوصل.
  Future<void> markViewed(String statusId);

  /// اللي شافوا حالة معيّنة — لصاحب الحالة بس (السياسة في الداتابيز بتمنع غيره).
  Future<List<StatusViewer>> viewers(String statusId);

  /// حذف حالة وملفها.
  Future<void> deleteStatus(StatusItem item);

  /// مسح المنتهي وملفاته. بيرجع عدد اللي اتمسح.
  Future<int> cleanupExpired();

  /// عدد اللي شافوا الحالة (لصاحبها).
  Future<int> viewerCount(String statusId);

  /// رد على حالة: رسالة في المحادثة الفردية اللي بيني وبين صاحب الحالة.
  Future<void> replyToStatus({required StatusItem item, required String text});

  /// إبلاغ عن حالة بسبب من [statusReportReasons]-المكافئ.
  Future<void> reportStatus({required StatusItem item, required String reason});

  /// حفظ الحالة على الجهاز. بيرجع رسالة تتعرض للمستخدم.
  ///
  /// [onProgress] بيتنادى أثناء التنزيل بنسبة 0..1، وnull لما الحجم الكلي
  /// مش معروف (السيرفر مش بيبعته). الشاشة بتعرض النسبة بدل ما تسيب المستخدم
  /// من غير أي إشارة إن الحفظ شغال.
  Future<String> saveStatus(
    StatusItem item, {
    void Function(double? progress)? onProgress,
  });

  /// سطر «مين هيشوف الحالة» اللي بيتعرض في شاشة النشر قبل ما المستخدم ينشر.
  /// null لو مقدرناش نعرف الإعداد (ساعتها السطر ما بيتعرضش).
  Future<String?> audienceLabel();

  /// المكتومين عندي.
  Future<Set<String>> mutedAuthorIds();

  /// هل حالات صاحبها مكتومة عندي؟
  Future<bool> isAuthorMuted(String authorId);

  /// كتم/إلغاء كتم حالات شخص.
  Future<void> setAuthorMuted(String authorId, bool muted);

  // ---------- تفاعلات الحالات ----------
  /// ملخص تفاعلات حالة: الأعداد، وإمبوجي بتاعي، ومين حط كل إمبوجي.
  ///
  /// صاحب الحالة بيشوف الكل؛ غير صاحب الحالة بيشوف تفاعله هو بس (السياسة
  /// في الداتابيز بتفرض ده، والعميل مش بيفلتر بنفسه).
  Future<StatusReactions> reactions(String statusId);

  /// بيضيف/بيشيل/بيبدّل تفاعلي على حالة. بيرجع الإمبوجي الجديد أو null
  /// لو التفاعل اتشال.
  Future<String?> toggleReaction({
    required String statusId,
    required String emoji,
  });

  /// تغييرات تفاعلات الحالة (realtime) — بترجّع status_id لكل تغيير.
  Stream<String> watchReactionChanges(String statusId);
}
