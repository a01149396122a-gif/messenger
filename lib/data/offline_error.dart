import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'media_stalled.dart';
import 'request_timeout.dart';

/// هل الخطأ معناه "مفيش نت" (يستحق الطابور)، ولا خلل حقيقي لازم يظهر؟
///
/// قبل كده أي استثناء مش من Postgrest كان بيتحول لـ"مفيش نت" ويدخل
/// الطابور — يعني خطأ في الكود (TypeError مثلًا) كان بيتبلع ويتبعت تاني
/// للأبد، وساعة ما الداتابيز ترفض مؤقتًا (timeout, deadlock) كان بيفضل
/// عالق في الواجهة بدل ما يتحفظ.
///
/// على الويب المتصفح مش بيرمي SocketException: بيرمي
/// `ClientException: Failed to fetch` أو `TypeError: Failed to fetch`
/// أو `XMLHttpRequest error` — وكلهم لازم يتعرفوا كـ"مفيش نت"، وإلا
/// الرسالة بتظهر "فشلت" والمستخدم مش عارف إن الحل إنه يستنى النت.
bool isOfflineError(Object e) {
  // رفع وقف في النص (سوكت مفتوح ومفيش بايت بيتبعت): نفس معنى "مفيش نت"
  // من ناحية التصرف — الرسالة تدخل الطابور وتتعاد لما الشبكة ترجع.
  // عدّت مهلة الطلب (السيرفر ماردّش): نفس تصرف «مفيش نت» — الطابور
  // بيعيد، والرسالة الخاصة بيه بتظهر للمستخدم من `arabicError`.
  if (e is RequestTimeout) return true;
  if (e is MediaStalled) return true;
  if (e is SocketException || e is TimeoutException || e is HttpException) {
    return true;
  }
  if (e is PostgrestException) {
    const transient = <String>{
      '08000', '08003', '08006', // اتصال
      '40001', '40P01', // deadlock / serialization
      '57014', // استعلام اتلغى
      '53300', '57P01', // الموارد / السيرفر قفل
    };
    return transient.contains(e.code);
  }
  final text = e.toString().toLowerCase();
  return text.contains('socketexception') ||
      text.contains('clientexception') ||
      text.contains('failed host lookup') ||
      text.contains('connection closed') ||
      text.contains('connection refused') ||
      text.contains('timed out') ||
      text.contains('failed to fetch') ||
      text.contains('networkerror') ||
      text.contains('err_internet_disconnected') ||
      text.contains('err_network_changed') ||
      text.contains('xmlhttprequest error');
}

/// توكن منتهي/مش صالح: مش رفض حقيقي — العميل بيجدده لوحده، فالمحاولة
/// الجاية بعد ثواني مش بعد ساعة.
bool isTokenError(Object e) {
  if (e is PostgrestException) {
    final code = (e.code ?? '').toUpperCase();
    final message = e.message.toLowerCase();
    return code == 'PGRST301' ||
        code == '401' ||
        message.contains('jwt') ||
        message.contains('token');
  }
  final text = e.toString().toLowerCase();
  return text.contains('jwt expired') || text.contains('invalid jwt');
}
