import 'package:supabase_flutter/supabase_flutter.dart';

/// توكن الـ realtime للقنوات الخاصة.
///
/// أي جدول عليه RLS مش بيبعت أحداث على قناة عامة: لازم القناة تكون
/// `private: true` والاتصال نفسه شايل توكن المستخدم، وإلا الاشتراك بيفضل
/// شغال ومفيش أي حدث بيوصل. النداء ده بيحط التوكن على سوكت الـ realtime،
/// وبيتعادى بعد الدخول وبعد أي تحديث للجلسة وقبل فتح أي قناة خاصة.
class RealtimeAuth {
  RealtimeAuth._();

  static Future<void> sync() async {
    try {
      final client = Supabase.instance.client;
      final token = client.auth.currentSession?.accessToken;
      if (token == null || token.isEmpty) return;
      await client.realtime.setAuth(token);
    } catch (_) {
      // من غير التوكن القنوات العامة بس هي اللي هتشتغل؛ مش سبب لوقف حاجة.
    }
  }
}
