import 'package:flutter/material.dart';

/// رسالة قصيرة فوق الكومبوزر.
///
/// قبل كده كانت SnackBar عادية (fixed) في القاع: على 360 كانت بتغطي
/// شريط الكتابة بالكامل — المايك والحقل مختفيين تحتها — وبتختفي في 4
/// ثواني من غير زرار. دلوقتي floating وبهامش سفلي بقدر ارتفاع
/// الكومبوزر + 8، وعمرها 6 ثواني، ومعاها زرار.
void showChatSnack(
  BuildContext context,
  String message, {
  double bottomInset = 72,
  String actionLabel = 'فهمت',
  VoidCallback? onAction,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      // persist بيبقى true تلقائيًا لما فيه action، والرسالة بتفضل على
      // الشاشة للأبد — ده اللي كان بيحصل مع رسالة الميك.
      persist: false,
      duration: const Duration(seconds: 6), // design-lint: ok
      margin: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 8),
      action: SnackBarAction(
        label: actionLabel,
        onPressed: () {
          messenger.hideCurrentSnackBar();
          onAction?.call();
        },
      ),
    ),
  );
}
