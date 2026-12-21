import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

/// شريط ثابت فوق المحادثات لما الحساب لسه ما فعّلش كود الدعوة.
///
/// «بعدين» في شاشة الكود بتقفل الشاشة الكاملة، بس معناها إن الحساب لسه
/// مش مسموح: البحث عن مستخدم بيرجع صفر نتايج، وبدء محادثة أو مجموعة
/// بيفشل. الشريط ده بيقول الحقيقة دي في وش المستخدم بدل ما يفضل يدوّر
/// ويطلع له «مفيش حد بالاسم ده» وهو مش عارف السبب.
class InviteLockBanner extends StatelessWidget {
  const InviteLockBanner({super.key, required this.onActivate});

  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.accentGoldSubtle,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            Space.u16,
            Space.u8,
            Space.u16,
            Space.u8,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.lock_outline_rounded,
                size: Sizes.iconSm,
                color: context.colors.accentGold,
              ),
              SizedBox(width: context.spacing.sm),
              Expanded(
                child: Text(
                  'لحد ما تفعّل كود الدعوة، مش هتقدر تبدأ محادثة أو تعمل مجموعة.',
                  style: context.texts.bodySmall?.copyWith(
                    color: context.colors.textPrimary,
                  ),
                ),
              ),
              SizedBox(width: context.spacing.sm),
              // الزرار جوه هامش الشاشة: حشو أفقي داخلي ضيق + مساحة لمس
              // كاملة 48 من غير ما النص يخرج بره الحد على ٣٦٠.
              TextButton(
                onPressed: onActivate,
                style: TextButton.styleFrom(
                  minimumSize: const Size(
                    Sizes.touchTargetMin,
                    Sizes.touchTargetMin,
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: context.spacing.sm,
                  ),
                  foregroundColor: context.colors.accentGold,
                ),
                child: const Text('تفعيل'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
