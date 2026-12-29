import 'dart:typed_data';

/// الطبقة اللي بتعرض إشعارات الرسائل: واجهة واحدة، ومسارين تحت.
///
/// ليه واجهة واحدة مش `if (useNative)` في كل مكان:
/// كل استدعاء مستقل بيقرر لوحده، فمع الوقت واحد بيتحوّل والتاني بيفضل على
/// المكتبة — والنتيجة إشعارين لنفس الرسالة (كارت من هنا وكارت من هناك)،
/// أو قناة صوتها مختلف، أو إشعار بيفضل في الدرج بعد ما الرسالة تتشال.
/// الاختيار بيتم مرة واحدة لكل عرض، والقفل المشترك في السجل الأصلي بيمنع
/// إن الاتنين يعرضوا مع بعض.
enum NotificationBackend { legacy, native }

enum PresentOutcomeKind {
  posted,
  suppressedDuplicate,
  suppressedMuted,

  /// فشل **قبل** `NotificationManager.notify`: مضمون إن مفيش إشعار اتعرض.
  failedNoDisplay,

  /// فشل أثناء/بعد العرض (timeout على القناة، استثناء بعد notify): ممنوع
  /// الرجوع للمكتبة، وإلا ممكن يطلع إشعارين.
  failedAmbiguous,
}

final class PresentOutcome {
  const PresentOutcome(this.kind, {this.reason, this.claimToken});

  final PresentOutcomeKind kind;
  final String? reason;
  final String? claimToken;

  /// الرجوع للمسار التاني مسموح في حالة واحدة بس.
  bool get canFallback => kind == PresentOutcomeKind.failedNoDisplay;

  /// فيه إشعار ظاهر (أو اتعرض قبل كده) — المستدعي ميعملش حاجة تانية.
  ///
  /// `suppressed_muted` **مش** داخلة هنا: معناها إن قناة الرسايل مكتومة على
  /// مستوى النظام، يعني مفيش إشعار اتعرض خالص. قبل كده كانت محسوبة «اتعرض»،
  /// فالمعاينة كانت بترجع نجاح والدرج فاضي، والمستخدم مش عارف السبب.
  bool get isSettled =>
      kind == PresentOutcomeKind.posted ||
      kind == PresentOutcomeKind.suppressedDuplicate;

  /// مكتوم على مستوى **قناة** النظام (مش كتم المحادثة ولا إذن التطبيق):
  /// لازم تتقال للمستخدم صريحة، وإلا الشاشة بتقول «مفعّل» ومفيش إشعار بيوصل.
  bool get isOsMuted => kind == PresentOutcomeKind.suppressedMuted;

  @override
  String toString() => 'PresentOutcome($kind, reason: $reason)';
}

/// رسالة واحدة هتتعرض على كارت المحادثة.
final class MessageNotificationPayload {
  const MessageNotificationPayload({
    required this.chatId,
    required this.messageId,
    required this.senderName,
    required this.chatTitle,
    required this.body,
    required this.isGroup,
    required this.playSound,
    required this.vibrate,
    required this.timestampMs,
    this.channelId,
    this.ownerId,
    this.avatarBytes,
    this.unreadCount = 1,
    this.silent = false,
  });

  final String chatId;
  final String messageId;
  final String senderName;
  final String chatTitle;
  final String body;
  final bool isGroup;
  final bool playSound;
  final bool vibrate;
  final int timestampMs;
  final String? channelId;
  final String? ownerId;
  final Uint8List? avatarBytes;

  /// الرسالة عدّت سقف الرنّات في الدقيقة: بتتحدّث صامتة في نفس الإشعار
  /// (`onlyAlertOnce`) بدل ما ترنّ تاني.
  final bool silent;

  /// عدد غير المقروء في المحادثة — بيتحط كرقم على كارت المسار القديم.
  /// المسار الأصلي بيحسبه من سجله هو، فمش محتاجه.
  final int unreadCount;

  /// مفتاح منع التكرار. نفس الشكل في المسارين، فالقفل واحد.
  String get dedupeKey => 'msg:$chatId:$messageId';
}

/// ملخّص المحادثات المجمّع (إشعار واحد بيجمع أكتر من محادثة).
///
/// المسار الأصلي مابيستخدمه: الجسر بيعمل الملخّص من سجله هو
/// (`updateSummaryNotification` في Kotlin)، فالملخّص ده للمسار القديم بس.
final class DigestSummaryPayload {
  const DigestSummaryPayload({
    required this.title,
    required this.body,
    required this.chats,
    required this.messages,
    required this.playSound,
    required this.vibrate,
  });

  final String title;
  final String body;
  final int chats;
  final int messages;
  final bool playSound;
  final bool vibrate;

  String get dedupeKey => 'summary:digest:$chats:$messages';
}

abstract interface class NotificationPresenter {
  NotificationBackend get backend;

  Future<PresentOutcome> showMessage(MessageNotificationPayload payload);

  Future<PresentOutcome> showDigest(DigestSummaryPayload payload);

  /// بيمسح كارت المحادثة من الدرج.
  Future<void> cancelChat(String chatId);

  /// بيمسح رسالة واحدة من كارت المحادثة (اتشالت أو اتحذفت للجميع).
  Future<void> revokeMessage({required String chatId, required String messageId});
}
