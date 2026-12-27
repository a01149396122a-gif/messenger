import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import './app_filled_button.dart';

/// حالة واحدة بس في أي لحظة: **خطأ** أو **تحميل** أو **فاضي** أو **بيانات**.
///
/// المشكلة اللي بتحلها: ٣٦ موضع في التطبيق بيعرضوا «مفيش نتايج» كفرع
/// مستقل جنب سبينر التحميل وجنب رسالة الخطأ — في نفس الـColumn. النتيجة
/// إن المستخدم بيقرا «مفيش رسالة فيها «كذا»» وهو لسه بيدوّر، أو بيشوف
/// «مفيش نتايج» تحت رسالة خطأ. ده مش عيب شكل، ده معلومة غلط عن بياناته.
///
/// الترتيب هنا **قاعدة مش اختيار**: الخطأ بيغلب كل حاجة (لو فشلنا مش
/// معروف إذا كان فاضي)، وبعده التحميل (لسه مش عارفين)، وبعده الفاضي،
/// وأخيرًا البيانات.
class AsyncView extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.loading,
    required this.child,
    this.errorMessage,
    this.onRetry,
    this.isEmpty = false,
    this.empty,
    this.loadingBuilder,
  });

  final bool loading;

  /// رسالة الفشل الجاهزة للعرض (من [AppFailure.message] عادةً). وجودها
  /// معناها «فشلنا»، وبتغلب أي حالة تانية.
  final String? errorMessage;

  /// «جرّب تاني» — بيظهر بس لو الفشل مش سببه إن المستخدم أوفلاين ومفيش
  /// أمل قبل ما الشبكة ترجع.
  final VoidCallback? onRetry;

  final bool isEmpty;

  /// حالة «مفيش حاجة» — لو مش موجودة، مفيش حاجة بتتعرض.
  final Widget? empty;

  /// هيكل التحميل (skeleton). الافتراضي سبينر في النص.
  final Widget? loadingBuilder;

  /// المحتوى لما فيه بيانات.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (errorMessage != null) return _error(context, errorMessage!);
    if (loading) {
      return loadingBuilder ??
          const Center(child: CircularProgressIndicator());
    }
    if (isEmpty) return empty ?? const SizedBox.shrink();
    return child;
  }

  Widget _error(BuildContext context, String message) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(context.spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.cloud_off_rounded,
              size: context.sizes.iconXxl,
              color: context.colors.textSecondary,
            ),
            SizedBox(height: context.spacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.typography.body.copyWith(
                color: context.colors.danger,
              ),
            ),
            if (onRetry != null) ...<Widget>[
              SizedBox(height: context.spacing.sm),
              AppFilledButton(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(Sizes.touchTargetMin),
                ),
                child: const Text('جرّب تاني'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
