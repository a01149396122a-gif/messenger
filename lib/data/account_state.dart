import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// النداء طلع بدور `anon` قبل ما التوكن يتحمّل؟ (42501/401)
///
/// الدوال الممنوحة لـ`authenticated` بس (زي `my_account_state`) بترمي
/// 42501 في الحالة دي — وده «لسه مش جاهز» مش عطل.
bool isAuthNotReadyError(Object error) {
  if (error is PostgrestException) {
    return error.code == '42501' || error.code == '401';
  }
  return false;
}

/// حالة حساب المستخدم الحالي كما يعرفها السيرفر.
enum AccountState {
  active('active'),
  suspended('suspended'),
  banned('banned');

  const AccountState(this.wire);

  final String wire;

  bool get isBlocked => this != AccountState.active;

  static AccountState fromWire(Object? value) {
    for (final AccountState state in values) {
      if (state.wire == value) return state;
    }
    return AccountState.active;
  }
}

/// مصدر واحد لحالة الحساب في التطبيق كله.
///
/// بيقرا `my_account_state()` (patch_141) — دالة security definer بترجّع
/// حالة المستخدم الحالي بس، فمفيش أي قراءة لجدول مش بتاعه. لو الدالة لسه
/// ما اتنشرتش أو مفيش شبكة: الحالة تفضل `active` والتطبيق بيكمل عادي —
/// الحظر الحقيقي على السيرفر مش هنا.
class AccountStateService {
  AccountStateService._();

  /// سقف انتظار قراءة الحالة: معلّق من غير سقف بيسيب الشاشة على «جاري
  /// التحقق» للأبد. الفشل هنا مش قاتل — الحالة تفضل `active`.
  static const Duration _readTimeout = Duration(seconds: 12); // design-lint: ok (مهلة شبكة)

  static final AccountStateService instance = AccountStateService._();

  final ValueNotifier<AccountState> state =
      ValueNotifier<AccountState>(AccountState.active);

  /// آخر قراءة نجحت (أو فشلت) — الشاشة بتستخدمها في زرار «حدّث».
  Future<AccountState> refresh() async {
    // قبل الجلسة الطلب بيطلع بمفتاح anon و`my_account_state` ممنوحة
    // لـ`authenticated` بس، فبيرجع 42501 والحالة تفضل active للأبد —
    // يعني شاشة «الحساب موقوف» ما كانتش بتظهر أبدًا.
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      return state.value;
    }
    // جلسة موجودة بس الدور لسه `anon` (توكن بيترفّر، أو استعادة جلسة في
    // نص الطريق): النداء بيرجع 42501 ويفضل يترمي كل مرة. تدقيق RLS على
    // القاعدة الحقيقية (٣١ ديسمبر) أكد: `my_account_state` ممنوحة
    // لـ`authenticated` بس — `anon_can_execute = false`. فبنستنى الدور
    // يبقى authenticated بدل ما نبعت طلب مضمون إنه يفشل.
    if (session.user.role != 'authenticated') {
      return state.value;
    }
    debugPrint(
      'my_account_state: role='
      '${Supabase.instance.client.auth.currentSession?.user.role ?? "anon"}',
    );
    try {
      final Object? result = await Supabase.instance.client
          .rpc('my_account_state')
          .timeout(_readTimeout);
      final AccountState next = AccountState.fromWire(result);
      state.value = next;
      return next;
    } catch (e) {
      // 42501 معناها إن النداء طلع بدور `anon`: التوكن لسه ما اتحمّلش
      // (إعادة تشغيل أو تجديد توكن). دي مش حاجة نبلّغ عنها — بنستنى
      // `onAuthStateChange` وبنسأل تاني.
      if (isAuthNotReadyError(e)) {
        _retryWhenSignedIn();
        return state.value;
      }
      // الدالة مش منشورة أو مفيش نت: مش بنقفل التطبيق على المستخدم بسبب
      // فحص إداري فشل — بس بنسجّل السبب بدل ما نبلعه.
      debugPrint('my_account_state: القراءة فشلت: $e');
      return state.value;
    }
  }

  StreamSubscription<AuthState>? _authSub;

  /// إعادة السؤال لما الجلسة تبقى جاهزة. مرة واحدة: لو فشل تاني، الشاشة
  /// فيها زرار «حدّث» أصلاً.
  void _retryWhenSignedIn() {
    if (_authSub != null) return;
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((s) {
      final ready = s.event == AuthChangeEvent.signedIn ||
          s.event == AuthChangeEvent.tokenRefreshed ||
          s.event == AuthChangeEvent.initialSession;
      if (!ready) return;
      unawaited(_authSub?.cancel() ?? Future<void>.value());
      _authSub = null;
      unawaited(refresh());
    });
  }

  /// للتست: تثبيت الحالة من غير شبكة.
  @visibleForTesting
  void setForTest(AccountState value) => state.value = value;

  @visibleForTesting
  void resetForTest() => state.value = AccountState.active;
}
