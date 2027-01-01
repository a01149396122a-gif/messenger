import 'dart:async';
import 'dart:io';

import '../supabase_config.dart';

/// طلب HEAD خفيف على نقطة صحة Supabase (بدون مفتاح ولا بيانات).
///
/// أرخص من أي استعلام على الداتابيز: مفيش صفوف ولا صلاحيات، وأي رد —
/// حتى 401 أو 404 — معناه إن فيه شبكة فعلًا. اللي بيهمنا هو هل الطلب
/// وصل، مش إيه اللي رجع.
///
/// مهلة قصيرة (٤ ثواني): ده فحص حالة، مش عملية مستخدم.
Future<bool> probeLink({
  Uri? url,
  Duration timeout = const Duration(seconds: 4), // design-lint: ok (مهلة شبكة، مش حركة)
}) async {
  final target = url ??
      Uri.parse('${SupabaseConfig.supabaseUrl}/auth/v1/health');
  final client = HttpClient()
    ..connectionTimeout = timeout
    ..idleTimeout = timeout;
  try {
    final request = await client.headUrl(target).timeout(timeout);
    final response = await request.close().timeout(timeout);
    await response.drain<void>();
    return true;
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}
