import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'notification_service.dart';
import 'permission_service.dart';
import 'push_health.dart';
import 'push_health_ledger.dart';
import 'push_service.dart';

/// قراءة حقيقية من الجهاز والسيرفر: مفيش أي قيمة مفترضة.
///
/// كل قراءة فاشلة بترجع `null` (مش مقاس) بدل ما تخمّن. الطبقة اللي بتقرا
/// من السيرفر (التوكن) هي الوحيدة اللي بتكلّف طلب شبكة واحد.
Future<PushObservations> readPushObservations() async {
  final ledger = await PushHealthLedger.instance.read();
  final _TokenProbe probe = _tokenFromService();
  final String? token = probe.token;
  final DateTime? savedAt =
      (token == null || token.isEmpty) ? null : await _tokenSavedAt(token);
  final PermissionState? permission =
      await PermissionService.instance.status(AppPermission.notifications);
  final bool? channelBlocked =
      await _withTimeout<bool?>(NotificationService.instance.messagesChannelBlocked());

  return PushObservations(
    // فشل قراءة التوكن مش «مفيش توكن»: الاتنين بيرجّعوا فاضي، والفرق بينهم
    // هو الفرق بين عيب في التطبيق وشيء مش مقاس.
    tokenReadable: probe.readable,
    token: token,
    tokenSavedAt: savedAt,
    backgroundRunAt: ledger.backgroundRunAt,
    permissionGranted: permission == null
        ? null
        : permission == PermissionState.granted,
    channelBlocked: channelBlocked,
    lastOpenReached: ledger.lastOpenReached,
    lastReplyOk: ledger.lastReplyOk,
  );
}

/// نتيجة قراءة التوكن: [readable] بتفرّق بين «مفيش توكن» و«مقدرناش نقرا».
class _TokenProbe {
  const _TokenProbe({required this.readable, this.token});

  const _TokenProbe.unreadable() : readable = false, token = null;

  final bool readable;
  final String? token;
}

/// التوكن من الخدمة اللي سجّلته فعلًا — مش قراءة جديدة من Firebase.
///
/// ليه؟ التوكن اللي يهم هو اللي التطبيق بعته للسيرفر. قراءة تانية من
/// `FirebaseMessaging.getToken()` ممكن تعلّق (جهاز من غير خدمات جوجل بلاي)
/// وتخلي الشاشة تقف، وممكن ترجّع توكن غير اللي اتحفظ. الخدمة بتحتفظ بيه
/// وبترجع تحاول مع كل رجوع للمقدمة.
_TokenProbe _tokenFromService() {
  if (kIsWeb) return const _TokenProbe.unreadable();
  final PushService service = PushService.instance;
  if (!service.attempted) return const _TokenProbe.unreadable();
  return _TokenProbe(readable: true, token: service.currentToken);
}

/// أي قراءة بتعلّق أطول من كده بتتحسب «مش مقاس» بدل ما توقف الشاشة.
Future<T?> _withTimeout<T>(Future<T?> future) async {
  try {
    return await future.timeout(
      const Duration(seconds: 5), // design-lint: ok (مهلة شبكة، مش حركة)
    );
  } catch (error) {
    debugPrint('[push-health] timeout: $error');
    return null;
  }
}

/// وقت آخر تحديث لصف التوكن على السيرفر. null = مش متسجل (أو السؤال فشل).
///
/// RLS بتسمح للمستخدم يقرا صفوفه بس، فمفيش أي احتمال نقرا توكن حد تاني.
Future<DateTime?> _tokenSavedAt(String token) async {
  try {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return null;
    final row = await client
        .from('device_tokens')
        .select('updated_at')
        .eq('token', token)
        .maybeSingle()
        .timeout(const Duration(seconds: 5)); // design-lint: ok (مهلة شبكة، مش حركة)
    final raw = row?['updated_at'];
    if (raw is! String || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  } catch (error) {
    debugPrint('[push-health] saved_at: $error');
    return null;
  }
}
