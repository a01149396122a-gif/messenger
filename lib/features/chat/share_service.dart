import 'package:flutter/services.dart' show Clipboard, ClipboardData;

/// نتيجة محاولة المشاركة.
enum ShareOutcome {
  /// المشاركة حصلت (أو المستخدم قفل الشيت — مش فشل).
  shared,

  /// المستخدم قفل شيت المشاركة (AbortError).
  cancelled,

  /// المتصفح/الجهاز مش بيدعم مشاركة الملفات.
  unsupported,

  /// النداء فشل لسبب تاني.
  failed,
}

/// توقيع دالة المشاركة الأصلية (`media_io.shareMedia`) — بيتحقن عشان
/// المنطق يتست من غير متصفح.
typedef MediaSharer = Future<bool> Function({
  required String? url,
  required String? filePath,
  required String fileName,
  String? text,
});

/// مشاركة نص — توقيع `media_io.shareText`.
typedef TextSharer = Future<bool> Function(String text);

/// قرار المشاركة على الويب — منطق خالص.
///
/// القاعدة اللي الكلاس ده موجود عشانها: **اللينك الموقّع مابيتشاركش
/// صامت**. لينك Supabase عمره ١٥ دقيقة وبيوصل لملف خاص من برّه التطبيق،
/// فمشاركته بديل ساكت عن «المشاركة فشلت» = تسريب، مش عيب عرض.
ShareOutcome decideShareOutcome({
  required bool supported,
  required bool prepared,
  required bool shared,
  required bool cancelled,
}) {
  if (cancelled) return ShareOutcome.cancelled;
  if (shared) return ShareOutcome.shared;
  if (!supported || !prepared) return ShareOutcome.unsupported;
  return ShareOutcome.failed;
}

/// قرار نتيجة مشاركة نص على الويب (`navigator.share`).
///
/// **المهلة مش نجاح.** على ديسكتوب كروم `navigator.share` موجود بس الشيت
/// مش بيفتح والوعد ما بيتردّش؛ الكود القديم كان بيستنى ٩٠ ثانية وبعدين
/// يرجّع `true`، فالواجهة تفكر المشاركة نجحت وما تعملش حاجة — زرار ميّت.
/// و«المستخدم قفل الشيت» (AbortError) مش فشل كمان.
bool webShareSucceeded({required bool settled, required bool aborted}) =>
    settled || aborted;

/// الرسالة اللي بتظهر لما مشاركة الملف مش متاحة. مفيش مشاركة لينك
/// تلقائية — المستخدم هو اللي يقرر ينسخ اللينك أو ينزّل الملف.
const String shareUnsupportedMessage =
    'المشاركة مش متاحة في المتصفح ده — انسخ الرابط أو نزّل الملف';

/// منفذ المشاركة الوحيد للتطبيق: بيحوّل نداء المنصة لقرار، وبيوفّر
/// النسخ الصريح للّينك (بضغطة المستخدم، وهو عارف إنه بينسخ لينك).
class ShareService {
  const ShareService({required MediaSharer share, required TextSharer shareTextHandler})
      : _share = share,
        _shareText = shareTextHandler;

  final MediaSharer _share;
  final TextSharer _shareText;

  /// مشاركة ملف. الـ[url] بيتستخدم للتنزيل بس — مش بيتشارك.
  Future<ShareOutcome> shareFile({
    String? url,
    String? filePath,
    required String fileName,
  }) async {
    final hasSource = filePath != null || (url != null && url.isNotEmpty);
    if (!hasSource) return ShareOutcome.unsupported;
    var shared = false;
    var cancelled = false;
    try {
      shared = await _share(url: url, filePath: filePath, fileName: fileName);
    } catch (error) {
      cancelled = error.toString().contains('AbortError');
    }
    return decideShareOutcome(
      supported: true,
      prepared: true,
      shared: shared,
      cancelled: cancelled,
    );
  }

  /// مشاركة نص/لينك — **بس** لما المستخدم يختار «انسخ الرابط» أو يشارك
  /// نص بنفسه. عمرها ما بتتنادى كبديل صامت عن مشاركة ملف.
  Future<ShareOutcome> shareText(String text) async {
    final body = text.trim();
    if (body.isEmpty) return ShareOutcome.unsupported;
    try {
      final ok = await _shareText(body);
      return ok ? ShareOutcome.shared : ShareOutcome.unsupported;
    } catch (error) {
      return error.toString().contains('AbortError')
          ? ShareOutcome.cancelled
          : ShareOutcome.failed;
    }
  }

  /// نسخ اللينك للحافظة — إجراء صريح بضغطة المستخدم.
  Future<bool> copyLink(String url) async {
    if (url.isEmpty) return false;
    await Clipboard.setData(ClipboardData(text: url));
    return true;
  }
}
