import 'package:flutter/material.dart';

import '../../data/app_update.dart';
import '../../data/update_notice.dart';
import '../../theme/app_theme.dart';
import '../../design/app_icons.dart';

/// شريط هادي أعلى قايمة المحادثات: «نسخة جديدة جاهزة».
///
/// مش نافذة ومش إزعاج: سطر واحد، زرار تحديث، وزرار «بعدين» بيخفيه.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({
    super.key,
    required this.onOpen,
    required this.onDismiss,
  });

  final void Function(AppUpdate update) onOpen;
  final void Function(AppUpdate update) onDismiss;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppUpdate?>(
      valueListenable: UpdateNotice.available,
      builder: (context, update, _) {
        if (update == null) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            context.spacing.md,
            context.spacing.xs,
            context.spacing.md,
            0,
          ),
          child: Material(
            color: context.colors.card,
            borderRadius: BorderRadius.circular(context.radii.md),
            child: InkWell(
              borderRadius: BorderRadius.circular(context.radii.md),
              onTap: () => onOpen(update),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: context.spacing.md,
                  vertical: context.spacing.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(AppIcons.update,
                        size: 20, color: context.colors.primary),
                    SizedBox(width: context.spacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('فيه نسخة أحدث',
                              style: context.texts.bodyMedium),
                          Text(
                            update.version.isEmpty
                                ? 'اضغط للتحديث'
                                : 'نسخة ${update.version} جاهزة',
                            style: context.texts.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => onOpen(update),
                      child: const Text('تحديث'),
                    ),
                    IconButton(
                      tooltip: 'بعدين',
                      onPressed: () => onDismiss(update),
                      icon: const Icon(AppIcons.close, size: 18),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
