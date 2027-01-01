import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';
import './app_button.dart';
import './empty_state.dart';

/// الحالة الفاضية بشكلين، بنفس مفردات [EmptyState] الموجودة:
///
/// - الوضع الكامل بيروح لـ[EmptyState] نفسه (أيقونة في دايرة، عنوان،
///   شرح، وزرار) — مش نسخة تانية من نفس الشكل.
/// - الوضع المضغوط ([compact]) للحالات اللي جوّه قسم أو سطح سفلي: أيقونة
///   عريانة أصغر، سطرين، وزرار نصّي واحد، من غير دايرة ولا تمركز رأسي.
class RsEmptyState extends StatelessWidget {
  const RsEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
    this.isError = false,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!compact) {
      return EmptyState(
        icon: icon,
        title: title,
        description: description,
        actionLabel: actionLabel,
        onAction: onAction,
        isError: isError,
      );
    }

    final palette = context.p;
    final accent = isError ? palette.danger : palette.accent;

    return Padding(
      padding: const EdgeInsets.all(Space.u24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: Sizes.iconLg, color: accent),
          const SizedBox(height: Space.u12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.typography.listTitle
                .copyWith(color: palette.textPrimary),
          ),
          const SizedBox(height: Space.u4),
          Text(
            description,
            textAlign: TextAlign.center,
            style:
                context.typography.subtitle.copyWith(color: palette.textSecondary),
          ),
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(height: Space.u12),
            AppButton(label: actionLabel!, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}
