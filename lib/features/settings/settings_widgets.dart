import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/design.dart';
import '../../design/numerals.dart';

bool settingsDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// لون الإجراء الهدّام: مقاس على خلفية الشاشة (8.25:1 داكن، 7.85:1 فاتح).
Color settingsDanger(BuildContext context) => settingsDark(context)
    ? const Color(
        0xFFFF8A94) // design-lint: ok — لون إجراء هدّام مقاس على خلفية الشاشة
    : const Color(0xFFA31515); // design-lint: ok — نفس اللون في الوضع الفاتح

/// الـhintText فوق تكبير 1.6 بيتقص جوّه الحقل (النص بيدخل تحت الكلمة
/// الإرشادية فبتطلع مقطوعة)، فبنشيله ونسيب الحقل فاضي — نفس قاعدة كومبوزر
/// المحادثة. الحقل نفسه بيفضل زي ما هو، اللي بيتشال الكلمة الإرشادية بس.
String? settingsHintText(BuildContext context, String? hint) =>
    MediaQuery.textScalerOf(context).scale(1) > Layout.textScaleCompactThreshold
        ? null
        : hint;

/// ديكور الحقل الموحّد في شاشات الدخول والإعدادات: حشو H14 V12،
/// استدارة r12، حد 1 border (وتركيز 2 accentGoldBorder)، وارتفاع أدنى 48.
InputDecoration settingsFieldDecoration(
  BuildContext context, {
  String? labelText,
  String? hintText,
  String? prefixText,
  String? helperText,
  Widget? suffixIcon,
  String? errorText,
}) {
  final radius = BorderRadius.circular(Radii.r12);
  OutlineInputBorder edge(Color color, double width) => OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
        // فاصل أوسع حوالين الليبل العائم بدل 4px الافتراضية: النص بيلمس
        // الخط وباين كأنه ملزوق في الحد.
        gapPadding: 8,
      );
  return InputDecoration(
    // الليبل العائم بيتحط في نص الحد بالظبط، والحروف العربية مالهاش
    // هبوط في سطرها فبتطلع قاعدة على الخط. الـPadding ده بيرفع النص
    // لفوق شوية فيبان طالع فوق الحد بدل ما يبقى عليه.
    label: labelText == null
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(bottom: Space.u4),
            child: Text(labelText),
          ),
    hintText: settingsHintText(context, hintText),
    prefixText: prefixText,
    helperText: helperText,
    suffixIcon: suffixIcon,
    errorText: errorText,
    contentPadding: const EdgeInsetsDirectional.symmetric(
      horizontal: Space.u14,
      vertical: Space.u12,
    ),
    constraints: const BoxConstraints(minHeight: Sizes.touchTargetMin),
    border: edge(context.colors.border, Sizes.borderWidth),
    enabledBorder: edge(context.colors.border, Sizes.borderWidth),
    focusedBorder:
        edge(context.colors.accentGoldBorder, Sizes.focusBorderWidth),
    errorBorder: edge(context.colors.danger, Sizes.borderWidth),
    focusedErrorBorder: edge(context.colors.danger, Sizes.focusBorderWidth),
  );
}

/// الزر الأساسي الموحّد: ارتفاع 48، استدارة r12، خلفية accentGold ونص
/// onAccentGold، وضغط 0.97 في fast (Pressable).
Widget settingsPrimaryButton(
  BuildContext context, {
  required String label,
  VoidCallback? onPressed,
  bool loading = false,
  // `false` جوه حوارات (`AlertDialog.actions`): `Size.fromHeight` معناها
  // عرض لانهائي، فـOverflowBar كان بيمدّد الزرار على عرض الحوار ويقص
  // اللي جنبه («إلغاء»). الشيتات والشاشات بتسيبها `true` زي ما هي.
  bool expand = true,
}) {
  final enabled = onPressed != null && !loading;
  return Pressable(
    enabled: enabled,
    borderRadius: BorderRadius.circular(Radii.r12),
    child: FilledButton(
      onPressed: enabled ? onPressed : null,
      style: FilledButton.styleFrom(
        minimumSize: expand
            ? const Size.fromHeight(Sizes.touchTargetMin)
            : const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
        backgroundColor: context.colors.accentGold,
        foregroundColor: context.colors.onAccentGold,
        disabledBackgroundColor: context.colors.card,
        disabledForegroundColor: context.colors.textDisabled,
        // نمط الزرار من التوكنز، وعيلة الخط من TextTheme (اللي الثيم
        // بيلزق فيها Cairo) — من غير كده الزر بيطلع بحروف مربعة في التست
        // وبخط النظام على الجهاز.
        textStyle: context.texts.labelLarge?.merge(context.typography.button),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.r12),
        ),
      ),
      child: loading
          ? SizedBox(
              width: Sizes.iconMd,
              height: Sizes.iconMd,
              child: CircularProgressIndicator(
                strokeWidth: Sizes.focusBorderWidth,
                color: context.colors.onAccentGold,
              ),
            )
          : Text(label),
    ),
  );
}

/// شريط خطأ داخل الكارت: استدارة r10، شريط 3 عند start بلون الخطر، ونص
/// caption بلون الخطر.
Widget settingsErrorBar(BuildContext context, String message) {
  return Semantics(
    liveRegion: true,
    child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(Radii.r10),
        border: Border.all(
          color: context.colors.danger,
          width: Sizes.borderWidth,
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              width: Sizes.progressBarHeight,
              color: context.colors.danger,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: Space.u12,
                  vertical: Space.u8,
                ),
                child: Text(
                  message,
                  style: context.typography.caption.copyWith(
                    color: context.colors.danger,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// زرار إجراء هدّام: لون ووزن مختلفين عن «إلغاء» عشان ميبقوش شبه بعض.
TextButton destructiveTextButton(
  BuildContext context, {
  required String label,
  VoidCallback? onPressed,
}) =>
    TextButton(
      onPressed: onPressed == null
          ? null
          : () {
              // تأكيد فعل هدّام: أثقل رد لمسي في التطبيق، ووقت الضغط نفسه.
              HapticFeedback.heavyImpact();
              onPressed();
            },
      style: TextButton.styleFrom(foregroundColor: settingsDanger(context)),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );

class SettingsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SettingsAppBar(
    this.title, {
    super.key,
    this.actions,
    this.headerActions,
    this.search,
    this.back = true,
    this.divider = false,
  });
  final String title;
  final List<Widget>? actions;

  /// إجراءات الهيدر القياسية (أيقونة 24 جوه مساحة لمس 48).
  final List<AppHeaderAction>? headerActions;

  /// وضع البحث في الهيدر: الحقل بياخد الشريط كله لحد ما يتقفل.
  final AppHeaderSearch? search;

  /// الشاشة الرئيسية مش بيتحط عليها سهم رجوع عقيم.
  final bool back;

  /// فاصل سفلي رفيع تحت الهيدر (شاشة الإعدادات الأم بتطلبه).
  final bool divider;

  @override
  Size get preferredSize => Size.fromHeight(
      // نفس حساب AppHeader: شريط البحث بياخد 4dp زيادة فوق الشريط.
      AppHeader.height + (search != null ? Space.u4 : 0));

  /// هيدر التطبيق الواحد: الإعدادات مش بتمتلك نسخة خاصة، بتلبس AppHeader.
  @override
  Widget build(BuildContext context) => AppHeader(
        title: title,
        onBack: back ? () => Navigator.of(context).maybePop() : null,
        actions: headerActions ?? const <AppHeaderAction>[],
        search: search,
        trailingWidgets: actions ?? const <Widget>[],
        showDivider: divider,
      );
}

/// حقل نص بعدّاد عربي تحت الحقل. عدّاد Flutter الافتراضي إنجليزي
/// وبيتزحم على حدود الحقل، فبنحطه سطر لوحده.
class ArabicCountedField extends StatefulWidget {
  const ArabicCountedField({
    super.key,
    required this.maxLength,
    this.controller,
    this.initialValue,
    this.autofocus = false,
    this.maxLines = 1,
    this.labelText,
    this.hintText,
    this.prefixText,
    this.textDirection,
    this.validator,
    this.onChanged,
    this.enableSuggestions = true,
    this.keyboardType,
    this.inputFormatters,
  });

  final int maxLength;
  final TextEditingController? controller;
  final String? initialValue;
  final bool autofocus;
  final int maxLines;
  final String? labelText;
  final String? hintText;
  final String? prefixText;
  final TextDirection? textDirection;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final bool enableSuggestions;
  final TextInputType? keyboardType;

  /// فلاتر الكتابة (مثلاً: اسم المستخدم حروف إنجليزي وأرقام و _ بس).
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<ArabicCountedField> createState() => _ArabicCountedFieldState();
}

class _ArabicCountedFieldState extends State<ArabicCountedField> {
  late final TextEditingController _controller = widget.controller ??
      TextEditingController(text: widget.initialValue ?? '');

  @override
  void initState() {
    super.initState();
    _controller.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_refresh);
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = _controller.text.length;
    return TextFormField(
      controller: _controller,
      autofocus: widget.autofocus,
      maxLength: widget.maxLength,
      maxLines: widget.maxLines,
      keyboardType: widget.keyboardType,
      textDirection: widget.textDirection,
      enableSuggestions: widget.enableSuggestions,
      autocorrect: widget.enableSuggestions,
      inputFormatters: widget.inputFormatters,
      validator: widget.validator,
      onChanged: widget.onChanged,
      buildCounter: (context,
              {required int currentLength,
              required bool isFocused,
              required int? maxLength}) =>
          null,
      decoration: settingsFieldDecoration(
        context,
        labelText: widget.labelText,
        hintText: widget.hintText,
        prefixText: widget.prefixText,
        // الصيغة زي واتساب: «١/٢٥» — العدّاد جنب الحد الأقصى على طول.
        helperText: '${Ar.number(count)}/${Ar.number(widget.maxLength)}',
      ),
    );
  }
}

/// بيفتح تلاشي بسيط تحت القايمة لما يبقى فيه محتوى مستخبي تحت،
/// عشان الكارت المقطوع ما يبانش كأنه آخر حاجة.
class SettingsScrollFade extends StatefulWidget {
  const SettingsScrollFade({super.key, required this.child});

  final Widget child;

  @override
  State<SettingsScrollFade> createState() => _SettingsScrollFadeState();
}

class _SettingsScrollFadeState extends State<SettingsScrollFade> {
  bool _show = false;

  bool _update(ScrollMetrics metrics) {
    final show = metrics.maxScrollExtent > 0 &&
        metrics.pixels < metrics.maxScrollExtent - 1;
    if (show == _show) return false;
    // جاي من الـlayout، فالتحديث بعد الفريم.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && show != _show) setState(() => _show = show);
    });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      children: <Widget>[
        NotificationListener<ScrollNotification>(
          onNotification: (notification) => _update(notification.metrics),
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) => _update(notification.metrics),
            child: widget.child,
          ),
        ),
        if (_show)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      background.withValues(alpha: 0),
                      background,
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// على سطح المكتب الشاشات بتفضل بعرض مقروء في النص بدل ما تتمدد.
class DesktopSettingsBody extends StatelessWidget {
  const DesktopSettingsBody({super.key, required this.child});

  /// سقف عرض عمود الإعدادات على الويب: توكن `Layout.maxWidthList` نفسه
  /// اللي القوايم بتستخدمه، بدل رقم مكتوب هنا — الشاشات كلها على نفس
  /// الشبكة (نموذج 460 / قايمة 720 / شيت 560).
  static const double maxWidth = Layout.maxWidthList;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(width: double.infinity, child: child),
        ),
      );
}

/// عنوان قسم في الإعدادات (زي واتساب): نص صغير فوق الكارت.
class SettingsSectionLabel extends StatelessWidget {
  const SettingsSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: context.spacing.lg,
        end: context.spacing.lg,
        top: context.spacing.sm,
        bottom: context.spacing.sm,
      ),
      child: Text(
        text,
        style: context.typography.sectionHeader.copyWith(
          color: context.colors.textSecondary,
        ),
      ),
    );
  }
}

/// كارت قسم: صفوف فوق بعض بخطوط فاصلة، بزوايا الثيم.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    final border = context.colors.border;
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            // الفاصل بين صفوف الإعدادات 0.5dp مش 1dp — style `0x7f1503eb`
            // (`layout_width=match_parent`, `layout_height=0.5dp`, ٨٦ layout).
            height: Sizes.hairlineDivider,
            // 66 = 64 + 2 بالتوكنز (حافة الأيقونة 36 + الحشو 16 + فجوة 14).
            indent: Space.u64 + Space.u2,
            endIndent: Space.u16,
            thickness: Sizes.hairlineDivider,
            color: border,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(horizontal: context.spacing.lg),
      // المواصفة: كارت r16 بحد border وظل card.
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.r16),
          boxShadow: context.shadows.card,
        ),
        child: Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: context.colors.card,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.r16),
              side: BorderSide(color: border)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: rows),
        ),
      ),
    );
  }
}

/// صف إعدادات: أيقونة + عنوان + وصف اختياري + آخر (سهم أو قيمة).
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.privacyValue = false,
    this.trailing,
    this.onTap,
    this.iconColor,
    this.titleColor,
    this.titleStyle,
    this.showChevron = true,
    this.compact = false,
    this.subtitleMaxLines = 2,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// القيمة اللي بتتعرض قبل السهم (زي "الكل" أو "١٢ م.ب").
  final String? value;
  final bool privacyValue;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? titleColor;

  /// نمط عنوان مختلف لصف معيّن (زي «تسجيل الخروج»: button 15 w600 بلون الخطر).
  final TextStyle? titleStyle;
  final bool showChevron;
  final bool compact;

  /// عدد سطور الشرح قبل القص. الافتراضي سطرين؛ الصفوف اللي شرحها ممكن
  /// يطول (زي النبذة) بترفع الرقم بدل ما النص يتقص من غير ما يبان.
  final int subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      // صف الإعدادات مش أقل من 64، والشرح بياخد سطرين قبل القص.
      minTileHeight: Space.u64,
      visualDensity: compact ? const VisualDensity(vertical: -2) : null,
      // حشو الصف المكافئ لواتساب (24 أفقي / 16 رأسي) جوه الكارت.
      contentPadding: const EdgeInsetsDirectional.symmetric(
        horizontal: SettingsType.rowHorizontalPadding,
      ),
      minVerticalPadding: SettingsType.rowVerticalPadding,
      // المواصفة: الأيقونة iconMd جوه شارة 36 بحواف r10 وخلفية
      // selectedRowBg، ولون primary (أو danger في الخروج).
      leading: Container(
        width: Sizes.avatarChatHeader,
        height: Sizes.avatarChatHeader,
        decoration: BoxDecoration(
          color: iconColor == null
              ? context.colors.selectedRowBg
              : iconColor!.withValues(alpha: Opacities.a12),
          borderRadius: BorderRadius.circular(Radii.r10),
        ),
        child: Icon(
          icon,
          // أيقونة الصف 24dp زي أغلب أيقونات شاشة الإعدادات في `icons.md`،
          // ولونها لون الشرح: الصفوف بتحط
          // `app:0x7f040738="?0x7f0409c2"` (١١ صف من ٢٠) — مش لون الأكسنت.
          size: Sizes.iconLg,
          color: iconColor ?? context.colors.textSecondary,
        ),
      ),
      title: Text(
        title,
        style: (titleStyle ??
                context.typography.listTitle.copyWith(
                  // 16sp — `0x7f071381` عبر ستايل الصف `0x7f150401`.
                  fontSize: SettingsType.rowTitleSize,
                ))
            .copyWith(color: titleColor),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!,
              // الشرح 14sp (`0x7f071387` عبر `0x7f150400`) + 3dp
              // lineSpacingExtra = سطر 17dp على خط 14sp.
              style: context.typography.subtitle.copyWith(
                color: context.colors.textSecondary,
                height: (SettingsType.rowSubtitleSize +
                        SettingsType.rowSubtitleLineSpacing) /
                    SettingsType.rowSubtitleSize,
                leadingDistribution: TextLeadingDistribution.even,
              ),
              maxLines: subtitleMaxLines,
              overflow: TextOverflow.ellipsis),
      trailing: trailing ??
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (value != null)
                Flexible(
                  child: Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall?.copyWith(
                      fontSize: privacyValue ? 14 : null,
                      color: privacyValue
                          ? (settingsDark(context)
                              ? const Color(
                                  0xFF9EAAB1) // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
                              : const Color(
                                  0xFF54656F)) // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
                          // قيمة إعداد نص معلوماتي (زي «العربية»)، مش عنصر
                          // معطّل، فبتاخد textSecondary.
                          : context.colors.textSecondary,
                    ),
                  ),
                ),
              if (showChevron) ...<Widget>[
                SizedBox(width: context.spacing.xs),
                // chevron_left بيتقلب في RTL لو سبناه على اتجاه الشاشة،
                // فبنثبّته ltr عشان يشاور للقدام (شمال في واجهة عربية).
                Icon(Icons.chevron_left,
                    textDirection: TextDirection.ltr,
                    size: Sizes.iconMd,
                    color: context.colors.textDisabled),
              ],
            ],
          ),
    );
  }
}

/// صف بمفتاح تشغيل/إيقاف.
class SettingsSwitchTile extends StatelessWidget {
  const SettingsSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.receiptStyle = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool receiptStyle;

  @override
  Widget build(BuildContext context) {
    if (receiptStyle) {
      final dark = settingsDark(context);
      // ألوان الإجراء (ثمب السويتش) مقصودة ومش من الباليت، فكل واحدة
      // معلّمة على سطرها — التعليق لازم يفضل على نفس سطر اللون.
      const thumbOnDark = Color(0xFF0B141A); // design-lint: ok (ثمب مقصود)
      const thumbOffDark = Color(0xFF8696A0); // design-lint: ok (ثمب مقصود)
      const trackOnDark = Color(0xFF00A884); // design-lint: ok (ثمب مقصود)
      const trackOnLight = Color(0xFF008069); // design-lint: ok (ثمب مقصود)
      const trackOffDark = Color(0xFF2F3B43); // design-lint: ok (ثمب مقصود)
      const trackOffLight = Color(0xFFD1D7DB); // design-lint: ok (ثمب مقصود)
      final thumbOn =
          dark ? thumbOnDark : Colors.white; // design-lint: ok (ثمب)
      final thumbOff =
          dark ? thumbOffDark : Colors.white; // design-lint: ok (ثمب)
      final trackOn = dark ? trackOnDark : trackOnLight;
      final trackOff = dark ? trackOffDark : trackOffLight;
      return MergeSemantics(
          child: ListTile(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        contentPadding:
            const EdgeInsetsDirectional.only(start: Space.u16, end: Space.u12),
        leading: Icon(icon, size: 22, color: context.colors.textSecondary),
        title: Text(title, style: context.texts.bodyLarge),
        subtitle: subtitle == null
            ? null
            : Text(subtitle!, style: context.texts.bodySmall),
        trailing: Transform.scale(
            scale: .85,
            transformHitTests: false,
            child: Switch(
              value: value,
              onChanged: onChanged,
              thumbColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected) ? thumbOn : thumbOff),
              trackColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected) ? trackOn : trackOff),
              trackOutlineWidth: const WidgetStatePropertyAll(0.0),
            )),
      ));
    }
    // الصف الموحّد: مربع أيقونة 36×36، وسويتش ذهبي (thumb accentGold،
    // track accentGoldSubtle بحد accentGoldBorder، والمطفي textDisabled).
    return MergeSemantics(
      child: ListTile(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        // نفس أرقام الصف العادي: 24/16 حشو، أيقونة 24 بلون الشرح،
        // عنوان 16sp، شرح 14sp + 3dp.
        minTileHeight: Space.u64,
        minVerticalPadding: SettingsType.rowVerticalPadding,
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: SettingsType.rowHorizontalPadding,
        ),
        leading: Container(
          width: Sizes.avatarChatHeader,
          height: Sizes.avatarChatHeader,
          decoration: BoxDecoration(
            color: context.colors.selectedRowBg,
            borderRadius: BorderRadius.circular(Radii.r10),
          ),
          child: Icon(icon, size: Sizes.iconLg, color: context.colors.textSecondary),
        ),
        title: Text(
          title,
          style: context.typography.listTitle
              .copyWith(fontSize: SettingsType.rowTitleSize),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style: context.typography.subtitle.copyWith(
                  color: context.colors.textSecondary,
                  height: (SettingsType.rowSubtitleSize +
                          SettingsType.rowSubtitleLineSpacing) /
                      SettingsType.rowSubtitleSize,
                  leadingDistribution: TextLeadingDistribution.even,
                ),
              ),
        trailing: Switch(
          value: value,
          onChanged: onChanged,
          thumbColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? context.colors.accentGold
                : context.colors.textDisabled,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? context.colors.accentGoldSubtle
                : context.colors.card,
          ),
          trackOutlineColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? context.colors.accentGoldBorder
                : context.colors.border,
          ),
        ),
      ),
    );
  }
}

/// صف اختيار واحد من كام اختيار (زي المظهر أو حجم الخط).
class SettingsRadioTile<T> extends StatelessWidget {
  const SettingsRadioTile({
    super.key,
    required this.value,
    required this.groupValue,
    required this.title,
    required this.onSelected,
    this.subtitle,
    this.enabled = true,
  });

  final T value;
  final T groupValue;
  final String title;
  final String? subtitle;
  final ValueChanged<T> onSelected;

  /// خيار ظاهر بس مش قابل للاختيار (زي وضع فاتح لسه مش جاهز): الصف بيفضل
  /// بنفس شكله، والضغط عليه مبيعملش حاجة.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final selected = value == groupValue;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: ListTile(
        onTap: enabled ? () => onSelected(value) : null,
        enabled: enabled,
        // راديو: نفس حشو الصف العادي (24/16)، والمحدد بلون accentGold.
        minTileHeight: Sizes.touchTargetMin,
        minVerticalPadding: SettingsType.rowVerticalPadding,
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: SettingsType.rowHorizontalPadding,
        ),
        title: Text(
          title,
          style: context.typography.listTitle.copyWith(
            fontSize: SettingsType.rowTitleSize,
            color: selected ? context.colors.accentGold : null,
            fontWeight: selected ? FontWeight.w600 : null,
          ),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style: context.typography.subtitle.copyWith(
                  color: context.colors.textSecondary,
                  height: (SettingsType.rowSubtitleSize +
                          SettingsType.rowSubtitleLineSpacing) /
                      SettingsType.rowSubtitleSize,
                  leadingDistribution: TextLeadingDistribution.even,
                ),
              ),
        // الدايرة جنب الليبل (leading) مش على الطرف التاني: كانت بتطلع
        // منفصلة عن صفها بمسافة كبيرة في الشاشات العريضة.
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          size: Sizes.iconLg,
          color:
              selected ? context.colors.accentGold : context.colors.textDisabled,
        ),
      ),
    );
  }
}

/// ورقة اختيار مين يشوف حاجة (الكل / أصحابي / محدش).
Future<void> showScopeSheet({
  required BuildContext context,
  required String title,
  required String subtitle,
  required Object current,
  required List<Object> options,
  required String Function(Object) labelOf,
  required String Function(Object) descriptionOf,
  required Future<void> Function(Object) onPicked,
}) {
  return showAppSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: context.colors.surface,
    scrollBody: false,
    builder: (sheetContext) => SafeArea(
      // الشيت بيسكرول: الخيارات بتيجي بأوصاف، ومقاس الخط في التطبيق ممكن
      // يوصل 2.0 — من غير سكرول آخر خيار بيتقص.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                sheetContext.spacing.xl,
                0,
                sheetContext.spacing.xl,
                sheetContext.spacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: sheetContext.texts.titleMedium),
                  SizedBox(height: sheetContext.spacing.xs),
                  Text(subtitle, style: sheetContext.texts.bodySmall),
                ],
              ),
            ),
            for (final option in options)
              Semantics(
                selected: option == current,
                inMutuallyExclusiveGroup: true,
                child: ListTile(
                  onTap: () async {
                    // الحفظ الأول وبعدين نقفل الشيت: القفل قبل النداء كان
                    // بيخلي فشل الحفظ يبان في الشاشة اللي ورا الشيت،
                    // والمستخدم مش شايف إن اختياره محصلش.
                    await onPicked(option);
                    if (sheetContext.mounted) {
                      Navigator.of(sheetContext).pop();
                    }
                  },
                  title:
                      Text(labelOf(option), style: sheetContext.texts.bodyLarge),
                  subtitle: Text(
                    descriptionOf(option),
                    style: sheetContext.texts.bodySmall,
                  ),
                  trailing: option == current
                      ? Icon(Icons.check,
                          size: 20, color: sheetContext.colors.primary)
                      : null,
                ),
              ),
            // «تم» صريح: الشيت كان بيتقفل بالاختيار بس، واللي عايز يخرج من
            // غير ما يغيّر حاجة كان بيدوّر على زرار ومش بيجيبه.
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                sheetContext.spacing.xl,
                sheetContext.spacing.sm,
                sheetContext.spacing.xl,
                0,
              ),
              child: SizedBox(
                width: double.infinity,
                // نفس ستايل الزرار الأساسي (Pressable + ذهبي) زي باقي الشيتات،
                // بدل FilledButton تيل افتراضي ملزوق في الحد.
                child: settingsPrimaryButton(
                  sheetContext,
                  label: 'تم',
                  onPressed: () => Navigator.of(sheetContext).pop(),
                ),
              ),
            ),
            SizedBox(height: sheetContext.spacing.md),
          ],
        ),
      ),
    ),
  );
}
