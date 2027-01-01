import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../native_notification_bridge.dart';
import 'notification_presenter.dart';

/// بيرسم إشعار رسالة على المسار القديم (flutter_local_notifications).
///
/// الكود الفعلي (build الإشعار + النسخة العامة + تسجيل الملخّص) عايش في
/// `NotificationService`، وبيتبعت هنا كدالة عشان الواجهة تفضل واحدة.
typedef LegacyShowMessageFn = Future<bool> Function(
  MessageNotificationPayload payload,
);

typedef LegacyShowDigestFn = Future<bool> Function(DigestSummaryPayload payload);
typedef LegacyCancelChatFn = Future<void> Function(String chatId);

/// المسار القديم: المكتبة، بنفس الشكل اللي كان موجود قبل التحويل.
///
/// حتى على المسار ده، الحجز في السجل الأصلي بيتم الأول: الواجهة والـisolate
/// الخلفي بيتشاركوا نفس السجل، فلو الواجهة عرضت الرسالة والـFCM isolate
/// حاول يعرضها تاني بعد ثانية، التاني بيتسكّت. من غير الحجز ده كان القفل
/// الوحيد هو `NotifiedLog` بتاع الدارت — وده ذاكرة isolate واحد.
final class LegacyFlNotificationPresenter implements NotificationPresenter {
  LegacyFlNotificationPresenter({
    required NativeNotificationBridge ledgerBridge,
    required FlutterLocalNotificationsPlugin plugin,
    required LegacyShowMessageFn showMessageImpl,
    required LegacyShowDigestFn showDigestImpl,
    required LegacyCancelChatFn cancelChatImpl,
    required LegacyCancelChatFn revokeMessageImpl,
  })  : _ledger = ledgerBridge,
        _plugin = plugin,
        _showMessageImpl = showMessageImpl,
        _showDigestImpl = showDigestImpl,
        _cancelChatImpl = cancelChatImpl,
        _revokeMessageImpl = revokeMessageImpl;

  final NativeNotificationBridge _ledger;
  final FlutterLocalNotificationsPlugin _plugin;
  final LegacyShowMessageFn _showMessageImpl;
  final LegacyShowDigestFn _showDigestImpl;
  final LegacyCancelChatFn _cancelChatImpl;
  final LegacyCancelChatFn _revokeMessageImpl;

  @override
  NotificationBackend get backend => NotificationBackend.legacy;

  /// للمختبارات/الاستدعاء الداخلي: البلجن اللي المسار ده بيرسم عليه.
  FlutterLocalNotificationsPlugin get plugin => _plugin;

  /// The sole adapter allowed to call the local notifications plugin's show API.
  static Future<void> display(
    FlutterLocalNotificationsPlugin plugin, {
    required int id,
    required String title,
    required String body,
    required String payload,
    required NotificationDetails details,
  }) => plugin.show(
    id: id, title: title, body: body, payload: payload, notificationDetails: details,
  );

  @override
  Future<PresentOutcome> showMessage(MessageNotificationPayload payload) async {
    String? token;
    try {
      final Map<String, Object?> claim = await _ledger.claimNotification(
        dedupeKey: payload.dedupeKey,
        chatId: payload.chatId,
        messageId: payload.messageId,
        backend: 'legacy',
      );
      final Object? status = claim['status'];
      if (status == 'already_posted' || status == 'in_flight') {
        return PresentOutcome(
          PresentOutcomeKind.suppressedDuplicate,
          reason: '$status',
        );
      }
      if (status == 'acquired') {
        token = claim['claimToken'] as String?;
      }
      // أي حالة تانية (`unavailable`/`unsupported`): السجل مش متاح على
      // المنصة دي، فبنكمل بالقفل الداخلي (`NotifiedLog`) زي الأول.
    } catch (_) {
      // نفس الكلام: الجسر نفسه بيرمي على منصة غير أندرويد.
    }

    try {
      final bool shown = await _showMessageImpl(payload);
      if (!shown) {
        if (token != null) {
          await _ledger.releaseNotificationClaim(
            dedupeKey: payload.dedupeKey,
            claimToken: token,
          );
        }
        return const PresentOutcome(
          PresentOutcomeKind.failedNoDisplay,
          reason: 'legacy_not_shown',
        );
      }
      if (token != null) {
        await _ledger.markNotificationPosted(
          dedupeKey: payload.dedupeKey,
          claimToken: token,
        );
      }
      return const PresentOutcome(PresentOutcomeKind.posted);
    } catch (e) {
      // The platform may have posted before its response failed.
      return PresentOutcome(
        PresentOutcomeKind.failedAmbiguous,
        reason: 'legacy_error:$e',
      );
    }
  }

  @override
  Future<PresentOutcome> showDigest(DigestSummaryPayload payload) async {
    try {
      await _showDigestImpl(payload);
      return const PresentOutcome(PresentOutcomeKind.posted);
    } catch (e) {
      // الملخّص تحسين مش شرط: فشله مايوقفش أي حاجة.
      return PresentOutcome(
        PresentOutcomeKind.failedNoDisplay,
        reason: 'digest_error:$e',
      );
    }
  }

  @override
  Future<void> cancelChat(String chatId) => _cancelChatImpl(chatId);

  @override
  Future<void> revokeMessage({required String chatId, required String messageId}) =>
      _revokeMessageImpl(chatId);
}
