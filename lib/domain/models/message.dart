import '../../data/video_media.dart';
import '../../data/voice_playback_support.dart';

/// حالة الرسالة وهي لسه على الجهاز (مش موجودة في الداتابيز).
///
/// الرسالة بتتحط في القايمة فورًا بحالة [sending] قبل ما السيرفر يرد،
/// فالمستخدم بيشوف رسالته في نفس اللحظة. [failed] بتفضل ظاهرة بزر إعادة
/// محاولة — الرسالة الفاشلة مش بتختفي.
enum MessageStatus { sending, sent, failed }

/// رسالة واحدة في محادثة.
///
/// seq: رقم متزايد لكل محادثة، بيتحسب في الداتابيز (تريجر)، ومستخدم
/// في الترتيب والـ pagination بدل created_at.
/// النص اللي بيتقال مكان الرسالة اللي اتحذفت للجميع.
///
/// مصدر واحد لكل الشاشات: القايمة، الفقاعة، ومعلومات الرسالة. قبل كده
/// كان مكتوب بالحرف في ٤ ملفات، والسيرفر بيخزّن صيغ تانية
/// («رسالة محذوفة» من التريجر، و«رسالة محدودة» في بيانات قديمة) —
/// فالقايمة كانت تقول حاجة والفقاعة تقول حاجة تانية.
const String kDeletedMessageText = 'تم حذف هذه الرسالة';

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.seq,
    required this.senderId,
    required this.content,
    required this.createdAt,
    this.type = 'text',
    this.editedAt,
    this.deletedAt,
    this.expiresAt,
    this.deleteEveryoneUntil,
    this.replyTo,
    this.metadata,
    this.revision = 0,
    this.clientMsgId,
    this.localStatus,
  });

  final String id;
  final String chatId;
  final int seq;
  final String senderId;
  final String content;
  final String type;
  final DateTime createdAt;
  final DateTime? editedAt;
  final DateTime? deletedAt;

  /// لحظة اختفاء الرسالة (رسائل المحادثة المختفية).
  ///
  /// بيجي من السيرفر: `created_at + إعداد المحادثة وقت الإرسال`، يعني العدّاد
  /// بيبدأ من لحظة الإرسال. `null` = الرسالة مش بتختفي.
  final DateTime? expiresAt;

  /// آخر لحظة مسموح فيها «حذف للجميع» — من **ساعة السيرفر**.
  ///
  /// العميل بيقارنها بساعة السيرفر ([ChatRepository.now]) مش بساعة الجهاز:
  /// قبل كده كان بيحسب `createdAt + نافذة` بساعة الجهاز، وساعة متأخرة أو
  /// مقدّمة كانت بتخفي البند أو تظهره وهو هيفشل.
  final DateTime? deleteEveryoneUntil;

  /// الرسالة المردود عليها (uuid) — الحماية في الداتابيز بتتحقق إنها
  /// في نفس المحادثة.
  final String? replyTo;

  /// بيانات المرفق: path/name/size/mime/width/height.
  final Map<String, dynamic>? metadata;

  /// عدّاد المزامنة: بيتغير عند الإنشاء والتعديل والحذف.
  /// الترتيب على الشاشة بيفضل بالـ seq؛ الـ revision للمزامنة بس.
  final int revision;

  /// الـ id اللي العميل ولّده للسيرفر — بيمنع التكرار وبيربط الرسالة
  /// المؤقتة اللي على الشاشة باللي رجعت من الداتابيز.
  final String? clientMsgId;

  /// حالة محلية بس: sending / failed. null يعني رسالة مؤكدة من السيرفر.
  final MessageStatus? localStatus;

  /// رسالة لسه ما وصلتش السيرفر (معرّفها محلي).
  bool get isLocal => localStatus != null;

  /// صاحب الرسالة حساب اتحذف (sender_id بقى null في الداتابيز).
  bool get isDeletedSender => senderId.isEmpty;

  /// مسار المرفق جوه التخزين.
  ///
  /// المصدر الأول `metadata['path']` (المسار الكامل). رسائل قديمة كانت
  /// بتحفظ المسار في `content` نفسه، فبنسقط عليه — بشرط إنه يشبه مسار
  /// فعلًا: اسم ملف لوحده بيتسبب في `400 bad_path` من `media-read-url`،
  /// ومفيش ميديا هتشتغل بيه، فالأفضل نرجّع null بدل طلب فاشل.
  String? get attachmentPath {
    final stored = metadata?['path'];
    if (stored is String && stored.trim().isNotEmpty) return stored.trim();
    final fallback = content.trim();
    return VideoMedia.looksLikeStoragePath(fallback) ? fallback : null;
  }
  /// الموجة المحفوظة مع الرسالة الصوتية: ٤٨ رقم من ٠ لـ١٠٠.
  ///
  /// بتتولد لحظة التسجيل (مش من الملف)، فالرسالة بتعرض شكلها على أي جهاز
  /// قبل ما الصوت يتنزّل. أرقام الـJSON ممكن ترجع int أو double حسب
  /// المصدر، والقيم الغريبة بتتقص على المدى بدل ما ترسم بره الفقاعة.
  /// بترجع null لو مفيش موجة محفوظة (رسايل قديمة) — ساعتها الفقاعة
  /// بتسقط على الموجة المستخرجة من الملف.
  List<int>? get voiceWaveform {
    final stored = metadata?['waveform'];
    if (stored is! List) return null;
    final out = <int>[];
    for (final value in stored) {
      if (value is! num) return null;
      out.add(value.round().clamp(0, 100));
    }
    return out.isEmpty ? null : out;
  }

  String? get attachmentName => metadata?['name'] as String?;
  String? get attachmentMime => metadata?['mime'] as String?;
  int get attachmentSize => (metadata?['size'] as num?)?.toInt() ?? 0;

  bool get isImage => type == 'image';
  bool get isFile => type == 'file';
  bool get isVoice => type == 'voice';

  /// استطلاع رأي (patch_172).
  ///
  /// محتوى الرسالة هو سؤال الاستطلاع نفسه (عشان معاينة القايمة والإشعار
  /// يشتغلوا)، والخيارات والأصوات في جداول `polls` / `poll_options` /
  /// `poll_votes` مربوطة بالرسالة من `polls.message_id`.
  bool get isPoll => type == 'poll';

  /// معرّف الاستطلاع من ميتاداتا الرسالة.
  String? get pollId => metadata?['poll_id'] as String?;

  /// فيديو قابل للتشغيل.
  ///
  /// نوعه في الداتابيز 'file' — أنواع الرسايل المسموحة مفيهاش 'video' —
  /// والفرق في الـ mime: أي فيديو مسجّل كـ video/* بيتعرض بمشغل جوه الشات.
  /// الفيديو اللي أكبر من الحد بيتحول لمرفق عادي، وبيتعلّم بـ
  /// `playable = false` في الـ metadata.
  bool get isVideo =>
      metadata?['playable'] != false &&
      (type == 'video' ||
          (type == 'file' && VideoMedia.isVideoMime(attachmentMime)));

  /// مسار الصورة المصغرة للفيديو (ملف منفصل في نفس الباكت).
  String? get thumbnailPath => metadata?['thumb'] as String?;

  /// طول الفيديو بالملي ثانية، لو كان معروف وقت الإرسال.
  ///
  /// `duration_ms` هو المفتاح الحالي (نفس اسم عمود الحالات)، و`duration`
  /// بالثواني بيفضل مقروء للرسايل القديمة.
  int get videoDurationMs {
    final ms = (metadata?['duration_ms'] as num?)?.toDouble() ?? 0;
    if (ms > 0) return ms.round();
    final seconds = (metadata?['duration'] as num?)?.toDouble() ?? 0;
    return (seconds * 1000).round();
  }

  /// طول الفيديو بالثواني (لشارة الفقاعة).
  int get videoSeconds {
    final ms = videoDurationMs;
    return ms <= 0 ? 0 : (ms / 1000).round();
  }

  /// ملصق: بيتعرض من غير فقاعة، والحجم ثابت.
  bool get isSticker => type == 'sticker';

  /// الصف شكله ملصق حتى لو عمود `type` مش `sticker`.
  ///
  /// ليه: الملصق بيوصل أحيانًا بعمود نوع مش متوقع (صف قديم، أو حمولة
  /// بث مختصرة، أو نسخة سيرفر بتبعت النوع العام). ساعتها `isSticker`
  /// بترجّع false، والرسالة بتعدّي على مسار الفقاعة العادية بمحتوى فاضي
  /// — فتطلع **طابع وقت بس**: مفيش صورة، مفيش فقاعة، ومفيش حاجة تتلمس
  /// عشان قائمة الأفعال تفتح. الميتاداتا بتحمل دليل قاطع: باكت الملصق أو
  /// مسار أصل ملصقات، فبنعتمد عليها كمان.
  bool get looksLikeSticker =>
      isSticker ||
      stickerPackId != null ||
      ((metadata?['path'] as String?) ?? '').startsWith('assets/stickers/');

  /// باكت الملصق (لو رسالة ملصق).
  String? get stickerPackId => metadata?['pack_id'] as String?;

  /// رسالة محوّلة من محادثة تانية.
  ///
  /// العلامة بتتخزن في الـ metadata (`forwarded: true`) — مفيش عمود جديد،
  /// والرسالة المحوّلة هي رسالة عادية بنفس المحتوى ونفس مسار المرفق،
  /// فالملف ما بيتكررش في التخزين لما نفس الصورة تتحوّل عشر مرات.
  bool get isForwarded => metadata?['forwarded'] == true;

  /// امتدادات الصوت المعروفة.
  ///
  /// القايمة نفسها في `data/voice_playback_support.dart` عشان المشغّل
  /// والتسجيل والرسالة يقروا من مصدر واحد؛ الرسالة بتحوّل الامتداد لنوعه
  /// من نفس الخريطة.
  static const Set<String> audioExtensions = voiceAudioExtensions;

  /// الرسالة الصوتية دي فيها حاجة تتشغّل فعلًا؟
  ///
  /// قبل كده كان الفحص على الامتداد بس، والتسجيلات القديمة اللي اتحفظت
  /// بـ`.mp4` أو من غير امتداد كانت بتقع في خانة «المرفق ده مش صوت» —
  /// يعني مفيش زرار تشغيل خالص والدوس على الفقاعة مش بيعمل حاجة. الـmime
  /// `audio/*` دليل أقوى من الامتداد.
  bool get isVoicePlayable =>
      isVoice &&
      shouldAttemptVoicePlayback(
        storedMime: attachmentMime,
        path: attachmentPath,
      );

  /// النوع اللي التشغيل هيمشي بيه فعلًا: المخزّن لو صوت، وإلا المستنتج من
  /// امتداد المسار (`null` = مفيش دليل).
  ///
  /// الرسايل اللي الـmime بتاعها فاضي أو `audio/mpeg` (٣ + ٢ على القاعدة)
  /// كانت بتتعامل كأنها مش صوت لأن القايمة القديمة مكانش فيها `mpeg`؛
  /// دالة [voicePlaybackMime] بتحوّل النوع لشكله القياسي وبتسقط على
  /// الامتداد لما الميتاداتا تضيع.
  String? get voiceMime =>
      voicePlaybackMime(storedMime: attachmentMime, path: attachmentPath);

  /// رسالة صوت من غير ملف خالص (الرفع ماكملش، والصف اتكتب في القاعدة).
  ///
  /// على القاعدة فيه ٢ رسايل صوت كده (`mime` و`path` فاضيين). الرسالة
  /// بتبان في الشات زي أي رسالة صوت، لكن مفيش حاجة تتشغّل — والواجهة
  /// كانت بتقول «المرفق ده مش صوت»، ودي معلومة غلط: الصوت سليم والملف
  /// هو اللي مش موجود. الشاشة بتقرا الخاصية دي وتقول للمستخدم الحقيقة
  /// («الملف مش موجود») بدل ما تسيبه يدوس على حاجة ميتة.
  bool get voiceFileMissing => isVoice && attachmentPath == null;

  /// طول الرسالة الصوتية بالثواني (من الـ metadata).
  ///
  /// `floor` مش `round`: المدة بقت تتخزن بكسر عشري (5.781)، والتدوير كان
  /// بيخلي مقطع 5.78 يبان «0:06» في الفقاعة. القديم المخزّن كعدد صحيح
  /// (5.0) ما بيتغيّرش.
  int get voiceSeconds => voiceDuration.inSeconds;

  /// الطول الحقيقي للرسالة الصوتية.
  ///
  /// `duration_ms` هو المصدر الأدق؛ ولو مش موجود (رسايل قديمة) بنستخدم
  /// الثواني المخزّنة. العداد بياخد طول الملف الحقيقي من المشغل فوق ده،
  /// بس ده الأساس لما المشغل لسه ما عملش `ready`.
  Duration get voiceDuration {
    final int? ms = (metadata?['duration_ms'] as num?)?.toInt();
    if (ms != null && ms > 0) return Duration(milliseconds: ms);
    final double seconds = (metadata?['duration'] as num?)?.toDouble() ?? 0;
    if (seconds <= 0) return Duration.zero;
    return Duration(milliseconds: (seconds * 1000).round());
  }

  bool get isDeleted => deletedAt != null;

  /// الرسالة عدّى وقتها. السيرفر كمان بيخفيها بـRLS في نفس اللحظة، فده
  /// للعرض المحلي بس (كاش/جهاز كان offline).
  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !expiresAt!.isAfter(now);

  /// الوقت الباقي قبل الاختفاء، أو null لو الرسالة مش بتختفي.
  Duration? timeLeftAt(DateTime now) {
    final at = expiresAt;
    if (at == null) return null;
    final left = at.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// المرفق اتشال من التخزين (سياسة المساحة للمستخدم المجاني).
  ///
  /// الرسالة نفسها باقية والنص بيتقرأ — اللي بيتشال هو الملف بس. لازم
  /// نعرضها كده بهدوء بدل ما نحاول ننزّل حاجة مش موجودة.
  bool get mediaExpired => metadata?['media_expired'] == true;

  ChatMessage copyWith({
    String? content,
    DateTime? editedAt,
    DateTime? deletedAt,
    int? revision,
    Map<String, dynamic>? metadata,
    MessageStatus? localStatus,
  }) =>
      ChatMessage(
        id: id,
        chatId: chatId,
        seq: seq,
        senderId: senderId,
        content: content ?? this.content,
        type: type,
        createdAt: createdAt,
        editedAt: editedAt ?? this.editedAt,
        deletedAt: deletedAt ?? this.deletedAt,
        expiresAt: expiresAt,
        replyTo: replyTo,
        metadata: metadata ?? this.metadata,
        revision: revision ?? this.revision,
        clientMsgId: clientMsgId,
        localStatus: localStatus ?? this.localStatus,
      );

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    final created = map['created_at'];
    final edited = map['edited_at'];
    final deleted = map['deleted_at'];
    final expires = map['expires_at'];
    return ChatMessage(
      id: map['id'] as String,
      chatId: map['chat_id'] as String,
      seq: (map['seq'] as num?)?.toInt() ?? 0,
      senderId: (map['sender_id'] as String?) ?? '',
      content: (map['content'] as String?) ?? '',
      type: (map['type'] as String?) ?? 'text',
      createdAt: created is String ? (DateTime.tryParse(created)?.toLocal() ?? DateTime.now()) : DateTime.now(),
      editedAt: edited is String ? DateTime.tryParse(edited)?.toLocal() : null,
      deletedAt: deleted is String ? DateTime.tryParse(deleted)?.toLocal() : null,
      expiresAt: expires is String ? DateTime.tryParse(expires)?.toLocal() : null,
      deleteEveryoneUntil: map['delete_everyone_until'] is String
          ? DateTime.tryParse(map['delete_everyone_until'] as String)?.toLocal()
          : null,
      revision: (map['revision'] as num?)?.toInt() ?? 0,
      replyTo: map['reply_to'] as String?,
      clientMsgId: map['client_msg_id'] as String?,
      metadata: map['metadata'] is Map
          ? Map<String, dynamic>.from(map['metadata'] as Map)
          : null,
    );
  }

  Map<String, dynamic> toLocalJson() => <String, dynamic>{
        'id': id,
        'chat_id': chatId,
        'seq': seq,
        'sender_id': senderId,
        'content': content,
        'type': type,
        'created_at': createdAt.toIso8601String(),
        'edited_at': editedAt?.toIso8601String(),
        'deleted_at': deletedAt?.toIso8601String(),
        'expires_at': expiresAt?.toIso8601String(),
        'delete_everyone_until': deleteEveryoneUntil?.toIso8601String(),
        'revision': revision,
        'reply_to': replyTo,
        'metadata': metadata,
        'client_msg_id': clientMsgId,
      };
}
