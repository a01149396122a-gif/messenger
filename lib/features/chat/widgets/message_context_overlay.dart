import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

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
      if (canEdit)
        const MessageContextAction(
          id: idEdit,
          label: 'تعديل',
          icon: Icons.edit_outlined,
        ),
      if (canDeleteEveryone || canDeleteOther)
        const MessageContextAction(
          id: idDelete,
          label: 'حذف',
          icon: Icons.delete_outline,
          isDestructive: true,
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
    final bool isRtl = Directionality.of(context) == TextDirection.rtl;

    // منحنى واحد للفتح والقفل: بيبدأ سريع ويقف بهدوء.
    final Animation<double> eased = animation.drive(
      CurveTween(curve: motion.enterCurve),
    );

    // الفقاعة نفسها جوه صفها: القائمة بتتحاذى مع دي، والمعاينة بتتحط في
    // مكان الصف (فهي بترجع بكسلها).
    final Rect visual = Rect.fromLTRB(
      bubbleRect.left + bubbleInset.left,
      bubbleRect.top + bubbleInset.top,
      bubbleRect.right - bubbleInset.right,
      bubbleRect.bottom - bubbleInset.bottom,
    );

    const double gap = Space.u10;
    const double margin = Space.u14;
    final double barHeight = reactionPalette.isEmpty
        ? 0
        : MessageOverlayMetrics.reactionBarHeight + gap;

    final double estimatedMenuHeight =
        actions.length * MessageOverlayMetrics.actionRowHeight + Space.u16;
    final double minTop = safe.top + margin;
    final double maxBottom = screen.height - safe.bottom - margin;
    final double availableHeight =
        math.max(MessageOverlayMetrics.minBlockHeight, maxBottom - minTop);

    // أقصى ارتفاع للقائمة: اللي فاضل بعد الفقاعة والشريط، وبسقفها المحسوب.
    final double roomForMenu = availableHeight -
        barHeight -
        visual.height -
        gap;
    final double menuHeight = math.min(
      estimatedMenuHeight,
      math.max(MessageOverlayMetrics.minMenuHeight, roomForMenu),
    );

    // الفقاعة بتفضل في مكانها إلا لو الشاشة مش كفاية: ساعتها بنزلق الكتلة
    // كلها (فقاعة + شريط + قائمة) لأقرب حرف، من غير أي إعادة تخطيط للستة.
    final double barTop = visual.top - barHeight;
    final double menuTop = visual.bottom + gap;
    double shift = 0;
    if (barTop < minTop) shift = minTop - barTop;
    final double overflow = menuTop + shift + menuHeight - maxBottom;
    if (overflow > 0) shift -= overflow;
    if (barTop + shift < minTop) shift = minTop - barTop;

    // القائمة ليها عرضها الخاص ومش بتتقص على عرض الفقاعة: فقاعة قصيرة
    // («تمام») كانت هتخلي القائمة أضيق من نصوصها. بتتحاذى مع حرف
    // الفقاعة من ناحية البداية، والفرق بيبقى من الناحية التانية زي واتساب.
    final double menuWidth =
        math.min(MessageOverlayMetrics.actionMenuWidth, screen.width - margin * 2);
    // شريط الإيموجي مش بيعرض أكتر من عرض الفقاعة: لو طلع أوسع منها
    // بيبقى حرفين مش حرف واحد، والفرق بيبان كخطوة في البلوك.
    final double barWidth = math.min(
      math.min(screen.width - margin * 2, visual.width),
      reactionPalette.length * MessageOverlayMetrics.reactionItemSize +
          Space.u16,
    );

    // الحرف اللي القائمة بتتحاذى معاه: بداية الفقاعة في اتجاه القراءة
    // (يمين في العربي، شمال في الإنجليزي).
    double alignStart(double width, double edgeStart, double edgeEnd) {
      final double raw = isRtl ? edgeEnd - width : edgeStart;
      final double maxLeft = math.max(margin, screen.width - margin - width);
      return raw.clamp(margin, maxLeft);
    }

    final double menuLeft = alignStart(menuWidth, visual.left, visual.right);
    final double barLeft = alignStart(barWidth, visual.left, visual.right);
    final int openMs = motion.normal.inMilliseconds;

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: <Widget>[
          // خلفية ضبابية: بتقفل القائمة من أي مكان فاضي.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: FadeTransition(
                opacity: eased,
                // ضباب ثابت تحت القائمة، مش ضباب حي ولا حركة في الخلفية.
                child: BackdropFilter( // design-lint: ok (ضباب خلفية ثابت لقائمة الرسالة)
                  filter: ImageFilter.blur(
                    sigmaX: MessageOverlayMetrics.blurSigma,
                    sigmaY: MessageOverlayMetrics.blurSigma,
                  ),
                  child: ColoredBox(
                    color: colors.scrim.withValues(alpha: Opacities.a45),
                  ),
                ),
              ),
            ),
          ),

          // شريط الإيموجي — كل إيموجي بيظهر بعد اللي قبله (stagger).
          if (reactionPalette.isNotEmpty)
            Positioned(
              top: barTop + shift,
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
                  child: Container(
                    height: MessageOverlayMetrics.reactionBarHeight,
                    padding: const EdgeInsets.symmetric(horizontal: Space.u8),
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: BorderRadius.circular(Radii.r28),
                      border: Border.all(
                        color: colors.border,
                        width: Sizes.borderWidth,
                      ),
                      boxShadow: context.shadows.floating,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List<Widget>.generate(
                          reactionPalette.length,
                          (int i) {
                            final String emoji = reactionPalette[i];
                            final bool isSelected = selectedReactions.contains(emoji);
                            // بداية ظهور الإيموجي كنسبة من مدة الفتح، مش
                            // رقم مكتوب في الشاشة.
                            final double start = openMs <= 0
                                ? 0
                                : (i * motion.staggerStep.inMilliseconds / openMs)
                                    .clamp(0.0, MessageOverlayMetrics.staggerMaxStart);                            final Animation<double> item = animation.drive(
                              Tween<double>(begin: 0, end: 1).chain(
                                CurveTween(
                                  curve: Interval(
                                    start,
                                    1,
                                    curve: motion.popCurve,
                                  ),
                                ),
                              ),
                            );
                            return ScaleTransition(
                              scale: item,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () {
                                  if (hapticsEnabled) {
                                    HapticFeedback.selectionClick();
                                  }
                                  Navigator.of(context).pop();
                                  onReactionSelected(emoji);
                                },
                                child: Container(
                                  width: MessageOverlayMetrics.reactionItemSize,
                                  height: MessageOverlayMetrics.reactionItemSize,
                                  alignment: Alignment.center,
                                  decoration: isSelected
                                      ? BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: accentColor
                                              .withValues(alpha: Opacities.a16),
                                        )
                                      : null,
                                  child: Text(
                                    emoji,
                                    style: const TextStyle(
                                      fontSize: MessageOverlayMetrics
                                          .reactionEmojiSize,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // الفقاعة نفسها، في مكانها، مرفوعة بهالة لونية.
          // المعاينة بتترسم على نفس المستطيل اللي الشريط والقائمة
          // بيتحاذوا معاه، مش على مستطيل الصف كامل — وإلا حرفها بيطلع
          // مختلف عنهم بكسلين وده اللي كان بيبان كعدم محاذاة.
          Positioned(
            top: visual.top + shift,
            left: visual.left,
            width: visual.width,
            // الارتفاع المقاس نفسه: المعاينة بتتقفل على صندوق الصف بالبكسل،
            // ومفيش أي ودجت جواها بياخد ارتفاع لا نهائي من الستاك.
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
                          color: accentColor.withValues(alpha: Opacities.a16),
                          blurRadius: MessageOverlayMetrics.previewShadowBlur,
                        ),
                      ],
                    ),
                    child: bubblePreview,
                  ),
                ),
              ),
            ),
          ),

          // قائمة الأفعال: متحاذية مع حرف الفقاعة، وبتتسحب لو طالت.
          Positioned(
            top: menuTop + shift,
            left: menuLeft,
            width: menuWidth,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: menuHeight),
              child: FadeTransition(
                opacity: eased,
                child: ScaleTransition(
                  scale: Tween<double>(
                    begin: MessageOverlayMetrics.menuEnterScale,
                    end: 1,
                  ).animate(eased),
                  alignment: AlignmentDirectional.topStart
                      .resolve(Directionality.of(context)),
                  child: Material(
                    color: colors.card,
                    clipBehavior: Clip.antiAlias,
                    borderRadius:
                        BorderRadiusDirectional.circular(Radii.r18),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: colors.border,
                          width: Sizes.borderWidth,
                        ),
                        borderRadius:
                            BorderRadiusDirectional.circular(Radii.r18),
                      ),
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(
                          vertical: Space.u6,
                        ),
                        itemCount: actions.length,
                        itemBuilder: (BuildContext itemContext, int index) {
                          final MessageContextAction action = actions[index];
                          final Color foreground = action.isDestructive
                              ? colors.danger
                              : colors.textPrimary;
                          return InkWell(
                            onTap: () {
                              if (hapticsEnabled) {
                                HapticFeedback.lightImpact();
                              }
                              Navigator.of(context).pop();
                              onActionSelected(action.id);
                            },
                            child: SizedBox(
                              height: MessageOverlayMetrics.actionRowHeight,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.symmetric(
                                  horizontal: Space.u14,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      action.icon,
                                      size: Sizes.iconMd,
                                      color: action.isDestructive
                                          ? colors.danger
                                          : accentColor,
                                      // سهم الرد بيفضل شكله في العربي زي
                                      // ما هو في القائمة القديمة.
                                      textDirection: action.id ==
                                              MessageContextAction.idReply
                                          ? TextDirection.rtl
                                          : null,
                                    ),
                                    const SizedBox(width: Space.u12),
                                    Expanded(
                                      child: Text(
                                        action.label,
                                        textAlign: TextAlign.start,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.typography.body.copyWith(
                                          color: foreground,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
