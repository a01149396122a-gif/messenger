import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/self_setup_channel.dart';

/// طلب واحد بس لإعفاء البطارية، أول فتح، بحوار نظام واحد.
///
/// ليه؟ أندرويد بيوقف التطبيق في الخلفية بعد شوية، وساعتها الرسايل بتتأخر
/// لحد ما المستخدم يفتحه. الإعفاء مش إذن خطير ومش بيطلب من المستخدم يدور
/// في الإعدادات: دوسة واحدة على حوار النظام، ومرة واحدة في عمر التسطيب.
///
/// الحوار بيتعرض بعد أول إطار (post-frame) عشان مفيش حوار قبل ما الشاشة
/// تتركب، والعلامة بتتحفظ قبل العرض عشان ما يتكررش لو الشاشة اتبنت تاني.
Future<void> maybeAskBatteryExemption(BuildContext context) async {
  if (kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.android) return;
  const key = 'battery_exemption_prompt_v1';
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(key) == true) return;
    await prefs.setBool(key, true);
  } catch (_) {
    return;
  }
  if (!context.mounted) return;

  final proceed = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('الإشعارات في الخلفية'),
      content: Text(
        'أندرويد بيوقف التطبيقات في الخلفية بعد شوية، والرسايل بتتأخر لحد '
        'ما تفتح التطبيق. اسمح بإعفاء البطارية عشان الإشعارات توصلك في وقتها.',
        style: Theme.of(dialogContext).textTheme.bodyMedium,
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('مش دلوقتي'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('سماح'),
        ),
      ],
    ),
  );
  if (proceed != true) return;
  // حوار النظام نفسه — مفيش أي تنقل يدوي في الإعدادات.
  await SelfSetupChannel.requestIgnoreBatteryOptimizations();
}
