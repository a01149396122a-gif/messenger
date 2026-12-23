import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import '../theme/design_tokens.dart';

/// تحويل أي خطأ لرسالة عربية قصيرة — وممنوع إن إنجليزي خام يوصل للمستخدم.
///
/// الترتيب:
/// 1. [AppErrors.delegate] لو التطبيق ركّبه (AuthService.arabicError هو
///    اللي بيترجم أخطاء المصادقة؛ مستخدم في
///    lib/features/chats/starred_screen.dart:71 و:103).
/// 2. مطابقة نوع/نص الخطأ لحالة معروفة.
/// 3. رسالة عامة.
///
/// مفيش `dart:io` هنا: التطبيق بيتبني للويب كمان، فالتعرف على أخطاء
/// الشبكة من `toString()` مش من نوع SocketException.
abstract final class AppErrors {
  const AppErrors._();

  /// بتركّبه في bootstrap: `AppErrors.delegate = AuthService.arabicError;`
  static String Function(Object error)? delegate;

  /// رسالة عربية للمستخدم. عمرها ما بترجّع نص إنجليزي.
  static String humanize(Object error) {
    final custom = delegate?.call(error);
    if (custom != null && custom.trim().isNotEmpty) return custom;

    final raw = error.toString();
    final lower = raw.toLowerCase();

    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection closed') ||
        lower.contains('network is unreachable')) {
      return 'مفيش نت — هنعيد المحاولة أول ما الاتصال يرجع';
    }
    if (lower.contains('timeout') || lower.contains('timed out')) {
      return 'السيرفر اتأخر في الرد — جرّب تاني';
    }
    if (lower.contains('jwt') ||
        lower.contains('401') ||
        lower.contains('unauthorized') ||
        lower.contains('session')) {
      return 'الجلسة انتهت — سجّل الدخول تاني';
    }
    if (lower.contains('403') || lower.contains('permission') ||
        lower.contains('policy')) {
      return 'مالكش صلاحية للخطوة دي';
    }
    if (lower.contains('404') || lower.contains('not found')) {
      return 'الحاجة دي مش موجودة — يمكن اتمسحت';
    }
    if (lower.contains('429') || lower.contains('rate limit')) {
      return 'محاولات كتير ورا بعض — استنى شوية وجرّب';
    }
    if (lower.contains('duplicate') || lower.contains('already exists')) {
      return 'الحاجة دي موجودة بالفعل';
    }
    if (lower.contains('storage') || lower.contains('quota')) {
      return 'المساحة خلصت — فاضي حاجة وجرّب';
    }
    return 'حصلت مشكلة — جرّب تاني';
  }

  /// رسالة قصيرة في توست، بلون الخطأ وبأيقونة واحدة. بترجّع الرسالة
  /// النهائية عشان الاختبارات تقدر تتأكد إنها عربية.
  static String showToast(BuildContext context, Object error, {IconData? icon}) {
    final message = humanize(error);
    _show(context, message, icon: icon ?? Icons.error_outline, isError: true);
    return message;
  }

  /// توست نجاح/تأكيد — نفس الشكل، لون العلامة.
  static String showMessage(BuildContext context, String message, {IconData? icon}) {
    _show(context, message, icon: icon ?? Icons.check_circle_outline);
    return message;
  }

  static void _show(
    BuildContext context,
    String message, {
    required IconData icon,
    bool isError = false,
  }) {
    final palette = context.p;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: palette.elevated,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.radii.md),
          ),
          content: Row(
            children: <Widget>[
              Icon(
                icon,
                size: Sizes.iconSm,
                color: isError ? palette.danger : palette.accent,
              ),
              const SizedBox(width: Space.u8),
              Expanded(
                child: Text(
                  message,
                  style: context.typography.body
                      .copyWith(color: palette.textPrimary),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
