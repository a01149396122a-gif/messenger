import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import './app_filled_button.dart';

/// حالة فاضية موحّدة: دايرة بلون العلامة + أيقونة + عنوان + شرح + زرار اختياري.
///
/// الحالة الفاضية في التطبيق كانت نص رمادي في نص الشاشة، فبتفضل أسئلة معلّقة
/// عند المستخدم: الشاشة معلّقة؟ المحتوى لسه بيحمّل؟ عشان كده كل شاشة فاضية
/// بتقول إيه اللي بيحصل وإيه الخطوة اللي بعدها.
///
/// الشكل من جدول ٨: أيقونة [Sizes.touchTargetMin]، عنوان `chatTitle`، وصف
/// `subtitle`، وزر إعادة ذهبي بارتفاع لمس كامل. نسخة الخطأ نفس الشكل بلون
/// الخطر وأيقونة `error_outline_rounded`.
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
    final colors = context.colors;
    final typography = context.typography;
    final accent = isError ? colors.danger : colors.primary;
    final circle = isError ? colors.danger.withValues(alpha: Opacities.a16) : colors.selectedRowBg;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.u24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: Space.u88,
              height: Space.u88,
              decoration: BoxDecoration(color: circle, shape: BoxShape.circle),
              child: Icon(
                isError ? Icons.error_outline_rounded : icon,
                size: Sizes.touchTargetMin,
                color: accent,
              ),
            ),
            const SizedBox(height: Space.u16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: typography.chatTitle.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: Space.u8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Layout.maxWidthForm),
              child: Text(
                description,
                textAlign: TextAlign.center,
                style: typography.subtitle.copyWith(color: colors.textSecondary),
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: Space.u24),
              AppFilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
                  backgroundColor: colors.accentGold,
                  foregroundColor: colors.onAccentGold,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Radii.r12),
                  ),
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
