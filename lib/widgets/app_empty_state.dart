import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// حالة فاضية موحّدة: دايرة بلون العلامة + أيقونة + عنوان + شرح + زرار اختياري.
///
/// الحالة الفاضية في التطبيق كانت نص رمادي في نص الشاشة، فبتفضل أسئلة معلّقة
/// عند المستخدم: الشاشة معلّقة؟ المحتوى لسه بيحمّل؟ عشان كده كل شاشة فاضية
/// بتقول إيه اللي بيحصل وإيه الخطوة اللي بعدها.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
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
    final texts = context.texts;
    final scheme = context.colors;
    final accent = isError ? scheme.danger : scheme.primary;
    final circle = isError
        ? scheme.danger.withValues(alpha: 0.16)
        : scheme.primary.withValues(alpha: 0.14);

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(context.spacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(color: circle, shape: BoxShape.circle),
              child: Icon(icon, size: 36, color: accent),
            ),
            SizedBox(height: context.spacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: texts.titleLarge,
            ),
            SizedBox(height: context.spacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Text(
                description,
                textAlign: TextAlign.center,
                style: texts.bodyMedium
                    ?.copyWith(color: context.colors.textSecondary),
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              SizedBox(height: context.spacing.xl),
              FilledButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
