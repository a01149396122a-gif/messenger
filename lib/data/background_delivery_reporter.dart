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
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart' show debugPrint;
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

  /// الـisolate الخلفي بيبدأ من غير Supabase؛ بنعمله تهيئة مرة واحدة.
  ///
  /// `Supabase.initialize` لوحده مش كفاية: استرجاع الجلسة بيعتمد على
  /// تخزين محلي (shared_preferences) وبلَجِنز مسجّلة، والـisolate الخلفي
  /// بيقوم من غيرهم. فكان ممكن يقوم بجلسة فاضية → `no_session` → البلاغ
  /// ما بيتبعتش والتيك يفضل ✓ واحدة بالظبط زي قبل الإصلاح، والتستات
  /// (كلها `debugSend` mock) ما كانتش هتكشف ده.
  ///
  /// فبعد التهيئة بنتأكد من الجلسة، ولو مش موجودة بنسترجعها من التوكن
  /// المحفوظ. لو لسه مفيش جلسة بنرجّع null عشان الفشل يبان مش يتبلع.
  static Future<SupabaseClient?> _ensureClient() async {
    SupabaseClient? client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      // لسه ما اتهيأش في الـisolate ده.
    }
    if (client == null) {
      try {
        // بلَجِنز (shared_preferences) لازم تتسجّل في الـisolate ده قبل
        // أي قراءة من التخزين.
        DartPluginRegistrant.ensureInitialized();
      } catch (_) {
        // مش منصّة موبايل (تست) — بنكمّل.
      }
      try {
        await Supabase.initialize(
          url: SupabaseConfig.supabaseUrl,
          // نفس اللي main.dart بيستخدمه: anonKey بقى deprecated في
          // supabase_flutter، والبوابة بتحسب أي تشخيص جديد.
          publishableKey: SupabaseConfig.supabaseAnonKey,
        );
        client = Supabase.instance.client;
      } catch (error) {
        debugPrint('background delivery: تهيئة Supabase فشلت: $error');
        return null;
      }
    }
    if (client.auth.currentSession != null) return client;

    // **مفيش تجديد للجلسة هنا — بقصد.**
    //
    // `recoverSession` بيصرف الـrefresh token مقابل جلسة جديدة، وSupabase
    // بيدوّر الـrefresh token مع كل تجديد. لو الـisolate الخلفي جدّد بنفس
    // التوكن بتاع الجلسة الرئيسية، الجلسة الرئيسية تبقى لاغية — يعني
    // المستخدم يلاقي نفسه خارج الحساب. وده أسوأ بكتير من بلاغ ضايع.
    //
    // والبلاغ نفسه بقى مش لازم: السيرفر بيسجّل التسليم وقت ما FCM يقبل
    // (`mark_delivered_server` في patch_182)، فده مسار إضافي مش أساسي.
    if (client.auth.currentSession == null) {
      debugPrint('background delivery: مفيش جلسة في الـisolate — البلاغ مش هيتبعت');
      return null;
    }
    return client;
  }
}
