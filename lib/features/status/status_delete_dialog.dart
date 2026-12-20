import 'package:flutter/material.dart';

import 'status_tokens.dart';
import '../../theme/app_theme.dart';

/// تأكيد حذف حالة واحدة.
///
/// زر «إلغاء» محايد تمامًا (مفيش أي أخضر)، وزر «حذف» أحمر واضح — الحذف
/// فعل خطر ومش المفروض يبان زي أي زر عادي.
Future<bool?> showStatusDeleteDialog(BuildContext context) {
  final t = statusTokensOf(context);
  return showDialog<bool>(
    context: context,
    barrierColor: context.colors.mediaScrimStrong,
    builder: (context) {
      return Dialog(
        backgroundColor: t.surfaceDialog,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: t.dangerTintBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    size: 24,
                    color: t.dangerAccent,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'حذف الحالة؟',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.typography.dialogTitle.fontSize,
                    fontWeight: FontWeight.w700,
                    color: t.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'ستُحذف الحالة نهائياً من عندك ومن عند من شاهدوها، '
                  'ولا يمكن التراجع عن ذلك.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.typography.button.fontSize,
                    height: 1.5,
                    color: t.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: t.textPrimary,
                            side: BorderSide(color: t.ringSeen, width: 1.5),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: Text(
                            'إلغاء',
                            style: TextStyle(
                              fontSize: context.typography.body.fontSize,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          style: FilledButton.styleFrom(
                            backgroundColor: t.dangerFill,
                            foregroundColor: t.onDangerFill,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: Text(
                            'حذف',
                            style: TextStyle(
                              fontSize: context.typography.body.fontSize,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
