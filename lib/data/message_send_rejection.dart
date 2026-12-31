import 'package:supabase_flutter/supabase_flutter.dart';

/// رفض السيرفر لرسالة **مستحيل** تنجح بإعادة المحاولة.
///
/// 42501 (صلاحيات/RLS: مش عضو في المحادثة، الطرف التاني حاظر، الحساب مش
/// مفعّل) و403 قرار على الحساب أو المحادثة، مش عطل شبكة. الطابور كان
/// بيعُدّهم «رفض» ويستنى ٣ محاولات وبعدها بيعلّم الرسالة فاشلة بزر «حاول
/// تاني» — زرار مستحيل ينجح، فالمستخدم بيدوس للأبد على حاجة مش هتتبعت.
///
/// النمط هنا زي `CallService.isBlockedCallError`: مطابقة الكود، ونص عربي
/// محايد للمستخدم. الصمت أو «جرّب تاني» أسوأ من سبب مفهوم، وقول «محظور»
/// صريح كان بيكشف حظر حد (نفس السبب اللي في المكالمات).
class PermanentSendRejection {
  const PermanentSendRejection(this.reason);

  /// السبب بلغة المستخدم — بيتعرض في شريط المحادثة جوه الفقاعة.
  final String reason;

  /// نص التريجر اللي بيرفض رسالة بين طرفين واحد منهم حاظر التاني
  /// (`tg_blocked_in_direct` في patch_002).
  static const String blockedText = 'مش مسموح تبعت رسالة في المحادثة دي';

  /// رفض صلاحيات عام: مش عضو، أو الحساب مش مفعّل، أو RLS رفضت الصف.
  static const String notAllowedText = 'مش مسموح تبعت في المحادثة دي';

  /// الأكواد اللي معناها قرار صلاحيات نهائي، مش عطل عابر.
  static const Set<String> permanentCodes = <String>{'403', '42501'};

  /// بيرجّع الرفض لو الخطأ نهائي، وإلا `null`.
  ///
  /// `null` مقصود لكل حاجة تانية (شبكة، مهلة، 5xx، حد سرعة، توكن): دي
  /// حالات بتتحل بإعادة المحاولة، وسلوكها في الطابور مايتغيّرش.
  static PermanentSendRejection? from(Object error) {
    if (error is! PostgrestException) return null;
    final String code = error.code ?? '';
    if (!permanentCodes.contains(code)) return null;
    // 42501 هو كود RLS كمان، فبنطابق النص العربي لما يكون موجود: هو اللي
    // بيقول السبب الحقيقي (حظر) بدل «صلاحيات» المبهمة.
    if (error.message.contains(blockedText)) {
      return const PermanentSendRejection(blockedText);
    }
    return const PermanentSendRejection(notAllowedText);
  }
}
