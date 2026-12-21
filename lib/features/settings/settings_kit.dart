import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// مقاسات قالب الإعدادات اللي مش في شبكة المسافات (36 مربع الأيقونة،
/// 56 أقل ارتفاع لصف الراديو، 66 مسافة بداية الفاصل، 64 أقل ارتفاع للصف).
const double _iconBox = 36;
const double _radioMinHeight = 56;
const double _dividerIndent = 66;
const double _tileMinHeight = 64;

/// قالب شاشات الإعدادات الفرعية (مواصفة ٥): عنوان قسم، كارت، صف، سويتش،
/// راديو، وهيكل تحميل.
///
/// ليه ملف جديد ومش `settings_widgets.dart`؟ لأن الشاشات دي بتستخدم بنية
/// الموجة الجديدة (مربع أيقونة 36×36، فواصل indent 66، سويتش ذهبي)، والملف
/// المشترك ملك شاشات تانية شغالة على نفس الوقت — فالتغيير فيه كان هيغيّر
/// شكل شاشات مش من شغلي.
class SettingsKitLabel extends StatelessWidget {
  const SettingsKitLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: Space.u16,
        end: Space.u16,
        top: Space.u16,
        bottom: Space.u8,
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

/// كارت قسم: صفوف بفواصل رفيعة، بحد وظل من التوكنز.
class SettingsKitCard extends StatelessWidget {
  const SettingsKitCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: Sizes.dividerThickness,
            thickness: Sizes.dividerThickness,
            indent: _dividerIndent,
            endIndent: Space.u16,
            color: context.colors.border,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: Space.u16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.r16),
          boxShadow: context.shadows.card,
        ),
        child: Material(
          color: context.colors.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.r16),
            side: BorderSide(
              color: context.colors.border,
              width: Sizes.borderWidth,
            ),
          ),
          child: Column(children: rows),
        ),
      ),
    );
  }
}

/// صف إعدادات: أيقونة في مربع، عنوان، وصف، وقيمة أو سهم في الآخر.
class SettingsKitTile extends StatelessWidget {
  const SettingsKitTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.titleColor,
    this.iconColor,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;
  final Color? titleColor;
  final Color? iconColor;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final subtitleText = subtitle;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: _tileMinHeight),
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: Space.u16,
          vertical: Space.u12,
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: _iconBox,
              height: _iconBox,
              decoration: BoxDecoration(
                color: c.selectedRowBg,
                borderRadius: BorderRadius.circular(Radii.r10),
              ),
              child: Icon(
                icon,
                size: Sizes.iconMd,
                color: iconColor ?? c.primary,
              ),
            ),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.typography.listTitle.copyWith(
                      color: titleColor ?? c.textPrimary,
                    ),
                  ),
                  if (subtitleText != null)
                    Text(
                      subtitleText,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.caption.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            if (value != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: Space.u8),
                child: Text(
                  value!,
                  style: context.typography.caption.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
            if (onTap != null && showChevron)
              // سهم «قدام» في صف بيتفتح: chevron_right بيتقلب مع الاتجاه،
              // فبيشاور شمال في واجهة عربية زي باقي صفوف الإعدادات.
              // Icon مفيهاش matchTextDirection في 3.50، فبنقلب الأيقونة
              // صريحة في RTL.
              Transform.flip(
                flipX: Directionality.of(context) == TextDirection.rtl,
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: Sizes.iconMd,
                  color: c.textDisabled,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// سويتش الإعدادات: ذهبي لما يبقى مفعّل، ورمادي لما يبقى مقفول.
class SettingsKitSwitch extends StatelessWidget {
  const SettingsKitSwitch({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final subtitleText = subtitle;
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Container(
          constraints: const BoxConstraints(minHeight: _tileMinHeight),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: Space.u16,
            vertical: Space.u12,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: _iconBox,
                height: _iconBox,
                decoration: BoxDecoration(
                  color: c.selectedRowBg,
                  borderRadius: BorderRadius.circular(Radii.r10),
                ),
                child: Icon(icon, size: Sizes.iconMd, color: c.primary),
              ),
              const SizedBox(width: Space.u12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.listTitle.copyWith(
                        color: c.textPrimary,
                      ),
                    ),
                    if (subtitleText != null)
                      Text(
                        subtitleText,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: context.typography.caption.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Space.u8),
              Switch(
                value: value,
                onChanged: onChanged,
                thumbColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? c.accentGold
                      : c.textDisabled,
                ),
                trackColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? c.accentGoldSubtle
                      : c.surface,
                ),
                trackOutlineColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? c.accentGoldBorder
                      : c.border,
                ),
                trackOutlineWidth: const WidgetStatePropertyAll(
                  Sizes.borderWidth,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// صف اختيار واحد من كام اختيار (شيت الاختيار).
class SettingsKitRadio<T> extends StatelessWidget {
  const SettingsKitRadio({
    super.key,
    required this.value,
    required this.groupValue,
    required this.title,
    this.subtitle,
    required this.onSelected,
  });

  final T value;
  final T groupValue;
  final String title;
  final String? subtitle;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final selected = value == groupValue;
    final subtitleText = subtitle;
    return InkWell(
      onTap: () => onSelected(value),
      child: Container(
        constraints: const BoxConstraints(minHeight: _radioMinHeight),
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: Space.u16,
          vertical: Space.u12,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: Sizes.iconMd,
              color: selected ? c.accentGold : c.textDisabled,
            ),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    title,
                    style: context.typography.listTitle.copyWith(
                      color: c.textPrimary,
                    ),
                  ),
                  if (subtitleText != null)
                    Text(
                      subtitleText,
                      style: context.typography.caption.copyWith(
                        color: c.textSecondary,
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

/// هيكل تحميل مكان صف: بلوك رمادي بنفس ارتفاع الصف.
class SettingsKitSkeleton extends StatelessWidget {
  const SettingsKitSkeleton({super.key, this.height = _tileMinHeight});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: Space.u16,
        vertical: Space.u8,
      ),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: context.colors.skeletonBase,
          borderRadius: BorderRadius.circular(Radii.r8),
        ),
      ),
    );
  }
}
