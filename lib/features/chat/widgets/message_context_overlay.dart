
import 'package:flutter/material.dart';


/// فعل واحد في قائمة الرسالة.
///
/// الأفعال بيانات مش ودجت: الشاشة هي اللي بتقرر تنفّذ إيه، والقائمة
/// بترسم اللي اتقالها وبس.
@immutable
class MessageContextAction {
  const MessageContextAction({
    required this.id,
    required this.label,
    required this.icon,
    this.isDestructive = false,
  });

  /// معرّفات الأفعال. الشاشة بتقارن بالثوابت دي، مش بنص مكتوب في مكانين.
  static const String idSelect = 'select';
  static const String idReply = 'reply';

  /// «تفاعل»: بيفتح منتقي الإيموجي ويحط التفاعل — نفس بند واتساب في قائمة
  /// الرسالة (فوقه شريط التفاعلات السريع في نفس النافذة).
  static const String idReact = 'react';

  /// «ردود سريعة»: نصوص جاهزة المستخدم كتبها، بتتحط في حقل الكتابة.
  static const String idQuickReply = 'quickReply';

  /// «رد خاص»: رد باقتباس على شخص بعينه في جروب.
  static const String idReplyPrivately = 'replyPrivately';
  static const String idPin = 'pin';
  static const String idUnpin = 'unpin';
  static const String idCopy = 'copy';
  static const String idShare = 'share';
  static const String idStar = 'star';
  static const String idUnstar = 'unstar';
  static const String idForward = 'forward';
  static const String idEdit = 'edit';
  static const String idDelete = 'delete';

  /// حذف عندي بس: الرسالة بتتشال من قايمتي أنا، والطرف التاني بيفضل شايفها.
  /// واتساب بيحط البندين مع بعض: «حذف عندي» دايمًا، و«حذف للجميع» جوه
  /// النافذة وبس.
  static const String idDeleteForMe = 'deleteMe';

  /// إبلاغ عن رسالة حد تاني. مابتظهرش على رسايلي أنا (مفيش معنى أبلّغ عن
  /// نفسي)، ولا على رسالة متحذوفة.
  static const String idReport = 'report';

  /// «معلومات الرسالة»: شيت التفاصيل (مين، امتى، نوعها، حجمها) + زر
  /// «احتفظ بالرسالة».
  static const String idInfo = 'info';

  final String id;
  final String label;
  final IconData icon;

  /// الفعل الهدّام (حذف): بيتلوّن بلون الخطر.
  final bool isDestructive;

  /// الأفعال المتاحة للرسالة، بنفس ترتيب القائمة القديمة.
  ///
  /// «تعديل» و«حذف للجميع» بيتحسبوا من عمر الرسالة مقابل النافذتين اللي
  /// بيجيوا من السيرفر ([editWindowSeconds] و[deleteEveryoneSeconds])، فبينزلوا
  /// من القائمة أول ما النافذة تقفل — من غير ما نستنى السيرفر يرفض.
  ///
  /// المقارنة بـ`<` مش `<=`: عند الثانية 900 بالظبط النافذة قفلت، والفعل
  /// بيختفي في نفس اللحظة اللي السيرفر بيقفل فيها.
  ///
  /// [hasText] للتعديل: مفيش نص يتعدّل في رسالة صورة/صوت. [isDeleted]
  /// بيشيل كل الأفعال اللي بتشتغل على محتوى مش موجود. [canDeleteOther]
  /// لحالة مشرف الجروب بيمسح رسالة حد تاني (مش نافذة زمنية، دي سلطة).
  static List<MessageContextAction> buildStandardActions({
    required bool isMine,
    required bool hasText,
    required bool isPinned,
    required bool isStarred,
    required DateTime createdAt,
    required int editWindowSeconds,
    required int deleteEveryoneSeconds,
    DateTime? now,
    bool isDeleted = false,
    bool canPin = true,
    bool canDeleteOther = false,
    bool canSelect = true,
    bool canReplyPrivately = false,
    DateTime? deleteEveryoneUntil,
  }) {
    final DateTime currentTime = now ?? DateTime.now();
    final int ageSec = currentTime.difference(createdAt).inSeconds;
    // ساعة الجهاز ورا السيرفر بتخلي العمر سالب: بنعتبر الرسالة لسه جديدة
    // بدل ما نطفي «تعديل» على رسالة توها وصلت.
    final int age = ageSec < 0 ? 0 : ageSec;
    final bool canEdit = isMine && hasText && !isDeleted && age < editWindowSeconds;
    // النافذة: لو الرسالة شايلة موعدها من السيرفر ([deleteEveryoneUntil])
    // بنقارن بيه. الرجوع لـ`createdAt + النافذة` للرسايل القديمة بس.
    final bool canDeleteEveryone = isMine &&
        (deleteEveryoneUntil != null
            ? currentTime.isBefore(deleteEveryoneUntil)
            : age < deleteEveryoneSeconds);

    return <MessageContextAction>[
      if (canSelect)
        const MessageContextAction(
          id: idSelect,
          label: 'تحديد رسايل',
          icon: Icons.checklist_rounded,
        ),
      const MessageContextAction(
        id: idReply,
        label: 'رد على الرسالة',
        icon: Icons.reply_outlined,
      ),
      // ترتيب واتساب من هنا: نسخ ← تفاعل ← إعادة توجيه ← تثبيت ← تمييز
      // بنجمة ← حذف. «ردود سريعة» مكانها بعد النجمة، و«معلومات الرسالة»
      // و«مشاركة» زيادة عندنا (بيشتغلوا فعلًا) بعدهم.
      if (!isDeleted && hasText)
        const MessageContextAction(
          id: idCopy,
          label: 'انسخ النص',
          icon: Icons.copy_all_outlined,
        ),
      if (!isDeleted)
        const MessageContextAction(
          id: idReact,
          label: 'تفاعل',
          icon: Icons.emoji_emotions_outlined,
        ),
      if (!isDeleted)
        const MessageContextAction(
          id: idForward,
          label: 'تحويل',
          icon: Icons.forward_outlined,
        ),
      if (!isDeleted && canPin)
        MessageContextAction(
          id: isPinned ? idUnpin : idPin,
          label: isPinned ? 'شيل التثبيت' : 'ثبّت الرسالة',
          icon: isPinned ? Icons.push_pin : Icons.push_pin_outlined,
        ),
      if (!isDeleted)
        MessageContextAction(
          id: isStarred ? idUnstar : idStar,
          label: isStarred ? 'شيلها من المحفوظات' : 'احفظ الرسالة',
          icon: isStarred ? Icons.star : Icons.star_border,
        ),
      if (!isDeleted)
        const MessageContextAction(
          id: idQuickReply,
          label: 'ردود سريعة',
          icon: Icons.quickreply_outlined,
        ),
      MessageContextAction(
        id: idInfo,
        label: 'معلومات الرسالة',
        icon: Icons.info_outline_rounded,
      ),
      if (!isDeleted && hasText)
        const MessageContextAction(
          id: idShare,
          label: 'مشاركة',
          icon: Icons.ios_share_rounded,
        ),
      if (canEdit)
        const MessageContextAction(
          id: idEdit,
          label: 'تعديل',
          icon: Icons.edit_outlined,
        ),
      // البندين زي واتساب: للجميع (لما تكون مسموحة) وعندي (دايمًا).
      // الترتيب: الأشد خطرًا الأول، وبعده المحلي.
      if (canDeleteEveryone || canDeleteOther)
        const MessageContextAction(
          id: idDelete,
          label: 'حذف للجميع',
          icon: Icons.delete_sweep_outlined,
          isDestructive: true,
        ),
      if (!isDeleted)
        const MessageContextAction(
          id: idDeleteForMe,
          label: 'حذف عندي',
          icon: Icons.delete_outline,
        ),
      // «رد خاص»: زي واتساب — في الجروبات بس، وعلى رسالة حد تاني.
      // الـhandler (`chat_screen.dart` case `idReplyPrivately`) والـ
      // `private_to` في الـpipeline كانوا موجودين من قرار ٢٤ ديسمبر،
      // والبند نفسه كان ناقص فالميزة مكانتش قابلة للوصول.
      if (canReplyPrivately && !isDeleted && !isMine)
        const MessageContextAction(
          id: idReplyPrivately,
          label: 'رد خاص',
          icon: Icons.person_outline,
        ),
      if (!isDeleted && !isMine)
        const MessageContextAction(
          id: idReport,
          label: 'إبلاغ',
          icon: Icons.flag_outlined,
        ),
    ];
  }
}

/// الإيموجي والنوافذ الزمنية اللي القائمة بتشتغل بيها.
///
/// [reactionPalette] بتيجي من السيرفر (`app_remote_config` →
/// `limits.max_reaction_emojis`) وبتقع على [localPalette] لما السيرفر ما
/// يردش. النافذتان نفس فكرة التوقيت في `patch_128`: القيم اللي في
/// [serverDefaults] هي اللي السيرفر بيحطها في صفه الافتراضي، مش نافذة من
/// عندنا — العميل بيعكس السيرفر، مش بيحل مكانه.
@immutable
class MessageContextOverlayConfig {
  const MessageContextOverlayConfig({
    required this.reactionPalette,
    required this.editWindowSeconds,
    required this.deleteEveryoneSeconds,
  });

  /// الإيموجيهات اللي التطبيق بيبعتها فعلًا لجدول التفاعلات.
  static const List<String> localPalette = <String>[
    '❤️',
    '👍',
    '😂',
    '😮',
    '😢',
    '🙏',
  ];

  /// نفس قيم صف `app_remote_config` الافتراضي في
  /// `supabase/patch_128_remote_config_admin.sql`.
  static const MessageContextOverlayConfig serverDefaults =
      MessageContextOverlayConfig(
    reactionPalette: localPalette,
    editWindowSeconds: 900,
    // ٤٨ ساعة — نفس رقم `app_remote_config` بعد patch_161.
    deleteEveryoneSeconds: 172800,
  );

  final List<String> reactionPalette;
  final int editWindowSeconds;
  final int deleteEveryoneSeconds;

  /// بيقرا `limits` من حمولة `app_remote_config`، وكل حقل بيقع على قيمة
  /// [serverDefaults] لوحده لو ناقص أو من نوع غلط.
  ///
  /// لسه مفيش عميل Dart لـ`app_remote_config` في الريبو (patch_128 بيعرّف
  /// الجدول بس)، فالدالة دي هي الحد الفاصل اللي هيمسك الصف أول ما الخدمة
  /// تتبني.
  static MessageContextOverlayConfig fromRemoteLimits(
    Map<String, dynamic>? limits,
  ) {
    if (limits == null) return serverDefaults;

    final Object? rawPalette = limits['max_reaction_emojis'];
    final List<String> palette = rawPalette is List
        ? rawPalette
            .whereType<String>()
            .where((String e) => e.trim().isNotEmpty)
            .toList(growable: false)
        : const <String>[];

    int readSeconds(String key, int fallback) {
      final Object? value = limits[key];
      final int? seconds = value is num ? value.toInt() : null;
      return seconds != null && seconds > 0 ? seconds : fallback;
    }

    return MessageContextOverlayConfig(
      reactionPalette:
          palette.isEmpty ? serverDefaults.reactionPalette : palette,
      editWindowSeconds: readSeconds(
        'edit_window_seconds',
        serverDefaults.editWindowSeconds,
      ),
      deleteEveryoneSeconds: readSeconds(
        'delete_everyone_seconds',
        serverDefaults.deleteEveryoneSeconds,
      ),
    );
  }
}
