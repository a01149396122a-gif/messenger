import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_error.dart';

/// الجلسة ماتت من ناحية السيرفر — مش «لسه مش جاهز».
///
/// الفرق بين الحالتين هو اللي كان بيفرق بين إعادة محاولة صح ولوب:
/// `42501` بدور `anon` معناها التوكن لسه ما اتحمّلش (إعادة المحاولة صح)،
/// لكن `401`/`PGRST301` وتوكن مخزّن معناها السيرفر رفض الجلسة نفسها
/// (اتلغت من جهاز تاني، أو الـrefresh token خلص).
///
/// قبل كده الحالتين كانوا بيتعاملوا كإعادة محاولة. النتيجة على جهاز
/// حقيقي: ١٥ طلب ٤٠١ في ٤٥ ثانية على `boot_snapshot` و`chat_list`
/// و`my_chat_flags` و`call_sessions`، التوكن بيفضل مخزّن، والقايمة
/// بتتعرض من الكاش مع بانر «حصل خطأ غير متوقع» — ومفيش شاشة دخول.
/// لوب طلبات فاشلة على باقة المستخدم أسوأ من رسالة خطأ.
class SessionExpiry {
  SessionExpiry._();

  /// اللي بيتنادى مرة واحدة لما الجلسة تموت. `app.dart` بيوصّله بالخروج،
  /// والمستمع هناك بيودّي المستخدم لشاشة الدخول.
  static void Function()? onExpired;

  static bool _dead = false;
  static bool _checking = false;

  /// الجلسة ماتت في التطبيق ده. الشاشات اللي بتعيد المحاولة دوريًا
  /// بتقراها عشان توقف بدل ما تفضل تضرب السيرفر بتوكن مرفوض.
  static bool get isDead => _dead;

  /// جلسة جديدة (دخول) بترجّع الحالة لأصلها.
  static void reset() {
    _dead = false;
    _checking = false;
  }

  /// بلّغ إن الجلسة خلصت — بعد محاولة تجديد واحدة.
  ///
  /// التجديد الأول مقصود: توكن منتهي الصلاحية والعميل لسه ما جددّوش مش
  /// «جلسة ميتة»، وخروج المستخدم بسببها كان هيبقى عطل أسوأ من المشكلة.
  /// بنعلّم `_dead` فورًا عشان أي طلب تاني في نفس اللحظة يوقف، وبنرجّعه
  /// لأصله لو التجديد نجح.
  static Future<void> reportExpired() async {
    if (_dead || _checking) return;
    _checking = true;
    _dead = true;
    try {
      final Session? session =
          (await Supabase.instance.client.auth.refreshSession()).session;
      if (session != null) {
        // الجلسة اتجددت: مفيش خروج. الطلب اللي فشل هيتكرر في دورته
        // الجاية (أو لما المستخدم يسحب للتحديث).
        _dead = false;
        _checking = false;
        return;
      }
    } catch (_) {
      // فشل التجديد = الجلسة ميتة فعلًا.
    }
    _checking = false;
    onExpired?.call();
  }

  /// الخطأ معناه «الجلسة ميتة»؟
  ///
  /// شرطين: فيه توكن مخزّن (وإلا ده «لسه بيدخل» مش جلسة ماتت)، والخطأ
  /// نفسه خطأ توكن.
  static bool isExpiredError(Object error, {bool? hasSession}) {
    if (!(hasSession ?? _hasSession())) return false;
    return isTokenError(error);
  }

  /// لو الخطأ جلسة ميتة: بلّغ وارجع `true` عشان المنادي يوقف.
  static bool reportIfExpired(Object error, {bool? hasSession}) {
    if (!isExpiredError(error, hasSession: hasSession)) return false;
    // مش بنستنى التجديد: المنادي لازم يوقف فورًا، والعلم بيتحط قبل أول
    // `await` في `reportExpired`.
    unawaited(reportExpired());
    return true;
  }

  static bool _hasSession() {
    try {
      return Supabase.instance.client.auth.currentSession != null;
    } catch (_) {
      // Supabase لسه ما اتعملش (اختبار وحدة): مفيش جلسة أصلًا.
      return false;
    }
  }

  @visibleForTesting
  static void resetForTest() => reset();
}
