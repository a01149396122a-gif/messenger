import 'package:flutter/material.dart';

import '../../theme/chat_colors.dart';
import '../../theme/design_tokens.dart';
import './app_field.dart';

/// إجراء في آخر الهيدر: أيقونة 24 جوه مساحة لمس 48.
@immutable
class AppHeaderAction {
  const AppHeaderAction({
    this.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
    this.enabled = true,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final Color? color;

  /// الزر معطّل: الأيقونة بتبهت، والضغط مابيعملش حاجة، وقارئ الشاشة
  /// بيعلنه معطّل. بيستخدم في وضع التحديد وانت لسه ما اخترتش رسالة —
  /// قبل كده «نسخ/حفظ/حذف» كانوا بنفس الشكل عند ٠ وعند ٢.
  final bool enabled;

  /// مفتاح اختياري للزر نفسه: الشاشة اللي بتفتح قائمة منسدلة بتحتاجه عشان
  /// تعرف مكان الزر على الشاشة وتفتح القائمة تحته.
  final Key? key;
}

/// وضع البحث في الهيدر: الحقل بياخد الشريط كله لحد ما يتقفل.
@immutable
class AppHeaderSearch {
  const AppHeaderSearch({
    required this.controller,
    required this.onClose,
    this.hintText = 'بحث',
    this.onChanged,
    this.onSubmitted,
    this.autofocus = true,
  });

  final TextEditingController controller;

  /// القفل بيرجّع الشريط لشكله العادي.
  final VoidCallback onClose;

  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
}

/// هيدر الشاشة الواحد، بشكل واتساب على أندرويد:
///
/// 56dp على سطح الشريط من غير فاصل، ومن ناحية البداية (يمين في RTL):
/// سهم رجوع (اختياري)، أفاتار 40 بنقطة «متصل» في ركنه السفلي (اختياري)،
/// عنوان 16 semi-bold وتحته سطر 13 هادي (اختياري)، وفي الآخر أيقونات 24
/// على مساحة لمس 48.
///
/// كل الشاشات بتاخد الهيدر ده؛ مفيش نسخة خاصة في أي شاشة.
class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  const AppHeader({
    super.key,
    required this.title,
    this.titleIcon,
    this.titleLogo,
    this.onBack,
    this.subtitle,
    this.isOnline = false,
    this.avatar,
    this.avatarWidget,
    this.initials,
    this.actions = const <AppHeaderAction>[],
    this.trailingWidgets = const <Widget>[],
    this.leading,
    this.titleStyle,
    this.onTitleTap,
    this.barHeight = height,
    this.scale = 1,
    this.search,
    this.showDivider = false,
    this.animateTitle = false,
    this.titleWidget,
    this.color,
    this.backgroundColor,
    this.titleBottomPadding,
  });

  final String title;

  /// خلفية الشريط. null = [AppChatColors.topBarBg] (الافتراضي في التطبيق).
  /// شاشة المحادثة بتمرّر لون ورق الشات، لأن الـAPK بيحل خلفية الهيدر
  /// هناك على `?0x7f0409bc` — نفس لون الخلفية بالظبط.
  final Color? color;

  /// بديل الودجت للعنوان: لو متبعت، بيرسم بدل النص العادي (نفس المكان
  /// ونفس المساحة). الشات بيستخدمه يعمل cross-fade بين اسم المحادثة
  /// وبيّلة التاريخ وهي بتسكرول لفوق.
  ///
  /// لو null، السلوك زي ما هو بالظبط: النص [title].
  final Widget? titleWidget;

  /// ستايل العنوان لو الشاشة عايزة مقاس/وزن مختلف (زي «Kokly» 21 w700 في
  /// قائمة المحادثات). null = ستايل المحادثة الافتراضي.
  final TextStyle? titleStyle;

  /// أيقونة صغيرة قبل العنوان.
  final IconData? titleIcon;

  /// لوجو التطبيق قبل العنوان؛ بيغلب [titleIcon] لما يكون موجود.
  final Widget? titleLogo;

  /// سهم الرجوع؛ null يعني شاشة جذر من غير رجوع.
  final VoidCallback? onBack;

  /// السطر الهادي تحت العنوان (حالة أو اسم مستخدم).
  final String? subtitle;

  /// بيخلي سطر الحالة أخضر — للحالة الحقيقية بس، مش للشكل.
  final bool isOnline;

  /// ضغطة على الاسم/الحالة. في الشات بتفتح معلومات الجروب أو بروفايل الطرف
  /// التاني، زي ما كان قبل ما الهيدر يوحّد.
  final VoidCallback? onTitleTap;

  /// معامل تكبير الهيدر مع تكبير نص النظام (1 = الحجم العادي). الشاشة اللي
  /// بتكبر الهيدر بتمرّره، وبتحسب بيه preferredSize بتاعها كمان.
  final double scale;

  /// لو مش null، العنوان بيتحاذى تحت بمسافة [titleBottomPadding] بدل ما
  /// يتوسّط. هيدر الرئيسية في واتساب كده (`gravity=bottom` + 13dp).
  final double? titleBottomPadding;

  /// لون خلفية البار. null = لون البار من الثيم ([AppChatColors.topBarBg]).
  /// قائمة المحادثات بتمرر خلفية الثيم نفسها (#0B141A) زي home في واتساب.
  final Color? backgroundColor;

  /// صورة الأفاتار؛ لو null بنرسم الحروف الأولى.
  final ImageProvider? avatar;

  /// أفاتار جاهز من الشاشة (زي UserAvatar بنقطة الحالة) — بيغلب [avatar]
  /// و[initials]، وبيفضل جوه مساحة 40 في الهيدر.
  final Widget? avatarWidget;

  /// الحروف الأولى لما مفيش صورة.
  final String? initials;

  /// إجراءات آخر الهيدر (واحد أو اتنين).
  final List<AppHeaderAction> actions;

  /// عناصر مخصصة في آخر الهيدر (قايمة خيارات مثلًا) — بتتحط بعد
  /// [actions] بنفس مساحة اللمس.
  final List<Widget> trailingWidgets;

  /// عنصر مخصص مكان زرار الرجوع.
  final Widget? leading;

  /// لو موجود، الشريط بيتحول لحقل بحث ويرجع عادي لما يتقفل.
  final AppHeaderSearch? search;

  /// فاصل تحت الهيدر؛ واتساب من غيره، فده مقفول افتراضيًا.
  final bool showDivider;

  /// العنوان والحالة بيدخلوا بحركة لما الشاشة تتفتح (صف ٦). مقفول
  /// افتراضيًا عشان باقي الشاشات ما تتغيرش من غير سبب.
  final bool animateTitle;

  /// ارتفاع الشريط: 48 + 8 = 56 (الافتراضي). الشاشات اللي المواصفة
  /// بتطلب فيها u64 بتبعت [barHeight].
  static const double height = Space.u48 + Space.u8;

  /// ارتفاع الشريط الفعلي للشاشة دي.
  final double barHeight;

  /// مساحة زيادة لشريط البحث فوق [barHeight].
  ///
  /// ٨px كانت كفاية لحد خط ١.٠. على ٣٢٠dp بخط ١.٣ محتوى `AppField` بقى
  /// ٦٥px والمساحة كانت ٦٤ — overflow ١px تحت (الودجت اتحدد بالاسم في
  /// رن 52952149069: `Column` جوه `app_field.dart:195` ← `_SearchBar`).
  /// ٢px زيادة (٦٦) بتسد الحالة القصوى وبتأثر على شريط البحث بس — الشريط
  /// العادي بيفضل ٥٦ زي المواصفة.
  static const double _searchExtra = Space.u8 + Space.u2;

  @override
  Size get preferredSize => Size.fromHeight(
        // حقل البحث أطول من الشريط العادي: من غير المساحة الزيادة دي
        // الحقل كان بيفيض جوه الـColumn بتاعه (overflow في الـlayout
        // وحدود الحقل بتتقص).
        search != null ? barHeight + _searchExtra : barHeight,
      );

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final chat = AppChatColors.of(context);
    final typography = context.typography;
    final hasAvatar =
        avatarWidget != null || avatar != null || initials != null;
    final search = this.search;
    // سطر حالة فاضي ('') مش «مفيش سطر حالة»: الـColumn كان بيفضل محجوز
    // ليه سطر كامل، فالعنوان كان بيطلع فوق منتصف الأفاتار بـ٩٫٤dp
    // (مقاس على 1080×2400). الشرط على المحتوى مش على null بس.
    final hasSubtitle = subtitle != null && subtitle!.trim().isNotEmpty;

    return Material(
      // الشاشات اللي خلفيتها هي خلفية الثيم (زي قائمة الشات في
      // واتساب) بتمرر اللون هنا؛ الافتراضي هو لون البار المعتاد.
      color: backgroundColor ?? color ?? chat.topBarBg,
      child: SafeArea(
        bottom: false,
        child: Container(
          constraints: BoxConstraints(minHeight: height * scale),
          decoration: BoxDecoration(
            border: showDivider
                ? Border(
                    bottom: BorderSide(
                      color: chat.barDivider,
                      width: Sizes.dividerThickness,
                    ),
                  )
                : null,
          ),
          padding: EdgeInsets.symmetric(horizontal: Space.u4),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: scale > 1 ? scale : 1.3,
            // تبديل الهيدر بين الحقل والعنوان بحركة قصيرة بدل القفزة:
            // الحقل بيكبر في مكانه اللي هو أصلاً فيه، فالمستخدم شايف من فين
            // جات الحركة. المدد من التوكنز، ولما الحركة تتقفل بتبقى صفر.
            child: TweenAnimationBuilder<double>(
              // المفتاح بيتغيّر مع الوضع، فالمحتوى الجديد بيبدأ حركته من
              // الأول: الحقل بيدخل بـfade وتكبير خفيف في مكانه بدل القفزة.
              key: ValueKey<bool>(search != null),
              tween: Tween<double>(begin: 0, end: 1),
              duration: context.motion.normal,
              curve: context.motion.emphasizedCurve,
              builder: (context, t, child) {
                // إزاحة صغيرة من ناحية البداية (u12) مع الـfade: المحتوى
                // بيدخل من ناحية العنوان اللي كان قاعد مكانه.
                final bool rtl =
                    Directionality.of(context) == TextDirection.rtl;
                final double dx = (rtl ? -Space.u12 : Space.u12) * (1 - t);
                return Opacity(
                  opacity: t,
                  child: Transform.translate(
                    offset: Offset(dx, 0),
                    child: child,
                  ),
                );
              },
              child: search != null
                ? _SearchBar(
                    key: const ValueKey<String>('header-search'),
                    search: search,
                  )
                : Row(
                    key: const ValueKey<String>('header-title'),
                    children: <Widget>[
                      if (leading != null)
                        leading!
                      else if (onBack != null)
                        _HeaderButton(
                          // سهم الرجوع بيتقلب مع الاتجاه، فبيشاور ناحية الرجوع.
                          icon: Icons.arrow_back,
                          mirrorInRtl: true,
                          onPressed: onBack!,
                          tooltip: 'رجوع',
                          color: chat.topBarIcon,
                          scale: scale,
                        ),
                      if (avatarWidget != null)
                        Padding(
                          padding: EdgeInsetsDirectional.only(end: Space.u8),
                          child: SizedBox(
                            width: Sizes.avatarSm,
                            height: Sizes.avatarSm,
                            child: avatarWidget,
                          ),
                        )
                      else if (hasAvatar)
                        _HeaderAvatar(
                          avatar: avatar,
                          initials: initials,
                          title: title,
                          isOnline: isOnline,
                        ),
                      Expanded(
                        // design-lint: ok (هدف اسم الشات 212×44 — صف الهيدر
                        // ٤٤ جوه بار ٥٦، و٤٨ بيزحزح العنوان ٤px عشان رقم)
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onTitleTap,
                          // عنوان الرئيسية في واتساب كلمة علامة ثابتة الحجم:
                          // مش بتكبر مع تكبير نص النظام، والبار ٥٦ مقفول.
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor:
                                titleBottomPadding == null ? double.infinity : 1.0,
                            child: SizedBox(
                            height: titleBottomPadding == null
                                ? null
                                : barHeight * scale,
                            child: Padding(
                            padding: EdgeInsetsDirectional.only(
                              start: Space.u8,
                              end: Space.u8,
                              bottom: titleBottomPadding ?? 0,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              // من غير سطر حالة، الاسم لازم يتمركز رأسياً مع
                              // الصورة الشخصية — كان بيتحاذى تحت فبيطلع فوقها.
                              mainAxisAlignment: hasSubtitle
                                  ? MainAxisAlignment.end
                                  : MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    if (titleLogo != null) ...<Widget>[
                                      titleLogo!,
                                      SizedBox(width: Space.u6),
                                    ] else if (titleIcon != null) ...<Widget>[
                                      Icon(
                                        titleIcon,
                                        size: Sizes.iconSm,
                                        color: tokens.textSecondary,
                                      ),
                                      SizedBox(width: Space.u4),
                                    ],
                                    Flexible(
                                      child: titleWidget ??
                                      _TitleIn(
                                        animate: animateTitle,
                                        child: Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        // توزيع السطر بالتساوي: الافتراضي بيحط
                                        // مساحة أكبر فوق الحبر، فالاسم كان
                                        // بيطلع فوق منتصف الصورة الشخصية.
                                        style: (titleStyle ??
                                                context.chatMessageText.copyWith(
                                                  color: tokens.textPrimary,
                                                  fontWeight: FontWeight.w600,
                                                ))
                                            .copyWith(
                                          leadingDistribution:
                                              TextLeadingDistribution.even,
                                        ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (hasSubtitle)
                                  _TitleIn(
                                    animate: animateTitle,
                                    child: Text(
                                      subtitle!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: typography.meta.copyWith(
                                        color: isOnline
                                            ? tokens.success
                                            : tokens.textSecondary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          ),
                          ),
                        ),
                      ),
                      for (final action in actions)
                        _HeaderButton(
                          key: action.key,
                          icon: action.icon,
                          onPressed: action.onPressed,
                          tooltip: action.tooltip,
                          color: action.color ?? chat.topBarIcon,
                          enabled: action.enabled,
                        ),
                      ...trailingWidgets,
                      if (actions.isEmpty && trailingWidgets.isEmpty)
                        SizedBox(width: Space.u4),
                    ],
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

/// أفاتار الهيدر: 40، ونقطة «متصل» في ركنه السفلي (ناحية النص).
class _HeaderAvatar extends StatelessWidget {
  const _HeaderAvatar({
    required this.avatar,
    required this.initials,
    required this.title,
    required this.isOnline,
  });

  final ImageProvider? avatar;
  final String? initials;
  final String title;
  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final chat = AppChatColors.of(context);
    final letters = (initials ?? title).trim();
    final label = letters.isEmpty ? '?' : letters.substring(0, 1);

    return Semantics(
      label: 'صورة $title',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: Sizes.avatarSm,
        height: Sizes.avatarSm,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            ClipOval(
              child: SizedBox(
                width: Sizes.avatarSm,
                height: Sizes.avatarSm,
                child: avatar == null
                    ? Container(
                        color: tokens.card,
                        alignment: AlignmentDirectional.center,
                        child: Text(
                          label,
                          style: context.chatMessageText.copyWith(
                            color: tokens.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : Image(image: avatar!, fit: BoxFit.cover),
              ),
            ),
            if (isOnline)
              PositionedDirectional(
                bottom: Space.u0,
                end: Space.u0,
                child: Container(
                  width: Space.u10,
                  height: Space.u10,
                  decoration: BoxDecoration(
                    color: chat.online,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: chat.topBarBg,
                      width: Sizes.ringSpread,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// زرار في الهيدر: مساحة لمس 48 وأيقونة 24.
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.color,
    this.tooltip,
    this.scale = 1,
    this.mirrorInRtl = false,
    this.enabled = true,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final Color color;
  final String? tooltip;
  final double scale;

  /// الزر المعطّل بيمنع اللمس ويبهت لونه، وبيفضل مقاسه زي ما هو.
  final bool enabled;

  /// أيقونة اتجاهية (سهم الرجوع): بتتقلب في RTL.
  final bool mirrorInRtl;

  @override
  Widget build(BuildContext context) {
    final button = Semantics(
      button: true,
      label: tooltip,
      // `excludeSemantics` بيشيل شجرة الوصول اللي جوه (الـInkWell)، فمن
      // غيره الزرار كان بيوصل لقارئ الشاشة كـ«button» من غير أي أكشن
      // ضغط: بيسمعه ومش قادر يفعّله. الأكشن هنا هو اللي بيخلي الزرار
      // شغّال للقارئ، وبيتنفّذ بنفس `onPressed` بتاع اللمس.
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      enabled: enabled,
      child: InkWell(
        // معطّل = مفيش onTap خالص: الضغطة ما بتوصلش للشاشة، واللمسة
        // ما بتطلعش موجة على حاجة مش هتعمل حاجة.
        onTap: enabled ? onPressed : null,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: Sizes.touchTargetMin * scale,
          height: Sizes.touchTargetMin * scale,
          child: Icon(
            icon,
            size: Sizes.iconLg * scale,
            color: enabled ? color : color.withValues(alpha: Opacities.a40),
            textDirection: mirrorInRtl ? TextDirection.rtl : TextDirection.ltr,
          ),
        ),
      ),
    );

    if (tooltip == null) return button;
    // excludeFromSemantics: الاسم بيتقرا من Semantics اللي فوق. من غيرها
    // قارئ الشاشة بيقول «رجوع رجوع» — مرة من الـlabel ومرة من الـtooltip.
    return Tooltip(
      message: tooltip!,
      excludeFromSemantics: true,
      child: button,
    );
  }
}

/// شريط البحث اللي بياخد مكان الهيدر: حقل في النص وزرار قفل في البداية.
class _SearchBar extends StatelessWidget {
  const _SearchBar({super.key, required this.search});

  final AppHeaderSearch search;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;

    return Row(
      children: <Widget>[
        _HeaderButton(
          icon: Icons.close,
          onPressed: search.onClose,
          tooltip: 'إغلاق البحث',
          color: tokens.textPrimary,
        ),
        SizedBox(width: Space.u4),
        Expanded(
          // زر المسح بيظهر بس لما يكون فيه نص، وبيعمل نفس اللي بيعمله
          // المستخدم لو مسح بإيده: تفريغ الحقل + إعادة الفلترة.
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: search.controller,
            builder: (BuildContext context, TextEditingValue value, Widget? _) {
              return AppField(
                controller: search.controller,
                hintText: search.hintText,
                leadingIcon: Icons.search,
                // (ك-٣): حقل البحث في قايمة الدردشات كبسولة 40، نص 15،
                // والتركيز عليه بيرسم إطار أخضر 2px.
                focusRing: true,
                minHeight: WaSearchField.height,
                textStyle: TextStyle(fontSize: WaSearchField.listFontSize),
                autofocus: search.autofocus,
                onChanged: search.onChanged,
                onSubmitted: search.onSubmitted,
                semanticLabel: search.hintText,
                trailing: value.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.cancel),
                        iconSize: Sizes.iconSm,
                        tooltip: 'مسح البحث',
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: Space.u32,
                          minHeight: Space.u32,
                        ),
                        color: context.colors.textSecondary,
                        onPressed: () {
                          search.controller.clear();
                          search.onChanged?.call('');
                        },
                      ),
              );
            },
          ),
        ),
        SizedBox(width: Space.u4),
      ],
    );
  }
}

/// العنوان/الحالة في الهيدر: بيدخلوا بـfade وحركة أفقية u8 لما الشاشة
/// تتفتح (صف ٦). الارتفاع وزر الرجوع ثابتين — اللي بيتحرك هو النص بس.
class _TitleIn extends StatelessWidget {
  const _TitleIn({required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: context.motion.normal,
      curve: context.motion.emphasizedCurve,
      builder: (context, t, inner) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(-Space.u8 * (1 - t), 0),
          child: inner,
        ),
      ),
      child: child,
    );
  }
}
