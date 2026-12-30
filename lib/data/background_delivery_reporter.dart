/// بلاغ «وصلت» من الإشعار، والتطبيق مقفول.
///
/// المشكلة اللي الملف ده بيقفلها: الإشعار في الخلفية كان بيتعرض عن طريق
/// الـisolate بتاع Firebase (`push_service.dart`)، والبلاغ عن التسليم
/// (`mark_delivered`) كان بيتبعت من [DeliveryMarker] — وده بيشتغل جوه
/// التطبيق بس. يعني جهاز مقتول أو في الخلفية كان **بياخد الإشعار** والسيرفر
/// **مايعرفش إنه استلم**، والمُرسل يفضل شايف ✓ واحدة.
///
/// الجهاز هنا فعلًا استلم: الإشعار اتبنى من الحمولة نفسها. فالبلاغ صادق.
///
/// كل حاجة هنا best-effort: أي فشل (مفيش نت، جلسة منتهية، الـisolate مش
/// مسموح له) بيرجّع false بهدوء. البلاغ اللي بيحصل لما التطبيق يفتح
/// (`_adoptChats`) بيغطي بعد كده.
library;

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase_config.dart';
import 'push_diagnostics.dart';

/// بتبعت بلاغ التسليم من الـisolate الخلفي.
class BackgroundDeliveryReporter {
  BackgroundDeliveryReporter({Future<Object?> Function(String chatId, int seq)? send})
      : _send = send ?? _rpcMarkDelivered;

  static final BackgroundDeliveryReporter instance = BackgroundDeliveryReporter();

  final Future<Object?> Function(String chatId, int seq) _send;

  /// خطّاف اختبار: بيستبدل النداء الحقيقي.
  static Future<Object?> Function(String chatId, int seq)? debugSend;

  /// بيرجّع true لو البلاغ اتبعت.
  ///
  /// [seq] من حمولة الإشعار. صفر أو null معناه حمولة قديمة/ناقصة —
  /// منبلّغش برقم مش عارفينه.
  Future<bool> report(String chatId, int? seq) async {
    if (chatId.isEmpty || seq == null || seq <= 0) return false;
    final send = debugSend ?? _send;
    try {
      await send(chatId, seq).timeout(
        const Duration(seconds: 5), // design-lint: ok (مهلة نداء شبكة، مش حركة)
      );
      unawaited(PushDiagnostics.instance.recordDelivery(ok: true));
      return true;
    } catch (error) {
      // مفيش نت أو الجلسة مش متاحة: مش بنوقف الإشعار ولا بنرمي — بس
      // بنعدّها. قبل كده `true` كانت بتترجع على no-op، والتستات بتعدّي
      // على بلاغ ما اتبعتش.
      unawaited(PushDiagnostics.instance.recordDelivery(
        ok: false,
        detail: error.runtimeType.toString(),
      ));
      return false;
    }
  }

  static Future<Object?> _rpcMarkDelivered(String chatId, int seq) async {
    final SupabaseClient? client = await _ensureClient();
    // null معناه «مفيش جلسة في الـisolate ده» — ده مش نجاح. زمان كانت
    // بترجّع null بهدوء و`report` بتعتبرها نجاح.
    if (client == null) throw StateError('no_session');
    return client.rpc(
      'mark_delivered',
      params: <String, dynamic>{'p_chat': chatId, 'p_seq': seq},
    );
  }

  /// الـisolate الخلفي بيبدأ من غير Supabase؛ بنعمله تهيئة مرة واحدة
  /// (الجلسة بتترجع من التخزين، فالتوكن موجود).
  static Future<SupabaseClient?> _ensureClient() async {
    try {
      return Supabase.instance.client;
    } catch (_) {
      // لسه ما اتهيأش في الـisolate ده.
    }
    try {
      await Supabase.initialize(
        url: SupabaseConfig.supabaseUrl,
        // نفس اللي main.dart بيستخدمه: anonKey بقى deprecated في
        // supabase_flutter، والبوابة بتحسب أي تشخيص جديد.
        publishableKey: SupabaseConfig.supabaseAnonKey,
      );
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }
}
