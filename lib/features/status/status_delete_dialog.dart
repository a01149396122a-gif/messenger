import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/app_motion.dart';

import '../../theme/app_theme.dart';
import '../../theme/status_tokens.dart';
import '../../theme/design_tokens.dart';

/// تأكيد حذف حالة واحدة.
///
/// زر «إلغاء» محايد تمامًا (مفيش أي أخضر)، وزر «حذف» أحمر واضح — الحذف
/// فعل خطر ومش المفروض يبان زي أي زر عادي.
Future<bool?> showStatusDeleteDialog(BuildContext context) {
  final t = statusTokensOf(context);
  return showAppDialog<bool>(
    context: context,
    barrierColor: statusInk99000000,
    builder: (context) {
      return Dialog(
        backgroundColor: t.surfaceDialog,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.radii.xl),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Padding(
            padding: const EdgeInsets.all(Space.u24),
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
                const SizedBox(height: Space.u16),
                Text(
                  'حذف الحالة؟',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: statusFont18,
                    fontWeight: FontWeight.w700,
                    color: t.textPrimary,
                  ),
                ),
                const SizedBox(height: Space.u8),
                Text(
                  'الحالة هتتحذف نهائي من عندك ومن عند اللي شاهدوها، '
                  'ومش هينفع ترجع تاني.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: statusFont14,
                    height: 1.5,
                    color: t.textSecondary,
                  ),
                ),
                const SizedBox(height: Space.u24),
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
                              borderRadius: BorderRadius.circular(context.radii.xl),
                            ),
                          ),
                          child: const Text(
                            'إلغاء',
                            style: TextStyle(
                              fontSize: statusFont15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.u12),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: () {
                            HapticFeedback.heavyImpact();
                            Navigator.of(context).pop(true);
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: t.dangerFill,
                            foregroundColor: t.onDangerFill,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(context.radii.xl),
                            ),
                          ),
                          child: const Text(
                            'حذف',
                            style: TextStyle(
                              fontSize: statusFont15,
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
