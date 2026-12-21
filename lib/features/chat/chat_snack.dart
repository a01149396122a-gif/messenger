import 'package:flutter/material.dart';
import '../../theme/design_tokens.dart';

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
      duration: const Duration(seconds: 6), // design-lint: ok (مؤقت أو مهلة، مش حركة)
      margin: EdgeInsets.fromLTRB(Space.u12, Space.u0, Space.u12, bottomInset + Space.u8),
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
