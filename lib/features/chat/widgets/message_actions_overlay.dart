import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../design/widgets/rs_bottom_sheet_frame.dart';
import '../../../theme/chat_colors.dart';
import '../../../theme/tokens.dart';
import 'message_context_overlay.dart' show MessageContextAction;

/// شريط أكشن الرسالة زي واتساب: شريط ثابت فوق الشاشة (أيقونات بس) + كبسولة
/// تفاعل عايمة فوق الرسالة. مفيش كارت ولا sheet.
///
/// **أرقام الشريط من الـAPK:** شريط واتساب هو `WDSToolbar`
/// (`res/layout/APKTOOL_RENAMED_0x7f0e1779.xml`) وارتفاعه **64dp**:
/// `?attr/APKTOOL_RENAMED_0x7f04000e` في ستايل `APKTOOL_RENAMED_0x7f1505ef`
/// → `dimen APKTOOL_RENAMED_0x7f070994 = 64.0dp`.
///
/// **الكبسولة:** `ReactionsBubbleLayout` في
/// `res/layout/APKTOOL_RENAMED_0x7f0e18ab.xml` بخلفية
/// `reaction_bubble_background_dark` — **مرسومة في الكود، مفيش أرقام في
/// الـXML**. المقاسات تحت (48dp ارتفاع / 24dp نصف قطر / 28sp إيموجي /
/// 8dp فرق عن نقطة الضغط) مقاساتنا من لقطة واتساب، مش من الـAPK.
class MessageActionsOverlay extends StatelessWidget {
  const MessageActionsOverlay({
    super.key,
    required this.anchor,
    this.bubbleRect,
    required this.barActions,
    required this.palette,
    required this.onAction,
    required this.onReact,
    required this.onOverflow,
    required this.onMoreEmoji,
    required this.overflowKey,
  });

  /// نقطة الضغط على الرسالة (global). الكبسولة بتتوسّط عليها أفقيًا لما
  /// مايكونش فيه مستطيل فقاعة.
  final Offset anchor;

  /// مستطيل فقاعة الرسالة المحددة على الشاشة (global). الكبسولة بتتحسب من
  /// حدودها — فوقها أو تحتها — مش من نقطة الضغط. قبل كده كانت بتتحسب من
  /// نقطة الضغط، والصباع بيبقى جوه الفقاعة، فالكبسولة كانت تقعد فوق الصباع
  /// بـ٨ بكسل وتغطي نص الفقاعة نفسها اللي المستخدم اختارها.
  final Rect? bubbleRect;

  /// بنود الشريط بترتيبها (RTL: أول واحد = أقصى اليمين).
  final List<MessageContextAction> barActions;

  final List<String> palette;
  final void Function(MessageContextAction action) onAction;
  final void Function(String emoji) onReact;
  final VoidCallback onOverflow;

  /// زر «+» في الكبسولة: بيفتح منتقي الإيموجي الكامل (زي واتساب).
  final VoidCallback onMoreEmoji;

  /// مفتاح زر ⋮ — قائمة ⋮ بتتفتح تحته بالظبط.
  final GlobalKey overflowKey;

  /// ارتفاع شريط الأكشن من الـAPK (`0x7f070994`).
  static const double barHeight = 64;

  /// أيقونة 24dp جوه هدف لمس 48dp — مقاس Material القياسي، مش من الـAPK.
  static const double iconSize = 24;
  static const double tapTarget = 48;

  /// الكبسولة (مش من الـAPK — الـlayout مرسوم في الكود).
  static const double pillHeight = 48;
  static const double pillRadius = 24;
  static const double emojiSize = 28;
  static const double pillGap = 8;

  /// مقاس إيموجي شبكة المنتقي (مش الكبسولة).
  static const double pickerEmojiSize = 24;

  /// ارتفاع شبكة منتقي الإيموجي (٥ صفوف × 48dp).
  static const double pickerHeight = 240;

  @override
  Widget build(BuildContext context) {
    final Size size = MediaQuery.sizeOf(context);
    // الشريط على شاشة ضيقة (320dp مع تكبير خط): الأهداف بتضيق عشان مفيش
    // أيقونة تطلع بره الشاشة، وحدها الأدنى 40dp (أقل من كده مش هدف لمس سليم).
    final int slots = barActions.length + 1;
    final double target = math.max(
      40,
      math.min(tapTarget, (size.width - Space.u8 * 2) / slots),
    );
    // أقصى ارتفاع مسموح للكبسولة لازم يوقف تحت الهيدر، مش عند حد الشاشة:
    // قبل كده الحد كان size.height - pillHeight، فالكبسولة كانت تطلع فوق
    // الهيدر وتغطي اسم المحادثة.
    final double topReserve =
        MediaQuery.paddingOf(context).top + barHeight + pillHeight;
    // أعلى موضع مسموح: قاع الكبسولة لازم يوقف تحت الشريط، مش فوقه.
    final double maxBottom = math.max(0.0, size.height - topReserve);
    // فوق الفقاعة: قاعها يبقى `pillGap` فوق حد الفقاعة العلوي.
    // تحتها: قاعها يبقى `pillGap` تحت حد الفقاعة السفلي.
    final Rect? bubble = bubbleRect;
    final double aboveBottom = bubble == null
        ? size.height - anchor.dy + pillGap
        : size.height - bubble.top + pillGap;
    // `bottom` بُعد قاع الكبسولة عن قاع الشاشة، فنطرح ارتفاعها كمان.
    final double belowBottom = bubble == null
        ? aboveBottom
        : size.height - bubble.bottom - pillGap - pillHeight;
    // لو مفيش مكان فوق (الفقاعة لازقة في الهيدر) الكبسولة تنزل تحتها.
    // ولو الاتنين مش متاحين (فقاعة طويلة) تفضل أعلى موضع مسموح عشان
    // تفضل ظاهرة.
    final double pillBottom = aboveBottom <= maxBottom
        ? aboveBottom
        : (belowBottom >= 0 ? belowBottom : maxBottom);
    final double anchorX = bubble?.center.dx ?? anchor.dx;

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: <Widget>[
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: GestureDetector(
              onTap: () {},
              child: Container(
                // خلفية الشريط لازم تكون معتمة تمامًا: كان لون
                // topBarBg بيتحسب لوحده، ولما يطلع شفاف أو نص شفاف هيدر
                // المحادثة اللي تحت بيتشاف من خلاله، فالاسم والأيقونات
                // بيتداخلوا ويبقى المستخدم مش عارف بيدوس إيه (واحد دوس
                // على «حذف من عندك» بالغلط بسبب ده).
                color: Color.alphaBlend(
                  AppChatColors.of(context).topBarBg,
                  Theme.of(context).scaffoldBackgroundColor,
                ),
                child: SafeArea(
                  bottom: false,
                  child: SizedBox(
                    height: barHeight,
                    child: Row(
                      children: <Widget>[
                        for (final MessageContextAction action in barActions)
                          _BarIcon(
                            action: action,
                            target: target,
                            onTap: () => onAction(action),
                          ),
                        const Spacer(),
                        _BarIcon(
                          key: overflowKey,
                          action: const MessageContextAction(
                            id: 'overflow',
                            label: 'المزيد',
                            icon: Icons.more_vert,
                          ),
                          target: target,
                          onTap: onOverflow,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // الكبسولة بتتعلّق على نقطة الضغط أفقيًا (anchor.dx) وبتتقصّ
          // جوه الشاشة عند الحرف. قبل كده كانت left: 0 / right: 0 + Center،
          // فكانت بتطلع في نص الشاشة دايمًا وبتغطي رسالة تانية غير اللي
          // المستخدم ضغط عليها.
          Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: _ReactionPillLayout(
                anchor: Offset(anchorX, anchor.dy),
                bottom: pillBottom,
              ),
              child: _ReactionPill(
                palette: palette,
                onReact: onReact,
                onMore: onMoreEmoji,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarIcon extends StatelessWidget {
  const _BarIcon({
    super.key,
    required this.action,
    required this.onTap,
    this.target = MessageActionsOverlay.tapTarget,
  });

  final MessageContextAction action;
  final VoidCallback onTap;
  final double target;

  @override
  Widget build(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    return SizedBox(
      width: target,
      height: target,
      child: IconButton(
        tooltip: action.label,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        iconSize: MessageActionsOverlay.iconSize,
        icon: Icon(
          action.icon,
          color: action.isDestructive ? context.colors.danger : c.topBarIcon,
        ),
      ),
    );
  }
}

class _ReactionPill extends StatelessWidget {
  const _ReactionPill({
    required this.palette,
    required this.onReact,
    required this.onMore,
  });

  final List<String> palette;
  final void Function(String emoji) onReact;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MessageActionsOverlay.pillHeight,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: Space.u8),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadiusDirectional.circular(
          MessageActionsOverlay.pillRadius,
        ),
        boxShadow: context.shadows.floating,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final String emoji in palette)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onReact(emoji),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: Space.u4,
                ),
                child: Text(
                  emoji,
                  style: const TextStyle(
                    fontSize: MessageActionsOverlay.emojiSize,
                  ),
                ),
              ),
            ),
          // «+» في آخر الصف = أقصى الشمال في RTL، زي واتساب.
          InkWell(
            customBorder: const CircleBorder(),
            onTap: onMore,
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u8,
              ),
              child: Icon(
                Icons.add,
                size: MessageActionsOverlay.iconSize,
                color: AppChatColors.of(context).topBarIcon,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// منتقي إيموجي بسيط: بحث + شبكة. بيرجّع الإيموجي المختار أو null.
///
/// واتساب بيستخدم منتقي إيموجي كامل؛ مفيش منتقي عندنا، فده أقل حاجة شغالة:
/// بحث بالكلمة العربية والإنجليزية.
Future<String?> showReactionEmojiPicker(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    // الشيت بيقعد جوه إطار الشيتات الموحّد (سطح + استدارة + هامش الكيبورد
    // من RsBottomSheetFrame)، فخلفية المودال نفسها شفافة.
    backgroundColor: Colors.transparent,
    builder: (BuildContext sheetContext) => const _EmojiPickerSheet(),
  );
}

class _EmojiPickerSheet extends StatefulWidget {
  const _EmojiPickerSheet();

  @override
  State<_EmojiPickerSheet> createState() => _EmojiPickerSheetState();
}

class _EmojiPickerSheetState extends State<_EmojiPickerSheet> {
  String _query = '';

  /// إيموجي + كلمات البحث بتاعته (عربي وإنجليزي).
  static const List<(String, String)> _all = <(String, String)>[
    ('❤️', 'قلب حب love heart'),
    ('👍', 'تمام موافق like thumbs'),
    ('👎', 'رفض dislike'),
    ('😂', 'ضحك laugh joy'),
    ('🤣', 'ضحك كتير rofl'),
    ('😮', 'متفاجئ wow surprise'),
    ('😢', 'زعل حزين sad cry'),
    ('😭', 'عياط بكاء sob'),
    ('🙏', 'شكرا دعاء thanks pray'),
    ('😍', 'حب اعجاب love eyes'),
    ('😘', 'بوسة kiss'),
    ('😊', 'ابتسامة smile'),
    ('😁', 'ضحكة grin'),
    ('😉', 'غمزة wink'),
    ('😎', 'نضارة cool'),
    ('🤔', 'تفكير think'),
    ('😅', 'مكسوف sweat'),
    ('😡', 'غضب angry'),
    ('🔥', 'نار fire'),
    ('💯', 'مية hundred'),
    ('👏', 'تصفيق clap'),
    ('💪', 'قوة strong'),
    ('🎉', 'حفلة احتفال party'),
    ('✅', 'صح تمام check'),
    ('❌', 'غلط خطأ wrong'),
    ('⭐', 'نجمة star'),
    ('🌹', 'وردة rose'),
    ('☕', 'قهوة coffee'),
    ('🍵', 'شاي tea'),
    ('🍽️', 'أكل food'),
    ('⚽', 'كورة football'),
    ('🎵', 'موسيقى music'),
    ('📷', 'كاميرا camera'),
    ('💔', 'قلب مكسور heartbreak'),
    ('😴', 'نوم sleep'),
    ('🤝', 'اتفاق handshake'),
    ('👌', 'تمام ok'),
    ('🫡', 'تحية salute'),
    ('😇', 'ملاك angel'),
    ('🤯', 'مصدوم mind blown'),
  ];

  @override
  Widget build(BuildContext context) {
    final String q = _query.trim().toLowerCase();
    final List<String> shown = <String>[
      for (final (String emoji, String keys) in _all)
        if (q.isEmpty || keys.contains(q)) emoji,
    ];
    // الإطار الموحّد: بيبعد المحتوى عن الكيبورد بـviewInsets.bottom، وكان
    // الشيت ده بيتغطى تحت الكيبورد لما تفتح البحث.
    return RsBottomSheetFrame(
      padding: const EdgeInsetsDirectional.all(Space.u16),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              onChanged: (String v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'دوّر على إيموجي',
                isDense: true,
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: Space.u12),
            // Flexible + سقف ارتفاع: لما الكيبورد يفتح المساحة بتقل،
            // والشبكة بتقصر معاها بدل ما الـColumn يطفح (كان بيطفح ١٣٩px
            // على كيبورد ٣٠٠).
            Flexible(
              child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxHeight: MessageActionsOverlay.pickerHeight,
              ),
              child: shown.isEmpty
                  ? const Center(child: Text('مفيش إيموجي بالاسم ده'))
                  : GridView.count(
                      crossAxisCount: 8,
                      children: <Widget>[
                        for (final String emoji in shown)
                          InkWell(
                            onTap: () => Navigator.of(context).pop(emoji),
                            child: Center(
                              child: Text(
                                emoji,
                                style: const TextStyle(fontSize: MessageActionsOverlay.pickerEmojiSize),
                              ),
                            ),
                          ),
                      ],
                    ),
              ),
            ),
          ],
        ),
    );
  }
}

/// بتثبّت الكبسولة أفقيًا على نقطة الضغط: مركزها على `anchor.dx`، وبتتقصّ
/// جوه الشاشة لما الضغط يبقى عند الحرف عشان ما تخرجش بره.
///
/// الشريط العلوي و⋮ مالهمش علاقة بالحساب ده — الكبسولة بس.
class _ReactionPillLayout extends SingleChildLayoutDelegate {
  const _ReactionPillLayout({required this.anchor, required this.bottom});

  /// نقطة الضغط على الرسالة (global).
  final Offset anchor;

  /// بُعد قاع الكبسولة عن قاع الشاشة.
  final double bottom;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // نص الكبسولة على نقطة الضغط، وبعدين قصّ عند الحرفين.
    final double maxLeft = math.max(0.0, size.width - childSize.width);
    final double left = (anchor.dx - childSize.width / 2).clamp(0.0, maxLeft);
    final double maxTop = math.max(0.0, size.height - childSize.height);
    final double top = (size.height - bottom - childSize.height).clamp(
      0.0,
      maxTop,
    );
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_ReactionPillLayout oldDelegate) =>
      oldDelegate.anchor != anchor || oldDelegate.bottom != bottom;
}
