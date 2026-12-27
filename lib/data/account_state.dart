import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
    try {
      final Object? result = await Supabase.instance.client
          .rpc('my_account_state')
          .timeout(_readTimeout);
      final AccountState next = AccountState.fromWire(result);
      state.value = next;
      return next;
    } catch (_) {
      // الدالة مش منشورة، أو مفيش جلسة، أو مفيش نت: مش بنقفل التطبيق
      // على المستخدم بسبب فحص إداري فشل.
      return state.value;
    }
  }

  /// للتست: تثبيت الحالة من غير شبكة.
  @visibleForTesting
  void setForTest(AccountState value) => state.value = value;

  @visibleForTesting
  void resetForTest() => state.value = AccountState.active;
}
