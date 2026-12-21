import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase_config.dart';

/// تهيئة Supabase من أي محرك Flutter.
///
/// الواجهة بتهيّئها في `main()`، لكن الرد من الإشعار بيشتغل في محرك تاني
/// من غير `main()`. التهيئة هنا بتقرا نفس الجلسة المحفوظة على الجهاز،
/// فالمستخدم اللي سجّل دخوله هو نفسه اللي بيبعت الرد.
Future<SupabaseClient?> ensureSupabaseClient() async {
  if (!SupabaseConfig.isConfigured) return null;
  try {
    final client = Supabase.instance.client;
    await _refreshIfExpired(client);
    return client;
  } catch (_) {
    // لسه مش متهيّأة في المحرك ده
  }
  try {
    await Supabase.initialize(
      url: SupabaseConfig.supabaseUrl,
      publishableKey: SupabaseConfig.supabaseAnonKey,
    );
    final client = Supabase.instance.client;
    await _refreshIfExpired(client);
    return client;
  } catch (_) {
    return null;
  }
}

Future<void> _refreshIfExpired(SupabaseClient client) async {
  final session = client.auth.currentSession;
  final expiresAt = session?.expiresAt;
  if (session == null || expiresAt == null) return;
  final expiry = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000);
  if (expiry.isAfter(DateTime.now().add(const Duration(seconds: 30)))) return;
  try {
    await client.auth.refreshSession();
  } catch (_) {
    // لو التجديد فشل، الإرسال هيفشل ويروح للطابور
  }
}
