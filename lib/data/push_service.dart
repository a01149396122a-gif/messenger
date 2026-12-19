import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../firebase_options.dart';
import 'chat_repository.dart';

/// تسجيل توكن الإشعارات.
///
/// الإرسال نفسه مش هنا: الداتابيز هي اللي بتنادي Edge Function لما رسالة
/// تتخزن. هنا بنسجّل توكن الجهاز بس في جدول device_tokens.
///
/// أي فشل هنا بيتبلع بهدوء — الإشعارات تحسين، مش شرط لتشغيل الشات.
class PushService {
  PushService._();

  static final PushService instance = PushService._();

  bool _started = false;
  String? _token;

  Future<void> start(String userId, ChatRepository repository) async {
    if (_started) return;
    if (!FirebaseConfig.isConfigured) return;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: FirebaseConfig.options);
      }

      final messaging = FirebaseMessaging.instance;

      // أندرويد 13+ بيطلب الإذن وقت التشغيل
      await messaging.requestPermission(alert: true, badge: true, sound: true);

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        _token = token;
        await _save(userId, token, repository);
      }

      // التوكن بيتغير لوحده أحيانًا — لازم نحدّثه
      messaging.onTokenRefresh.listen((fresh) {
        _token = fresh;
        _save(userId, fresh, repository);
      });

      _started = true;
    } catch (_) {
      // مفيش بيانات Firebase أو حصل خطأ — نكمّل عادي
    }
  }

  /// وقت تسجيل الخروج: بنشيل التوكن من الداتابيز عشان الجهاز ما يفضلش
  /// بيستقبل إشعارات حساب خرج منه.
  Future<void> unregister(ChatRepository repository) async {
    final token = _token;
    if (token == null || token.isEmpty) return;
    try {
      await repository.unregisterDeviceToken(token: token);
    } catch (_) {
      // لو فشل (نت مثلًا) التوكن هيتشال في أول تسجيل دخول تاني
    }
    _token = null;
    _started = false;
  }

  Future<void> _save(String userId, String token, ChatRepository repository) async {
    try {
      await repository.saveDeviceToken(userId: userId, token: token);
    } catch (_) {
      // لو الجدول أو RLS رفضوا، مش مشكلة حرجة
    }
  }
}
