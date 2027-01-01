import 'dart:async';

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
class AppEmptyState extends StatefulWidget {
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

  /// **لو رجّع Future، الزرار بيتقفل ويبان «بيجرّب…» لحد ما يخلص.**
  /// النوع `VoidCallback` مش `Future<void> Function()` عن قصد: كل مواضع
  /// الاستخدام القديمة بتفضل زي ما هي، و`Future<void> Function()` مسموح
  /// يتساب هنا (الـreturn type `void` بيقبل أي حاجة)، فبنعرف وقت التنفيذ
  /// إن النداء async وبنستنى.
  ///
  /// قبل كده الضغط كان بيبدأ النداء وخلاص: مفيش مؤشر ومفيش قفل، فالمستخدم
  /// يدوس ١٠ مرات ويحسب الزرار ميت — وده اللي الفحص شافه في شاشة الخصوصية
  /// (ضغطتين = صفر نداءات).
  final VoidCallback? onAction;

  /// نسخة الخطأ: نفس الشكل بلون الخطأ بدل لون العلامة.
  final bool isError;

  @override
  State<AppEmptyState> createState() => _AppEmptyStateState();
}

class _AppEmptyStateState extends State<AppEmptyState> {
  bool _busy = false;

  Future<void> _run() async {
    final VoidCallback? action = widget.onAction;
    if (action == null || _busy) return;
    setState(() => _busy = true);
    try {
      // النداء بيتم من خلال `Function` عشان نقدر نشوف قيمته الراجعة: لو
      // رجّع Future بنستناه (والزرار بيفضل مقفول)، ولو رجّع void بنفكّ
      // القفل على طول زي الأول.
      final Object? result = (action as Function)();
      if (result is Future<void>) await result;
    } catch (error) {
      // النداء نفسه بيرمي فشل (شبكة/صلاحية): الزرار بيرجع حالته، والسبب
      // بيتطبع. من غير الـcatch ده الخطأ بيطلع كـunhandled async error.
      debugPrint('[retry] action failed: $error');
    } finally {
      // لو الشاشة اتقفلت أو الصفحة اتغيّرت، الحالة بتتمسح مع الويدجت.
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final IconData icon = widget.icon;
    final String title = widget.title;
    final String description = widget.description;
    final String? actionLabel = widget.actionLabel;
    final bool isError = widget.isError;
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
            if (actionLabel != null && widget.onAction != null) ...<Widget>[
              const SizedBox(height: Space.u24),
              // النص بيتغيّر بدل مؤشر التحميل: `loading` بيحط سبينر مكان
              // المحتوى، وساعتها «بيجرّب…» مش بيبان خالص. المطلوب: الزرار
              // يتقفل **و** يقول «بيجرّب…».
              AppFilledButton(
                onPressed: _busy ? null : () => unawaited(_run()),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
                  backgroundColor: colors.accentGold,
                  foregroundColor: colors.onAccentGold,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Radii.r12),
                  ),
                ),
                child: Text(_busy ? 'بيجرّب…' : actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
