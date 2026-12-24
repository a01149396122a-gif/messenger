import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// درجة الشدة في رسالة الحالة: بتغيّر لون الشريط الجانبي بس.
enum ChatSnackSeverity { info, success, danger, warning }

/// رسالة قصيرة فوق الكومبوزر.
///
/// قبل كده كانت SnackBar عادية (fixed) في القاع: على 360 كانت بتغطي
/// شريط الكتابة بالكامل — المايك والحقل مختفيين تحتها — وبتختفي في 4
/// ثواني من غير زرار. دلوقتي floating وبهامش سفلي بقدر ارتفاع
/// الكومبوزر + 8، وعمرها 6 ثواني، ومعاها زرار.
///
/// [severity] إضافة اختيارية: من غيرها الشكل القديم بالحرف (نص بس). لما
/// تتحدد، بيتحط شريط جانبي ٣px بلون النوع (نجاح/خطر/تحذير) زي باقي
/// رسائل الحالة في التطبيق.
void showChatSnack(
  BuildContext context,
  String message, {
  double bottomInset = 72,
  String actionLabel = 'فهمت',
  VoidCallback? onAction,
  ChatSnackSeverity severity = ChatSnackSeverity.info,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final colors = context.colors;
  final accent = switch (severity) {
    ChatSnackSeverity.info => colors.primary,
    ChatSnackSeverity.success => colors.success,
    ChatSnackSeverity.danger => colors.danger,
    ChatSnackSeverity.warning => colors.warning,
  };
  final body = severity == ChatSnackSeverity.info
      ? Text(message)
      : Row(
          children: <Widget>[
            Container(
              width: Space.u3,
              height: Space.u24,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(Radii.r2),
              ),
            ),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Text(message, style: context.typography.subtitle),
            ),
          ],
        );
  // رسالة جديدة بتحل محل القديمة بدل ما تتراكم فوقها في الطابور.
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: body,
      behavior: SnackBarBehavior.floating,
      // persist بيبقى true تلقائيًا لما فيه action، والرسالة بتفضل على
      // الشاشة للأبد — ده اللي كان بيحصل مع رسالة الميك.
      persist: false,
      duration: const Duration(seconds: 6), // design-lint: ok (مؤقت أو مهلة، مش حركة)
      margin: EdgeInsets.fromLTRB(Space.u12, Space.u0, Space.u12, bottomInset + Space.u8),
      action: SnackBarAction(
        label: actionLabel,
        textColor: colors.primary,
        onPressed: () {
          messenger.hideCurrentSnackBar();
          onAction?.call();
        },
      ),
    ),
  );
}
