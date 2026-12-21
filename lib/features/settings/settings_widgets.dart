import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../design/numerals.dart';
import '../../widgets/design/app_chevron.dart';
import '../../widgets/design/app_header.dart';
import '../../design/app_icons.dart';

bool settingsDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// لون الإجراء الهدّام: مقاس على خلفية الشاشة (8.25:1 داكن، 7.85:1 فاتح).
Color settingsDanger(BuildContext context) => settingsDark(context)
    ? const Color(0xFFFF8A94) // design-lint: ok — لون إجراء هدّام مقاس على خلفية الشاشة
    : const Color(0xFFA31515); // design-lint: ok — نفس اللون في الوضع الفاتح

/// صندوق أيقونة الصف: 24 مربع، والأيقونة 22 جوّه. الصندوق الثابت هو اللي
/// بيخلي كل الأيقونات على نفس المحور (قبل كده أيقونة عريضة وأيقونة رفيعة
/// كانوا بيدفعوا النص بمسافات مختلفة).
const double settingsIconBox = 24;

/// الفاصل بين صندوق الأيقونة ونص الصف. ثابت واحد بيتحط على كل ListTile في
/// الإعدادات، وعنوان القسم بيستخدمه هو كمان — كده العمود واحد بالبناء مش
/// بحساب ممكن يختلف مع أي تغيير في ListTile.
const double settingsTitleGap = 16;
const double settingsIconGlyph = 22;

/// مسافة بداية عمود النص في الإعدادات = حشوة الكارت + حشوة الصف + صندوق
/// الأيقونة + الفاصل. عنوان القسم وكل عناوين الصفوف بيستخدموها.
double settingsTextColumnInset(BuildContext context) =>
    context.spacing.lg + context.spacing.lg + settingsIconBox + settingsTitleGap;

/// زرار إجراء هدّام: لون ووزن مختلفين عن «إلغاء» عشان ميبقوش شبه بعض.
TextButton destructiveTextButton(
  BuildContext context, {
  required String label,
  VoidCallback? onPressed,
}) =>
    TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(foregroundColor: settingsDanger(context)),
      child: Text(label,
          style: const TextStyle(fontWeight: FontWeight.w700)),
    );

class SettingsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SettingsAppBar(this.title, {super.key, this.actions, this.back = true});
  final String title;
  final List<Widget>? actions;

  /// الشاشة الرئيسية مش بيتحط عليها سهم رجوع عقيم.
  final bool back;

  @override
  Size get preferredSize => const Size.fromHeight(AppHeader.height);

  /// هيدر التطبيق الواحد: الإعدادات مش بتمتلك نسخة خاصة، بتلبس AppHeader.
  @override
  Widget build(BuildContext context) => AppHeader(
        title: title,
        onBack: back ? () => Navigator.of(context).maybePop() : null,
        trailingWidgets: actions ?? const <Widget>[],
      );
}

/// الاسم قديم ومستخدم في كذا شاشة؛ الحساب نفسه في [Ar] بس.
String arabicDigits(int value) => Ar.number(value);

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
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            prefixText: widget.prefixText,
            helperText:
                '${arabicDigits(count)} من ${arabicDigits(widget.maxLength)} حرف',
            helperMaxLines: 1,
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
    final show =
        metrics.maxScrollExtent > 0 && metrics.pixels < metrics.maxScrollExtent - 1;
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
  static const double maxWidth = 640;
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
      // عنوان القسم بيقف على نفس عمود نص الصفوف: حشوة الكارت + حشوة الصف
      // + صندوق الأيقونة + الفاصل بين الأيقونة والنص. قبل كده كان على حرف
      // الكارت، فكان فيه عمودين نص في نفس الشاشة.
      padding: EdgeInsetsDirectional.only(
        start: settingsTextColumnInset(context),
        end: context.spacing.lg,
        top: context.spacing.lg,
        bottom: context.spacing.sm,
      ),
      child: Text(
        text,
        style: context.texts.labelMedium?.copyWith(
          color: context.colors.textDisabled,
          fontSize: 13, // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
          fontWeight: FontWeight.w600,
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
    final border = settingsDark(context)
        ? const Color(0xFF232D36) // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
        : const Color(0xFFE3E7EA); // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: 1,
            indent: 56,
            endIndent: 16,
            thickness: 0.5,
            color: border,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.spacing.lg),
      child: Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.r16),
            side: BorderSide(color: border)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: rows),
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
  final bool showChevron;
  final bool compact;

  /// عدد سطور الشرح قبل القص. الافتراضي سطرين؛ الصفوف اللي شرحها ممكن
  /// يطول (زي النبذة) بترفع الرقم بدل ما النص يتقص من غير ما يبان.
  final int subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    final color = iconColor ?? context.colors.textSecondary;
    return ListTile(
      onTap: onTap,
      horizontalTitleGap: settingsTitleGap,
      visualDensity: compact ? const VisualDensity(vertical: -2) : null,
      contentPadding: EdgeInsetsDirectional.only(
        start: context.spacing.lg,
        end: context.spacing.md,
      ),
      leading: SizedBox(
        width: settingsIconBox,
        height: settingsIconBox,
        child: Icon(icon, size: settingsIconGlyph, color: color),
      ),
      title: Text(
        title,
        style: context.texts.bodyLarge?.copyWith(color: titleColor),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!,
              style: context.texts.bodySmall,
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
                            ? const Color(0xFF9EAAB1) // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
                            : const Color(0xFF54656F)) // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
                        : context.colors.textDisabled,
                  ),
                ),
                ),
              if (showChevron) ...<Widget>[
                SizedBox(width: context.spacing.sm),
                // سهم واحد في التطبيق كله بوزن 1.75، مش أيقونة عيلة تانية.
                AppChevron(color: context.accents.metaRead),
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
      final thumbOn = dark ? const Color(0xFF0B141A) : Colors.white; // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
      final thumbOff = dark ? const Color(0xFF8696A0) : Colors.white; // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
      final trackOn = dark ? const Color(0xFF00A884) : const Color(0xFF008069); // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
      final trackOff = dark ? const Color(0xFF2F3B43) : const Color(0xFFD1D7DB); // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
      return MergeSemantics(
          child: ListTile(
        horizontalTitleGap: settingsTitleGap,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        contentPadding: const EdgeInsetsDirectional.only(
        start: Space.u16, end: Space.u12),
        leading: SizedBox(
          width: settingsIconBox,
          height: settingsIconBox,
          child: Icon(icon, size: settingsIconGlyph,
              color: context.colors.textSecondary),
        ),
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
    return SwitchListTile.adaptive(
      horizontalTitleGap: settingsTitleGap,
      contentPadding: EdgeInsetsDirectional.only(
        start: context.spacing.lg,
        end: context.spacing.md,
      ),
      secondary: SizedBox(
        width: settingsIconBox,
        height: settingsIconBox,
        child: Icon(icon, size: settingsIconGlyph,
            color: context.colors.textSecondary),
      ),
      title: Text(title, style: context.texts.bodyLarge),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: context.texts.bodySmall),
      value: value,
      activeThumbColor: context.colors.primary,
      onChanged: onChanged,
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
  });

  final T value;
  final T groupValue;
  final String title;
  final String? subtitle;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final selected = value == groupValue;
    return ListTile(
      onTap: () => onSelected(value),
      contentPadding: EdgeInsetsDirectional.only(
        start: context.spacing.lg,
        end: context.spacing.md,
      ),
      title: Text(
        title,
        style: context.texts.bodyLarge?.copyWith(
          color: selected ? context.colors.primary : null,
          fontWeight: selected ? FontWeight.w600 : null,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: context.texts.bodySmall),
      trailing: Icon(
        selected ? AppIcons.radioOn : AppIcons.radioOff,
        size: 20,
        color: selected ? context.colors.primary : context.colors.textDisabled,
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
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: context.colors.surface,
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
            ListTile(
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await onPicked(option);
              },
              title: Text(labelOf(option), style: sheetContext.texts.bodyLarge),
              subtitle: Text(
                descriptionOf(option),
                style: sheetContext.texts.bodySmall,
              ),
              trailing: option == current
                  ? Icon(AppIcons.check,
                      size: 20, color: sheetContext.colors.primary)
                  : null,
            ),
          SizedBox(height: sheetContext.spacing.md),
        ],
        ),
      ),
    ),
  );
}
