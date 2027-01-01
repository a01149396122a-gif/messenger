import 'dart:async';

import '../native_notification_bridge.dart';
import 'notification_presenter.dart';

/// المسار الأصلي: كارت MessagingStyle لكل محادثة عن طريق `rasayel/native_bridge`.
///
/// كل نداء بيتحوّل لحالة صريحة من Kotlin. الفرق المهم: `failed_no_display`
/// معناها إن `NotificationManager.notify` ماتناداش (فالرجوع للمكتبة آمن)،
/// وأي فشل تاني (`timeout` أو استثناء بعد الرد) معناه إن الإشعار ممكن يكون
/// ظهر — والرجوع ساعتها هو اللي بيعمل الإشعار المكرر.
final class NativeNotificationPresenter implements NotificationPresenter {
  NativeNotificationPresenter(this._bridge);

  final NativeNotificationBridge _bridge;

  /// سقف انتظار الرد. أطول من كده معناه إن العملية عالقة، والقرار الصح
  /// ساعتها «مش عارفين» مش «نعرض من تاني».
  static const Duration ipcTimeout = Duration(seconds: 5);

  @override
  NotificationBackend get backend => NotificationBackend.native;

  @override
  Future<PresentOutcome> showMessage(MessageNotificationPayload payload) async {
    try {
      final Map<String, Object?> res = await _bridge
          .showMessageWithStatus(
            chatId: payload.chatId,
            messageId: payload.messageId,
            senderName: payload.senderName,
            chatTitle: payload.chatTitle,
            body: payload.body,
            channelId: payload.channelId,
            ownerId: payload.ownerId,
            isGroup: payload.isGroup,
            playSound: payload.playSound,
            vibrate: payload.vibrate,
            timestamp: DateTime.fromMillisecondsSinceEpoch(payload.timestampMs),
            avatarBytes: payload.avatarBytes,
          )
          .timeout(ipcTimeout);
      return mapStatus(res);
    } on TimeoutException {
      return const PresentOutcome(
        PresentOutcomeKind.failedAmbiguous,
        reason: 'ipc_timeout',
      );
    } catch (e) {
      return PresentOutcome(
        PresentOutcomeKind.failedAmbiguous,
        reason: 'bridge_exception:$e',
      );
    }
  }

  /// الملخّص المجمّع ملك الجسر نفسه.
  ///
  /// `updateSummaryNotification` في Kotlin بيحسب الملخّص من سجل المحادثات
  /// بعد كل عرض، فالدارت مابيعرضش ملخّص تاني على المسار الأصلي (وإلا كان
  /// عندنا ملخّصين لنفس الحاجة على قناتين مختلفتين).
  @override
  Future<PresentOutcome> showDigest(DigestSummaryPayload payload) async {
    return const PresentOutcome(
      PresentOutcomeKind.posted,
      reason: 'native_summary_internal',
    );
  }

  @override
  Future<void> cancelChat(String chatId) async {
    await _bridge.cancelChatNotification(chatId);
  }

  @override
  Future<void> revokeMessage({required String chatId, required String messageId}) {
    return _bridge.revokeMessageNotification(
      chatId: chatId,
      messageId: messageId,
    );
  }

  /// تحويل حالة Kotlin لنتيجة مفهومة للدارت.
  static PresentOutcome mapStatus(Map<String, Object?> res) {
    final String? status = res['status'] as String?;
    final String? reason = res['reason'] as String?;
    switch (status) {
      case 'posted':
        return const PresentOutcome(PresentOutcomeKind.posted);
      case 'suppressed_duplicate':
        return PresentOutcome(
          PresentOutcomeKind.suppressedDuplicate,
          reason: reason,
        );
      case 'suppressed_muted':
        return PresentOutcome(
          PresentOutcomeKind.suppressedMuted,
          reason: reason,
        );
      case 'failed_no_display':
        return PresentOutcome(
          PresentOutcomeKind.failedNoDisplay,
          reason: reason,
        );
      default:
        // أي حالة مش معروفة (بما فيها `failed_ambiguous` و`unsupported`):
        // مش عارفين إذا الإشعار ظهر ولا لأ، فمفيش رجوع.
        return PresentOutcome(
          PresentOutcomeKind.failedAmbiguous,
          reason: reason ?? 'unknown:$status',
        );
    }
  }
}
