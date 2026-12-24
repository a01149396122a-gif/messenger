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

  /// بيقلب الباك-إند، وبيمسح كروت المحادثات الشغالة من الباك-إند الخارج.
  ///
  /// من غير المسح ده، محادثة واحدة ممكن يبقى عندها كارتين في الدرج بعد
  /// التبديل (واحد من كل مسار) لحد ما رسالة جديدة تيجي.
  Future<void> setBackend(
    NotificationBackend next, {
    Iterable<String> activeChatIds = const <String>[],
  }) async {
    final NotificationBackend prev = await readActiveBackend();
    await bridge.setNotificationBackend(
      next == NotificationBackend.native ? 'native' : 'legacy',
    );
    if (prev == next) return;
    final NotificationPresenter outgoing =
        prev == NotificationBackend.native ? native : legacy;
    for (final String chatId in activeChatIds) {
      await outgoing.cancelChat(chatId);
    }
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
