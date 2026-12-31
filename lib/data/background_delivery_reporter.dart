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
import 'dart:convert';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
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
    if (client != null) {
      return client.rpc(
        'mark_delivered',
        params: <String, dynamic>{'p_chat': chatId, 'p_seq': seq},
      );
    }
    // **مفيش جلسة جوه الـisolate.** ده مش معناه إن البلاغ مستحيل: الجلسة
    // المحفوظة على الجهاز فيها `access_token` صالح، ومنقدرش نستخدمه عن
    // طريق الـSDK لأن SDK بيجدّد لوحده (والتجديد في الـisolate الخلفي
    // بيلغي جلسة التطبيق الرئيسي — شوف [_ensureClient]).
    //
    // فبنستخدم التوكن المحفوظ زي ما هو على نداء REST واحد. منتهي = مفيش
    // بلاغ (ومش بنجدّد)، والنتيجة بتتسجل في العدّاد فتبان في شاشة التشخيص.
    final String? token = await _storedAccessToken();
    if (token == null) throw StateError('no_session');
    return _postRpc(token, chatId, seq);
  }

  /// مفتاح الجلسة اللي SDK بيحفظه: `sb-<project-ref>-auth-token`.
  @visibleForTesting
  static String get sessionStorageKey =>
      'sb-${Uri.parse(SupabaseConfig.supabaseUrl).host.split('.').first}-auth-token';

  /// التوكن الصالح من نص الجلسة المحفوظ. `null` = مفيش، أو منتهي، أو مش
  /// مقروء — والتلاتة معناهم «منبعتش بلاغ» مش «نبعت بتوكن غلط».
  @visibleForTesting
  static String? accessTokenFromStored(String? raw, {DateTime? now}) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final Object? token = decoded['access_token'];
      if (token is! String || token.isEmpty) return null;
      final Object? expiresAt = decoded['expires_at'];
      if (expiresAt is num) {
        final DateTime expiry = DateTime.fromMillisecondsSinceEpoch(
          expiresAt.toInt() * 1000,
          isUtc: true,
        );
        final DateTime moment = (now ?? DateTime.now()).toUtc();
        // هامش دقيقة: توكن بيموت والطلب في الطريق = 401.
        if (!expiry.isAfter(moment.add(const Duration(seconds: 60)))) {
          return null;
        }
      }
      return token;
    } catch (error) {
      debugPrint('background delivery: قراءة الجلسة فشلت: $error');
      return null;
    }
  }

  static Future<String?> _storedAccessToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return accessTokenFromStored(prefs.getString(sessionStorageKey));
    } catch (error) {
      debugPrint('background delivery: مفيش تخزين: $error');
      return null;
    }
  }

  /// نداء REST مباشر لـ`mark_delivered` بتوكن محفوظ (من غير SDK ومن غير
  /// تجديد). بيرمي لو الرد مش 2xx عشان [_report] يعدّها فشل.
  @visibleForTesting
  static Future<int> Function(String token, String chatId, int seq)? debugPostRpc;

  static Future<Object?> _postRpc(String token, String chatId, int seq) async {
    final post = debugPostRpc;
    if (post != null) {
      final int status = await post(token, chatId, seq);
      if (status < 200 || status >= 300) throw StateError('rpc_$status');
      return status;
    }
    final Uri uri =
        Uri.parse('${SupabaseConfig.supabaseUrl}/rest/v1/rpc/mark_delivered');
    final http.Response response = await http.post(
      uri,
      headers: <String, String>{
        'apikey': SupabaseConfig.supabaseAnonKey,
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(<String, dynamic>{'p_chat': chatId, 'p_seq': seq}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('rpc_${response.statusCode}');
    }
    return response.statusCode;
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
