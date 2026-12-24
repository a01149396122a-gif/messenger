import 'package:flutter/material.dart';

import '../../core/settings/app_settings_store.dart';
import '../../theme/app_theme.dart';
import 'settings_kit.dart';
import 'settings_widgets.dart';

/// عناصر تحكم: إزاي التطبيق بيستجيب للمستخدم.
///
/// كل بند هنا له **مستهلك حقيقي** في الكود، مش مفتاح بيتحفظ وبس:
/// - إرسال بـEnter → `ChatScreen._enterSends` (منطقة الكتابة).
/// - اهتزاز اللمس → `AppHaptics.trigger` (كل الاهتزازات في التطبيق).
/// - جودة الصوت → `ChatScreen` وقت تسجيل الرسالة الصوتية.
///
/// مفاتيح الصوت التانية في الستور (تشغيل التالي تلقائيًا، تقريب الهاتف
/// للأذن) لسه من غير مستهلك، فمش ظاهرة هنا: سويتش بيتحفظ ومابيعملش حاجة
/// أسوأ من إنه مايكونش موجود.
class ControlsSettingsScreen extends StatelessWidget {
  const ControlsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppSettingsStore store = AppSettingsStore.instance;
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('عناصر تحكم', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ListView(
              padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
              children: <Widget>[
                const SettingsKitLabel('الكتابة'),
                ValueListenableBuilder<bool>(
                  valueListenable: store.enterSends,
                  builder: (BuildContext context, bool value, _) =>
                      SettingsKitCard(
                    children: <Widget>[
                      SettingsKitSwitch(
                        icon: Icons.keyboard_return_rounded,
                        title: 'إرسال بـEnter',
                        subtitle: value
                            ? 'Enter بيبعت، وShift+Enter بيعمل سطر جديد'
                            : 'Enter بيعمل سطر جديد، والإرسال من الزرار',
                        value: value,
                        onChanged: store.setEnterSends,
                      ),
                    ],
                  ),
                ),
                const SettingsKitLabel('اللمس'),
                ValueListenableBuilder<bool>(
                  valueListenable: store.hapticsEnabled,
                  builder: (BuildContext context, bool value, _) =>
                      SettingsKitCard(
                    children: <Widget>[
                      SettingsKitSwitch(
                        icon: Icons.vibration_rounded,
                        title: 'اهتزاز اللمس',
                        subtitle: 'اهتزاز خفيف مع الضغط المطول والسحب',
                        value: value,
                        onChanged: store.setHapticsEnabled,
                      ),
                    ],
                  ),
                ),
                const SettingsKitLabel('الرسايل الصوتية'),
                ValueListenableBuilder<VoiceBitrateMode>(
                  valueListenable: store.bitrateMode,
                  builder: (BuildContext context, VoiceBitrateMode mode, _) =>
                      SettingsKitCard(
                    children: <Widget>[
                      SettingsKitRadio<VoiceBitrateMode>(
                        value: VoiceBitrateMode.economy,
                        groupValue: mode,
                        title: 'جودة عادية',
                        subtitle: 'ملف أصغر — مناسبة للنت الضعيف',
                        onSelected: store.setBitrateMode,
                      ),
                      SettingsKitRadio<VoiceBitrateMode>(
                        value: VoiceBitrateMode.high,
                        groupValue: mode,
                        title: 'جودة عالية',
                        subtitle: 'صوت أوضح — الملف أكبر',
                        onSelected: store.setBitrateMode,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
