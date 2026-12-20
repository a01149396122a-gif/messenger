import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// عنوان قسم في الإعدادات (زي واتساب): نص صغير فوق الكارت.
class SettingsSectionLabel extends StatelessWidget {
  const SettingsSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: context.tokens.spacing.lg,
        end: context.tokens.spacing.lg,
        top: context.tokens.spacing.lg,
        bottom: context.tokens.spacing.sm,
      ),
      child: Text(
        text,
        style: context.texts.labelMedium?.copyWith(
          color: context.tokens.textMuted,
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
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: 1,
            indent: 56,
            endIndent: context.tokens.spacing.lg,
            color: context.tokens.border,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.tokens.spacing.lg),
      child: Card(
        margin: EdgeInsets.zero,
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
    this.trailing,
    this.onTap,
    this.iconColor,
    this.titleColor,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// القيمة اللي بتتعرض قبل السهم (زي "الكل" أو "١٢ م.ب").
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? titleColor;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final color = iconColor ?? context.tokens.textSecondary;
    return ListTile(
      onTap: onTap,
      contentPadding: EdgeInsetsDirectional.only(
        start: context.tokens.spacing.lg,
        end: context.tokens.spacing.md,
      ),
      leading: Icon(icon, size: 22, color: color),
      title: Text(
        title,
        style: context.texts.bodyLarge?.copyWith(color: titleColor),
      ),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: context.texts.bodySmall),
      trailing: trailing ??
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (value != null)
                Text(
                  value!,
                  style: context.texts.bodySmall?.copyWith(
                    color: context.tokens.textMuted,
                  ),
                ),
              if (showChevron) ...<Widget>[
                SizedBox(width: context.tokens.spacing.xs),
                Icon(Icons.chevron_left,
                    size: 20, color: context.tokens.textMuted),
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
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsetsDirectional.only(
        start: context.tokens.spacing.lg,
        end: context.tokens.spacing.md,
      ),
      secondary: Icon(icon, size: 22, color: context.tokens.textSecondary),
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
        start: context.tokens.spacing.lg,
        end: context.tokens.spacing.md,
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
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        size: 20,
        color: selected ? context.colors.primary : context.tokens.textMuted,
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
    backgroundColor: context.tokens.surface,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              sheetContext.tokens.spacing.xl,
              0,
              sheetContext.tokens.spacing.xl,
              sheetContext.tokens.spacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: sheetContext.texts.titleMedium),
                SizedBox(height: sheetContext.tokens.spacing.xs),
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
                  ? Icon(Icons.check,
                      size: 20, color: sheetContext.colors.primary)
                  : null,
            ),
          SizedBox(height: sheetContext.tokens.spacing.md),
        ],
      ),
    ),
  );
}
