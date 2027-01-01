import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';
import './app_button.dart';

/// الحالة الفاضية: أيقونة كبيرة، سطرين شرح، وزرار واحد للخطوة اللي بعدها.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// نسخة الخطأ: نفس الشكل بلون الخطأ بدل لون العلامة.
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;
    final accent = isError ? tokens.danger : tokens.primary;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.u24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: Sizes.avatarLg + Space.u16,
              height: Sizes.avatarLg + Space.u16,
              decoration: BoxDecoration(
                color: tokens.card,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: Sizes.iconXxl, color: accent),
            ),
            const SizedBox(height: Space.u16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: typography.pageTitle.copyWith(color: tokens.textPrimary),
            ),
            const SizedBox(height: Space.u8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Space.u140 + Space.u140),
              child: Text(
                description,
                textAlign: TextAlign.center,
                style: typography.subtitle.copyWith(color: tokens.textSecondary),
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: Space.u24),
              AppButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}
