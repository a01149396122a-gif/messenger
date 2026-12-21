import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/self_setup_channel.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

/// عرض إعفاء البطارية: **شريط** فوق قايمة المحادثات، مش حوار مودال.
///
/// ليه؟ أندرويد بيوقف التطبيق في الخلفية بعد شوية، وساعتها الرسايل بتتأخر
/// لحد ما المستخدم يفتحه. الإعفاء مش إذن خطير ومش بيطلب من المستخدم يدور في
/// الإعدادات: دوسة واحدة على حوار النظام.
///
/// كان حوار مودال بيتعرض أول فتح ويقفل الشاشة كلها (AbsorbPointer) قبل ما
/// المستخدم يشوف أي حاجة — الناس بتقفل التطبيق عند الحوار ده. دلوقتي بقى
/// شريط جوه القايمة: القايمة شغالة من أول ثانية، والمستخدم يقرر لوحده.
///
/// بيظهر مرة واحدة في عمر التسطيب، والعلامة بتتسجل قبل العرض عشان ما
/// يتكررش.
class BatteryExemptionPrompt {
  const BatteryExemptionPrompt._();

  static const String _key = 'battery_exemption_prompt_v1';

  /// هل نعرض الشريط دلوقتي؟ (أندرويد، ومش متسجل قبل كده)
  static Future<bool> shouldOffer() async {
    if (kIsWeb) return false;
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) != true;
    } catch (_) {
      return false;
    }
  }

  /// بيتسجل أول ما الشريط يتعرض (أو المستخدم يرد عليه).
  static Future<void> markOffered() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, true);
    } catch (_) {
      // مفيش تخزين: الشريط ممكن يرجع تاني، مش مشكلة.
    }
  }

  /// «تمام»: بنفتح حوار النظام اللي بيعمل الإعفاء.
  static Future<void> allow() async {
    await markOffered();
    await SelfSetupChannel.requestIgnoreBatteryOptimizations();
  }
}

/// الشريط نفسه: عنوان + سطر شرح + «تمام» و«مش دلوقتي».
///
/// مش بيمسك لمس برّه نفسه، ومفيش أي حاجز فوق القايمة.
class BatteryExemptionCard extends StatelessWidget {
  const BatteryExemptionCard({
    super.key,
    required this.onAllow,
    required this.onDismiss,
  });

  final VoidCallback onAllow;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.spacing.md,
        context.spacing.sm,
        context.spacing.md,
        0,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(Radii.r16),
          border: Border.all(
            color: colors.accentGoldBorder,
            width: Sizes.borderWidth,
          ),
          boxShadow: context.shadows.card,
        ),
        padding: const EdgeInsets.all(Space.u16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: Space.u40,
                  height: Space.u40,
                  decoration: BoxDecoration(
                    color: colors.accentGoldSubtle,
                    borderRadius: BorderRadius.circular(Radii.r12),
                    border: Border.all(
                      color: colors.accentGoldBorder,
                      width: Sizes.borderWidth,
                    ),
                  ),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    size: Sizes.iconLg,
                    color: colors.accentGold,
                  ),
                ),
                const SizedBox(width: Space.u12),
                Expanded(
                  child: Text(
                    'خلّي رسايل تشتغل في الخلفية',
                    style: context.typography.chatTitle
                        .copyWith(color: colors.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.u8),
            Text(
              'أندرويد بيوقف التطبيقات في الخلفية، والرسايل بتتأخر لحد ما '
              'تفتح التطبيق. اسمح بإعفاء البطارية عشان توصلك في وقتها.',
              style: context.typography.subtitle
                  .copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: Space.u8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: onDismiss,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
                    foregroundColor: colors.textSecondary,
                  ),
                  child: const Text('مش دلوقتي'),
                ),
                const SizedBox(width: Space.u8),
                FilledButton(
                  onPressed: onAllow,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
                    backgroundColor: colors.accentGold,
                    foregroundColor: colors.onAccentGold,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Radii.r12),
                    ),
                  ),
                  child: const Text('تمام'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

