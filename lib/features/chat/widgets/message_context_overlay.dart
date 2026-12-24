import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/design_tokens.dart';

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

  /// «تفاصيل الرسالة»: مين بعت، امتى، النوع والحجم، والحالة.
  static const String idDetails = 'details';

  /// إبلاغ عن رسالة حد تاني. مابتظهرش على رسايلي أنا (مفيش معنى أبلّغ عن
  /// نفسي)، ولا على رسالة متحذوفة.
  static const String idReport = 'report';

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
  }) {
    final DateTime currentTime = now ?? DateTime.now();
    final int ageSec = currentTime.difference(createdAt).inSeconds;
    // ساعة الجهاز ورا السيرفر بتخلي العمر سالب: بنعتبر الرسالة لسه جديدة
    // بدل ما نطفي «تعديل» على رسالة توها وصلت.
    final int age = ageSec < 0 ? 0 : ageSec;
    final bool canEdit = isMine && hasText && !isDeleted && age < editWindowSeconds;
    final bool canDeleteEveryone = isMine && age < deleteEveryoneSeconds;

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
      if (!isDeleted && canPin)
        MessageContextAction(
          id: isPinned ? idUnpin : idPin,
          label: isPinned ? 'شيل التثبيت' : 'ثبّت الرسالة',
          icon: isPinned ? Icons.push_pin : Icons.push_pin_outlined,
        ),
      if (!isDeleted && hasText)
        const MessageContextAction(
          id: idCopy,
          label: 'انسخ النص',
          icon: Icons.copy_all_outlined,
        ),
      if (!isDeleted && hasText)
        const MessageContextAction(
          id: idShare,
          label: 'مشاركة',
          icon: Icons.ios_share_rounded,
        ),
      if (!isDeleted)
        MessageContextAction(
          id: isStarred ? idUnstar : idStar,
          label: isStarred ? 'شيلها من المحفوظات' : 'احفظ الرسالة',
          icon: isStarred ? Icons.star : Icons.star_border,
        ),
      if (!isDeleted)
        const MessageContextAction(
          id: idForward,
          label: 'تحويل',
          icon: Icons.forward_outlined,
        ),
      const MessageContextAction(
        id: idDetails,
        label: 'تفاصيل الرسالة',
        icon: Icons.info_outline,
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
    deleteEveryoneSeconds: 3600,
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

/// بيفتح قائمة الرسالة فوق الشات.
///
/// Route مش OverlayEntry: زرار الرجوع في أندرويد بيقفل القائمة لوحده،
/// والشات تحتها بيفضل زي ما هو.
///
/// [bubbleGlobalRect] هي صندوق صف الفقاعة كامل (بالهوامش اللي حوالين
/// الفقاعة)، و[bubbleInset] هي المسافة بين الصف والفقاعة نفسها. الاتنين
/// مع بعض بيخلوا [bubblePreview] — اللي هو نفس صف الفقاعة بالظبط — يرجع
/// في مكانه بكسله بالبكسل، والقائمة بتتحاذى مع حرف الفقاعة مش مع الهامش.
///
/// الحركة والضباب والألوان كلها من الثيم: الودجت ده مكتوب من غير رقم.
Future<void> showMessageContextOverlay({
  required BuildContext context,
  required Rect bubbleGlobalRect,
  required Widget bubblePreview,
  required List<String> reactionPalette,
  required Set<String> selectedReactions,
  required List<MessageContextAction> actions,
  required Color accentColor,
  required ValueChanged<String> onReactionSelected,
  required ValueChanged<String> onActionSelected,
  EdgeInsets bubbleInset = EdgeInsets.zero,
  bool hapticsEnabled = true,
}) {
  final AppMotion motion = context.motion;
  // ثيم الشات نفسه، مش ثيم التطبيق: شاشة المحادثة بتغيّر خط الرسايل
  // (Noto Naskh) في Theme محلي تحت الـNavigator، ومسار جديد مش بيورثه.
  // من غير السطر ده الفقاعة المرفوعة بتترسم بخط تاني فبتتقطع سطر زيادة.
  final ThemeData theme = Theme.of(context);
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      // الستارة بتاعتنا (تحت) هي اللي بتقفل بالضغط، فمش محتاجين ستارة
      // تانية من الـroute تتنافس معاها.
      barrierDismissible: false,
      transitionDuration: motion.normal,
      reverseTransitionDuration: motion.fast,
      pageBuilder: (
        BuildContext routeContext,
        Animation<double> animation,
        Animation<double> secondaryAnimation,
      ) {
        return Theme(
          data: theme,
          child: _MessageContextOverlayPage(
          bubbleRect: bubbleGlobalRect,
          bubbleInset: bubbleInset,
          bubblePreview: bubblePreview,
          reactionPalette: reactionPalette,
          selectedReactions: selectedReactions,
          actions: actions,
          accentColor: accentColor,
          hapticsEnabled: hapticsEnabled,
          animation: animation,
          onReactionSelected: onReactionSelected,
          onActionSelected: onActionSelected,
          ),
        );
      },
    ),
  );
}

class _MessageContextOverlayPage extends StatelessWidget {
  const _MessageContextOverlayPage({
    required this.bubbleRect,
    required this.bubbleInset,
    required this.bubblePreview,
    required this.reactionPalette,
    required this.selectedReactions,
    required this.actions,
    required this.accentColor,
    required this.hapticsEnabled,
    required this.animation,
    required this.onReactionSelected,
    required this.onActionSelected,
  });

  final Rect bubbleRect;
  final EdgeInsets bubbleInset;
  final Widget bubblePreview;
  final List<String> reactionPalette;
  final Set<String> selectedReactions;
  final List<MessageContextAction> actions;
  final Color accentColor;
  final bool hapticsEnabled;
  final Animation<double> animation;
  final ValueChanged<String> onReactionSelected;
  final ValueChanged<String> onActionSelected;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final AppMotion motion = context.motion;
    final Size screen = MediaQuery.sizeOf(context);
    final EdgeInsets safe = MediaQuery.viewPaddingOf(context);
    // شريط الحالة: القائمة بتحل مكان الهيدر، والهيدر بيقعد تحت شريط الحالة
    // دايمًا. MediaQuery بترجّع صفر في وضع ملء الشاشة وفي الاختبارات،
    // فبنحجز ارتفاع شريط الحالة القياسي كحد أدنى بدل ما الأيقونات تلزق في
    // حرف الشاشة.
    final double topInset = math.max(safe.top, Space.u24);
    final bool isRtl = Directionality.of(context) == TextDirection.rtl;

    // منحنى واحد للفتح والقفل: بيبدأ سريع ويقف بهدوء.
    final Animation<double> eased = animation.drive(
      CurveTween(curve: motion.enterCurve),
    );

    const double margin = Space.u14;

    // الحرف اللي الكتلة بتتحاذى معاه: بداية الفقاعة في اتجاه القراءة
    // (يمين في العربي، شمال في الإنجليزي).
    double alignStart(double width, double edgeStart, double edgeEnd) {
      final double raw = isRtl ? edgeEnd - width : edgeStart;
      final double maxLeft = math.max(margin, screen.width - margin - width);
      return raw.clamp(margin, maxLeft);
    }

    // الفقاعة نفسها جوه صفها: القائمة بتتحاذى مع دي، والمعاينة بتتحط في
    // مكان الصف (فهي بترجع بكسلها).
    final Rect visual = Rect.fromLTRB(
      bubbleRect.left + bubbleInset.left,
      bubbleRect.top + bubbleInset.top,
      bubbleRect.right - bubbleInset.right,
      bubbleRect.bottom - bubbleInset.bottom,
    );

    const double barGap = Space.u8;
    final double headerHeight =
        topInset + MessageOverlayMetrics.selectionBarHeight;

    // عرض الشريط على قد محتواه مش على قد الفقاعة: ثمانية إيموجي و«+» مش
    // بيسعوا في عرض فقاعة قصيرة، وواتساب بيعرضهم بعرض أوسع من الفقاعة.
    final double barWidth = math.min(
      screen.width - margin * 2,
      (reactionPalette.length + 1) * MessageOverlayMetrics.reactionItemSize +
          Space.u16,
    );
    final double barLeft = alignStart(barWidth, visual.left, visual.right);

    // الشريط تحت الفقاعة زي واتساب، وبيقلب فوقها لو مفيش مكان تحتها.
    final double barH = MessageOverlayMetrics.reactionBarHeight;
    final double lowestBarTop = screen.height - safe.bottom - margin - barH;
    double barTop = visual.bottom + barGap;
    if (barTop > lowestBarTop) {
      barTop = visual.top - barGap - barH;
    }
    barTop = barTop.clamp(
      headerHeight + barGap,
      math.max(headerHeight + barGap, lowestBarTop),
    );

    // الفقاعة بتفضل في مكانها إلا لو شريط الأدوات هيغطيها.
    double shift = 0;
    if (visual.top < headerHeight + barGap) {
      shift = headerHeight + barGap - visual.top;
    }

    // الأفعال اللي بتتعرض كأيقونات في شريط الأدوات فوق، بنفس ترتيب
    // المرجع (واتساب): من ناحية سهم الرجوع — تحويل، نجمة، حذف، نسخ، رد —
    // والباقي في «⋮». الترتيب هنا هو ترتيب الرسم: الـRow في RTL بيرص
    // العناصر من اليمين للشمال بنفس ترتيب القائمة.
    const List<String> inlineOrder = <String>[
      MessageContextAction.idForward,
      MessageContextAction.idStar,
      MessageContextAction.idUnstar,
      MessageContextAction.idDelete,
      MessageContextAction.idCopy,
      MessageContextAction.idReply,
    ];
    final List<MessageContextAction> inlineActions = <MessageContextAction>[
      for (final String id in inlineOrder)
        ...actions.where((MessageContextAction a) => a.id == id).take(1),
    ].take(MessageOverlayMetrics.selectionBarMaxInline).toList(growable: false);
    final List<MessageContextAction> overflowActions = actions
        .where((MessageContextAction a) => !inlineActions.contains(a))
        .toList(growable: false);

    final int openMs = motion.normal.inMilliseconds;

    return Material(
      color: Colors.transparent, // design-lint: ok (Material شفاف، مش لون واجهة)
      child: Stack(
        children: <Widget>[
          // الخلفية بتتعتّم وبتفضل واضحة، مش مضببة: في واتساب الشات ورا
          // الرسالة المختارة بيتشاف عادي.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: FadeTransition(
                opacity: eased,
                child: ColoredBox(
                  color: colors.scrim.withValues(alpha: Opacities.a45),
                ),
              ),
            ),
          ),

          // شريط الأدوات مكان الهيدر: القائمة مش جنب الفقاعة، دي هي
          // اللي بتتحول لشريط أيقونات زي واتساب.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: FadeTransition(
              opacity: eased,
              child: _SelectionActionBar(
                height: headerHeight,
                topInset: topInset,
                inline: inlineActions,
                overflow: overflowActions,
                accentColor: accentColor,
                hapticsEnabled: hapticsEnabled,
                onClose: () => Navigator.of(context).pop(),
                onSelected: (MessageContextAction action) {
                  if (hapticsEnabled) {
                    action.isDestructive
                        ? HapticFeedback.mediumImpact()
                        : HapticFeedback.lightImpact();
                  }
                  Navigator.of(context).pop();
                  onActionSelected(action.id);
                },
              ),
            ),
          ),

          // الفقاعة نفسها، في مكانها، مرفوعة بهالة لونية.
          Positioned(
            top: visual.top + shift,
            left: visual.left,
            width: visual.width,
            height: bubbleRect.height,
            child: IgnorePointer(
              child: FadeTransition(
                opacity: eased,
                child: ScaleTransition(
                  scale: Tween<double>(
                    begin: MessageOverlayMetrics.previewRestScale,
                    end: MessageOverlayMetrics.previewLiftScale,
                  ).animate(eased),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: MessageOverlayMetrics.previewShadow,
                          blurRadius: MessageOverlayMetrics.previewShadowBlur,
                          offset: const Offset(0, Space.u6),
                        ),
                      ],
                    ),
                    child: bubblePreview,
                  ),
                ),
              ),
            ),
          ),

          // شريط الإيموجي — كل إيموجي بيظهر بعد اللي قبله (stagger).
          if (reactionPalette.isNotEmpty)
            Positioned(
              top: barTop,
              left: barLeft,
              width: barWidth,
              child: FadeTransition(
                opacity: eased,
                child: ScaleTransition(
                  scale: Tween<double>(
                    begin: MessageOverlayMetrics.barEnterScale,
                    end: 1,
                  ).animate(eased),
                  alignment: AlignmentDirectional.topStart
                      .resolve(Directionality.of(context)),
                  child: _ReactionBar(
                    palette: reactionPalette,
                    selected: selectedReactions,
                    accentColor: accentColor,
                    animation: animation,
                    eased: eased,
                    openMs: openMs,
                    hapticsEnabled: hapticsEnabled,
                    onPick: (String emoji) {
                      if (hapticsEnabled) HapticFeedback.selectionClick();
                      Navigator.of(context).pop();
                      onReactionSelected(emoji);
                    },
                    onMore: () => _openMoreReactions(context),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// «+» في آخر الشريط: بيوسّع الإيموجي لشبكة كاملة.
  Future<void> _openMoreReactions(BuildContext context) async {
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => _MoreReactionsSheet(
        accentColor: accentColor,
      ),
    );
    if (picked == null) return;
    if (!context.mounted) return;
    if (hapticsEnabled) HapticFeedback.selectionClick();
    Navigator.of(context).pop();
    onReactionSelected(picked);
  }
}

/// شريط الأدوات اللي بياخد مكان الهيدر وقت اختيار رسالة.
class _SelectionActionBar extends StatelessWidget {
  const _SelectionActionBar({
    required this.height,
    required this.topInset,
    required this.inline,
    required this.overflow,
    required this.accentColor,
    required this.hapticsEnabled,
    required this.onClose,
    required this.onSelected,
  });

  final double height;
  final double topInset;
  final List<MessageContextAction> inline;
  final List<MessageContextAction> overflow;
  final Color accentColor;
  final bool hapticsEnabled;
  final VoidCallback onClose;
  final ValueChanged<MessageContextAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    return Material(
      color: colors.surface,
      child: SizedBox(
        height: height,
        child: Padding(
          padding: EdgeInsetsDirectional.only(top: topInset),
          child: Row(
            children: <Widget>[
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.arrow_back),
                color: colors.textPrimary,
                tooltip: 'رجوع',
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    for (final MessageContextAction action in inline)
                      _BarIcon(
                        action: action,
                        accentColor: accentColor,
                        onTap: () => onSelected(action),
                      ),
                  ],
                ),
              ),
              if (overflow.isNotEmpty)
                PopupMenuButton<MessageContextAction>(
                  icon: const Icon(Icons.more_vert),
                  color: colors.card,
                  tooltip: 'أكتر',
                  onSelected: onSelected,
                  itemBuilder: (BuildContext menuContext) =>
                      <PopupMenuEntry<MessageContextAction>>[
                    for (final MessageContextAction action in overflow)
                      PopupMenuItem<MessageContextAction>(
                        value: action,
                        child: Row(
                          children: <Widget>[
                            Icon(
                              action.icon,
                              size: Sizes.iconMd,
                              color: action.isDestructive
                                  ? colors.danger
                                  : accentColor,
                            ),
                            const SizedBox(width: Space.u12),
                            Text(
                              action.label,
                              style: context.typography.body.copyWith(
                                color: action.isDestructive
                                    ? colors.danger
                                    : colors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                )
              else
                const SizedBox(width: Space.u8),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarIcon extends StatelessWidget {
  const _BarIcon({
    required this.action,
    required this.accentColor,
    required this.onTap,
  });

  final MessageContextAction action;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    return IconButton(
      onPressed: onTap,
      icon: Icon(action.icon),
      // مرجع واتساب اللي بعته أبيض بالكامل: أيقونات الشريط كلها بنفس
      // اللون، والحذف بيتميّز بشكله مش بلونه.
      color: colors.textPrimary,
      tooltip: action.label,
      constraints: const BoxConstraints(
        minWidth: MessageOverlayMetrics.selectionBarIconTarget,
        minHeight: MessageOverlayMetrics.selectionBarIconTarget,
      ),
      padding: EdgeInsets.zero,
    );
  }
}

/// شريط الإيموجي: حبة واحدة، الإيموجي على قد بعضه، و«+» في الآخر.
class _ReactionBar extends StatelessWidget {
  const _ReactionBar({
    required this.palette,
    required this.selected,
    required this.accentColor,
    required this.animation,
    required this.eased,
    required this.openMs,
    required this.hapticsEnabled,
    required this.onPick,
    required this.onMore,
  });

  final List<String> palette;
  final Set<String> selected;
  final Color accentColor;
  final Animation<double> animation;
  final Animation<double> eased;
  final int openMs;
  final bool hapticsEnabled;
  final ValueChanged<String> onPick;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final AppMotion motion = context.motion;
    return Container(
      height: MessageOverlayMetrics.reactionBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: Space.u6),
      decoration: BoxDecoration(
        color: colors.card,
        // حبة كاملة: نص الارتفاع. المرجع بيقيس أطراف دايرة بالكامل.
        borderRadius: BorderRadius.circular(Radii.pill),
        boxShadow: context.shadows.floating,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < palette.length; i++)
            _reactionItem(context, motion, i, palette[i]),
          // «+» آخر عنصر: في العربي بيطلع على الشمال، زي واتساب.
          InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              if (hapticsEnabled) HapticFeedback.selectionClick();
              onMore();
            },
            child: SizedBox(
              width: MessageOverlayMetrics.reactionItemSize,
              height: MessageOverlayMetrics.reactionItemSize,
              child: Center(
                child: Container(
                  width: MessageOverlayMetrics.moreReactionsDiameter,
                  height: MessageOverlayMetrics.moreReactionsDiameter,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.border.withValues(alpha: Opacities.a45),
                  ),
                  child: Icon(
                    Icons.add,
                    size: Sizes.iconMd,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _reactionItem(
    BuildContext context,
    AppMotion motion,
    int i,
    String emoji,
  ) {
    final double start = openMs <= 0
        ? 0
        : (i * motion.staggerStep.inMilliseconds / openMs)
            .clamp(0.0, MessageOverlayMetrics.staggerMaxStart);
    final Animation<double> item = animation.drive(
      Tween<double>(begin: 0, end: 1).chain(
        CurveTween(
          curve: Interval(start, 1, curve: motion.popCurve),
        ),
      ),
    );
    final bool isSelected = selected.contains(emoji);
    return ScaleTransition(
      scale: item,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => onPick(emoji),
        child: Container(
          width: MessageOverlayMetrics.reactionItemSize,
          height: MessageOverlayMetrics.reactionItemSize,
          alignment: Alignment.center,
          decoration: isSelected
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentColor.withValues(alpha: Opacities.a16),
                )
              : null,
          child: Text(
            emoji,
            style: const TextStyle(
              fontSize: MessageOverlayMetrics.reactionEmojiSize,
            ),
          ),
        ),
      ),
    );
  }
}

/// شبكة الإيموجي اللي بيفتحها «+».
class _MoreReactionsSheet extends StatelessWidget {
  const _MoreReactionsSheet({required this.accentColor});

  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.all(Space.u12),
        padding: const EdgeInsets.all(Space.u12),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(Radii.r18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: Space.u32,
              height: Space.u4,
              margin: const EdgeInsets.only(bottom: Space.u12),
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(Radii.r28),
              ),
            ),
            Flexible(
              child: GridView.count(
                crossAxisCount: 8,
                shrinkWrap: true,
                children: <Widget>[
                  for (final String emoji
                      in MessageOverlayMetrics.extraReactions)
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).pop(emoji),
                      child: Center(
                        child: Text(
                          emoji,
                          style: const TextStyle(
                            fontSize: MessageOverlayMetrics.reactionEmojiSize,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
