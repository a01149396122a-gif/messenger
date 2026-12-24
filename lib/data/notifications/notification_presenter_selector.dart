import 'package:flutter/foundation.dart';

import '../native_notification_bridge.dart';
import 'notification_presenter.dart';

/// بيختار الباك-إند مرة واحدة لكل عرض، ويضمن إن الرجوع للمكتبة بيحصل في
/// الحالة الوحيدة اللي مضمونة: إن الأصلي ماعرضش.
///
/// الراية بتتقرا من `SharedPreferences` الأصلية عن طريق الجسر، مش من
/// `shared_preferences` بتاعة الدارت: الواجهة والـisolate الخلفي بتاع FCM
/// عندهم ذاكرتين مختلفتين، والقيمة لازم تكون واحدة في الاتنين.
final class NotificationPresenterSelector {
  NotificationPresenterSelector({
    required this.native,
    required this.legacy,
    required this.bridge,
  });

  final NotificationPresenter native;
  final NotificationPresenter legacy;
  final NativeNotificationBridge bridge;

  Future<NotificationBackend> readActiveBackend() async {
    try {
      final String raw = await bridge.getNotificationBackend();
      return raw == 'native' ? NotificationBackend.native : NotificationBackend.legacy;
    } catch (e) {
      // الجسر مش متاح: نفشل مقفولين على المسار القديم. الأصلي ماتناداش
      // أصلًا، فمفيش خطر تكرار.
      debugPrint('[NotifSelector] flag read failed, using legacy: $e');
      return NotificationBackend.legacy;
    }
  }

  /// Changes the backend for future displays. Both paths use the same Android
  /// tags/IDs, so a new message replaces the previous backend's chat card.
  Future<void> setBackend(NotificationBackend next) async {
    final bool saved = await bridge.setNotificationBackend(
      next == NotificationBackend.native ? 'native' : 'legacy',
    );
    if (!saved) throw StateError('Could not save notification backend');
  }

  Future<PresentOutcome> presentMessage(MessageNotificationPayload payload) async {
    final NotificationBackend active = await readActiveBackend();
    if (active == NotificationBackend.legacy) {
      return legacy.showMessage(payload);
    }

    final PresentOutcome nativeOutcome = await native.showMessage(payload);
    if (nativeOutcome.canFallback) {
      // الحالة دي بس مضمونة: Kotlin قال إن notify ماتناداش.
      debugPrint(
        '[NotifSelector] native failedNoDisplay (${nativeOutcome.reason}); '
        'falling back to legacy',
      );
      return legacy.showMessage(payload);
    }
    return nativeOutcome;
  }

  Future<PresentOutcome> presentDigest(DigestSummaryPayload payload) async {
    final NotificationBackend active = await readActiveBackend();
    if (active == NotificationBackend.legacy) {
      return legacy.showDigest(payload);
    }
    // الملخّص على المسار الأصلي بيتعمل جوه Kotlin بعد كل عرض.
    return native.showDigest(payload);
  }
}
