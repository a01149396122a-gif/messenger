import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../design/numerals.dart';

/// حد سرعة الإرسال اللي السيرفر بيرجّعه (53400) ومعه كم ثانية نستنى.
///
/// الرسالة اللي اتقابلت بالخطأ ده **مش فاشلة**: لازم تفضل في الطابور
/// وتتعاد لوحدها بعد المدة اللي السيرفر حددها. قبل كده كانت بتتعامل كخطأ
/// عام (أو كرفض دائم) فالمستخدم كان بيشوف «مش قادر أبعت» على رسالة
/// صحتهازيادة سرعة بس.
class SendRateLimit {
  const SendRateLimit({required this.retryAfter, required this.message});

  /// المدة اللي السيرفر طلبها. لو مش مذكورة، بنستنى 60 ثانية: نوافذ
  /// الحد في السكيما دقيقة (created_at > now() - interval '1 minute')،
  /// فإعادة المحاولة بعد 10 ثواني كانت بتضرب الحد تاني وتحرق دورة كاملة
  /// على الفاضي.
  final Duration retryAfter;

  /// نص عربي جاهز للعرض: «استنى 12 ثانية».
  final String message;

  /// كود الخطأ من الباك اند.
  static const String code = '53400';

  /// بيرجع التفاصيل لو الخطأ ده حد سرعة، وإلا null.
  static SendRateLimit? from(Object error) {
    final raw = _raw(error);
    if (raw == null) return null;
    if (!_looksLikeRateLimit(raw)) return null;
    final seconds = _secondsFrom(raw) ?? 60;
    final safe = seconds < 1 ? 1 : seconds;
    return SendRateLimit(
      retryAfter: Duration(seconds: safe),
      message: 'استنى ${Ar.number(safe)} ثانية وجرّب تاني',
    );
  }

  /// الخطأ ده حد سرعة؟
  ///
  /// [code] هو المتعارف عليه في السكيما: البحث، جهات الاتصال والـphone
  /// discovery كلهم بيرفعوا `errcode = '53400'`. بس تريجر الرسايل
  /// (`tg_rate_limit_message`) بيرفع استثناء PL/pgSQL عادي، فالـerrcode
  /// بيطلع `P0001` والنص بس هو اللي بيقول `rate limit`. قبل كده كنا
  /// بنقبل `53400` وحده، فالرسالة اللي وقعت تحت الحد كانت بتتعامل كفشل
  /// عام: 3 محاولات وبعدها `failed` — وطابور أوفلاين فيه أكتر من 30
  /// رسالة كان بيضيع كله.
  static bool _looksLikeRateLimit(String raw) {
    if (raw.contains(code)) return true;
    final String lower = raw.toLowerCase();
    // السيرفر بقى بيرجّع 429 كمان (مش 500 بس)، وأي بروكسي ممكن يرجّعه.
    // والقاعدة ممكن ترجّع 500 ونص الرسالة هو اللي بيقول rate limit —
    // الحالتين «استنى»، مش «فشل دائم».
    if (raw.contains('429')) return true;
    if (lower.contains('rate limit') ||
        lower.contains('rate-limit') ||
        lower.contains('too many requests')) {
      return true;
    }
    return raw.contains(_raiseExceptionCode) && lower.contains('rate limit');
  }

  /// errcode الافتراضي لـ`raise exception` من غير `using errcode`.
  static const String _raiseExceptionCode = 'P0001';

  static String? _raw(Object error) {
    if (error is PostgrestException) {
      final parts = <String>[
        error.code ?? '',
        error.message,
        if (error.details != null) jsonEncode(error.details),
        if (error.hint != null) error.hint!,
      ];
      return parts.join(' ');
    }
    final text = error.toString();
    return text.contains(code) || text.contains(_raiseExceptionCode)
        ? text
        : null;
  }

  static int? _secondsFrom(String raw) {
    // الشكل المتوقع: {"retry_after_seconds": 20} أو retry_after_seconds=20
    final match =
        RegExp(r'retry_after_seconds"?\s*[:=]\s*(\d+)').firstMatch(raw);
    if (match != null) return int.tryParse(match.group(1)!);
    return null;
  }
}
