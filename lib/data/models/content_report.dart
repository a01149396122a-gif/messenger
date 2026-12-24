/// بلاغ محتوى من `content_reports` مع معاينة المحتوى المبلَّغ عنه.
///
/// الصف جاي من `admin_reports_feed()` (patch_136 + patch_139): السيرفر
/// بيجيب اسم المُبلِّغ ومعاينة المحتوى وصاحب المحتوى **وحقول الميديا**
/// (النوع، المسار، المصغّرة، المدة، حالة المحتوى)، فالتطبيق مش بيقرا
/// جداول مش بتاعته.
class ContentReport {
  const ContentReport({
    required this.id,
    required this.targetKind,
    required this.reason,
    required this.createdAt,
    this.status = ReportStatus.pending,
    this.reviewedAt,
    this.reporterName = '',
    this.targetUserId,
    this.chatId,
    this.targetPreview = '',
    this.messageType,
    this.mediaPath,
    this.mediaBucket,
    this.mediaMime,
    this.mediaThumbPath,
    this.mediaDurationMs = 0,
    this.isSticker = false,
    this.mediaState,
    this.mediaCaption = '',
    this.targetName = '',
    this.targetAvatarPath,
  });

  final String id;

  /// `message` / `user` / `chat` — نفس قيد الجدول.
  final String targetKind;

  final String reason;
  final DateTime createdAt;
  final ReportStatus status;
  final DateTime? reviewedAt;
  final String reporterName;

  /// صاحب المحتوى المبلَّغ عنه — ده اللي بيتحظر.
  final String? targetUserId;

  /// المحادثة اللي البلاغ جواها (لو السيرفر رجّعها) — منها بيفتح المالك
  /// عارض المحادثة.
  final String? chatId;

  /// نص الرسالة أو اسم الشخص/المجموعة.
  final String targetPreview;

  /// نوع الرسالة المبلَّغ عنها (`text` / `image` / `file` / `voice` /
  /// `sticker`). `null` معناها السيرفر لسه على patch_136 — يعني الشاشة
  /// بتعرض النص بس.
  final String? messageType;

  /// مسار الميديا جوه التخزين (`chat/<id>/<uid>/<file>`).
  final String? mediaPath;

  /// الباكت اللي فيه الملف: `chat-media` أو `stickers`.
  final String? mediaBucket;

  final String? mediaMime;

  /// صورة مصغّرة للفيديو (ملف منفصل جنب الفيديو).
  final String? mediaThumbPath;

  /// مدة الصوت/الفيديو بالملي ثانية.
  final int mediaDurationMs;

  /// الرسالة ملصق.
  final bool isSticker;

  /// حالة المحتوى من السيرفر: `ok` / `deleted` / `expired` / `missing`.
  final String? mediaState;

  /// الكابشن كامل (مش مقطوع زي [targetPreview]).
  final String mediaCaption;

  /// اسم الجهة المبلَّغ عنها (صاحب الرسالة / الشخص / المجموعة).
  final String targetName;

  /// صورة الجهة المبلَّغ عنها (مسار تخزين).
  final String? targetAvatarPath;

  /// الاسم العربي لنوع الهدف.
  String get kindLabel => switch (targetKind) {
        'message' => 'رسالة',
        'user' => 'شخص',
        'chat' => 'مجموعة',
        _ => 'بلاغ',
      };

  /// الاسم اللي بيتعرض للجهة المبلَّغ عنها.
  String get displayName => targetName.isNotEmpty ? targetName : targetPreview;

  /// المحتوى المبلَّغ عنه جاهز للعرض: إيه نوعه، وهل موجود أصلًا.
  ///
  /// بلاغ عن شخص/مجموعة مالوش محتوى رسالة — الاسم والصورة هما المعاينة.
  ReportMedia get media {
    if (targetKind != 'message') return const ReportMedia.none();

    switch (mediaState) {
      case 'deleted':
        return const ReportMedia.unavailable('الرسالة اتحذفت');
      case 'expired':
        return const ReportMedia.unavailable('الميديا اتشالت لتوفير المساحة');
      case 'missing':
        return const ReportMedia.unavailable('المرفق مش موجود');
    }

    final String caption =
        mediaCaption.isNotEmpty ? mediaCaption : targetPreview;
    final String type = messageType ?? '';
    final String path = (mediaPath ?? '').trim();
    final String? bucket = mediaBucket;

    // السيرفر لسه على patch_136: مفيش حقول ميديا — النص زي الأول.
    if (type.isEmpty) {
      return ReportMedia(kind: ReportMediaKind.text, caption: targetPreview);
    }

    if (isSticker || type == 'sticker') {
      if (path.isEmpty) return const ReportMedia.unavailable('المرفق مش موجود');
      return ReportMedia(
        kind: ReportMediaKind.sticker,
        path: path,
        bucket: bucket ?? 'stickers',
        caption: caption,
      );
    }

    if (type == 'image') {
      if (path.isEmpty) return const ReportMedia.unavailable('المرفق مش موجود');
      return ReportMedia(
        kind: ReportMediaKind.image,
        path: path,
        bucket: bucket,
        caption: caption,
      );
    }

    if (type == 'voice') {
      if (path.isEmpty) return const ReportMedia.unavailable('المرفق مش موجود');
      return ReportMedia(
        kind: ReportMediaKind.voice,
        path: path,
        bucket: bucket,
        mime: mediaMime,
        durationMs: mediaDurationMs,
        caption: caption,
      );
    }

    // الفيديو مسجّل في الداتابيز نوعه `file` والفرق في الـmime — نفس قاعدة
    // `ChatMessage.isVideo`.
    final bool video = type == 'video' ||
        (type == 'file' &&
            (mediaMime ?? '').toLowerCase().startsWith('video/'));
    if (video) {
      if (path.isEmpty) return const ReportMedia.unavailable('المرفق مش موجود');
      return ReportMedia(
        kind: ReportMediaKind.video,
        path: path,
        bucket: bucket,
        mime: mediaMime,
        thumbPath: mediaThumbPath,
        durationMs: mediaDurationMs,
        caption: caption,
      );
    }

    if (type == 'file') {
      if (path.isEmpty) return const ReportMedia.unavailable('المرفق مش موجود');
      return ReportMedia(
        kind: ReportMediaKind.file,
        path: path,
        bucket: bucket,
        mime: mediaMime,
        caption: caption,
      );
    }

    return ReportMedia(kind: ReportMediaKind.text, caption: caption);
  }

  ContentReport copyWith({
    ReportStatus? status,
    DateTime? reviewedAt,
  }) =>
      ContentReport(
        id: id,
        // `chatId` كان ناقص هنا: أول تحديث لحالة بلاغ (مراجعة/رفض) كان
        // بينسخ البلاغ من غير معرّف المحادثة، فالمكان اللي البلاغ جاي منه
        // بيضيع من العرض.
        chatId: chatId,
        targetKind: targetKind,
        reason: reason,
        createdAt: createdAt,
        status: status ?? this.status,
        reviewedAt: reviewedAt ?? this.reviewedAt,
        reporterName: reporterName,
        targetUserId: targetUserId,
        targetPreview: targetPreview,
        messageType: messageType,
        mediaPath: mediaPath,
        mediaBucket: mediaBucket,
        mediaMime: mediaMime,
        mediaThumbPath: mediaThumbPath,
        mediaDurationMs: mediaDurationMs,
        isSticker: isSticker,
        mediaState: mediaState,
        mediaCaption: mediaCaption,
        targetName: targetName,
        targetAvatarPath: targetAvatarPath,
      );

  static ContentReport? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    return ContentReport(
      id: id,
      targetKind:
          raw['target_kind'] is String ? raw['target_kind'] as String : '',
      reason: raw['reason'] is String ? raw['reason'] as String : '',
      createdAt: _parse(raw['created_at']) ?? DateTime.now(),
      status: ReportStatus.fromWire(raw['status']),
      reviewedAt: _parse(raw['reviewed_at']),
      reporterName:
          raw['reporter_name'] is String ? raw['reporter_name'] as String : '',
      targetUserId: raw['target_user_id'] is String
          ? raw['target_user_id'] as String
          : null,
      chatId: raw['chat_id'] is String ? raw['chat_id'] as String : null,
      targetPreview: raw['target_preview'] is String
          ? raw['target_preview'] as String
          : '',
      messageType: _text(raw['message_type']),
      mediaPath: _text(raw['media_path']),
      mediaBucket: _text(raw['media_bucket']),
      mediaMime: _text(raw['media_mime']),
      mediaThumbPath: _text(raw['media_thumb_path']),
      mediaDurationMs: _int(raw['media_duration_ms']),
      isSticker: raw['is_sticker'] == true,
      mediaState: _text(raw['media_state']),
      mediaCaption:
          raw['media_caption'] is String ? raw['media_caption'] as String : '',
      targetName:
          raw['target_name'] is String ? raw['target_name'] as String : '',
      targetAvatarPath: _text(raw['target_avatar_path']),
    );
  }

  static String? _text(Object? value) {
    if (value is! String) return null;
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static int _int(Object? value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  static DateTime? _parse(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;
}

/// إيه اللي في البلاغ فعلًا.
enum ReportMediaKind {
  /// نص عادي (أو بلاغ عن شخص/مجموعة).
  text,

  /// صورة: مصغّرة والضغط بيفتحها بالحجم الكامل.
  image,

  /// فيديو: مصغّرة وزرار تشغيل.
  video,

  /// رسالة صوتية: زرار تشغيل والمدة.
  voice,

  /// ملصق: صورة الملصق.
  sticker,

  /// مرفق مش صوت ولا صورة (PDF/مستند): اسمه ونوعه.
  file,

  /// الرسالة/الميديا مش موجودة — بنقولها بصراحة بدل مربع فاضي.
  unavailable,
}

/// تفاصيل المحتوى اللي الشاشة بترسمه.
class ReportMedia {
  const ReportMedia({
    required this.kind,
    this.path,
    this.bucket,
    this.mime,
    this.thumbPath,
    this.durationMs = 0,
    this.caption = '',
    this.reason = '',
  });

  /// بلاغ عن شخص/مجموعة: مفيش محتوى رسالة.
  const ReportMedia.none()
      : kind = ReportMediaKind.text,
        path = null,
        bucket = null,
        mime = null,
        thumbPath = null,
        durationMs = 0,
        caption = '',
        reason = '';

  /// المحتوى مش متاح، والسبب (رسالة محذوفة / ميديا متشالة / مرفق ناقص).
  const ReportMedia.unavailable(this.reason)
      : kind = ReportMediaKind.unavailable,
        path = null,
        bucket = null,
        mime = null,
        thumbPath = null,
        durationMs = 0,
        caption = '';

  final ReportMediaKind kind;

  /// مسار الملف في التخزين (مش لينك).
  final String? path;

  /// `chat-media` أو `stickers` — null يعني جرّب الاتنين.
  final String? bucket;

  final String? mime;

  /// مصغّرة الفيديو.
  final String? thumbPath;

  final int durationMs;

  /// الكابشن اللي تحت الصورة/الفيديو.
  final String caption;

  /// سبب عدم الإتاحة (للحالة [ReportMediaKind.unavailable]).
  final String reason;

  int get durationSeconds => durationMs <= 0 ? 0 : (durationMs / 1000).round();

  /// النص اللي بيتعرض للأنواع النصية.
  bool get isText => kind == ReportMediaKind.text;
}

/// حالة البلاغ: جديد / اتحظر صاحبه / اتجاهل.
enum ReportStatus {
  pending('new', 'جديد'),
  blocked('blocked', 'اتحظر'),
  dismissed('dismissed', 'اتجاهل');

  const ReportStatus(this.wire, this.label);

  /// القيمة اللي في العمود `status`.
  final String wire;
  final String label;

  static ReportStatus fromWire(Object? value) {
    for (final status in ReportStatus.values) {
      if (status.wire == value) return status;
    }
    return ReportStatus.pending;
  }
}
