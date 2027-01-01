import 'dart:async';

import 'package:flutter/services.dart';

import '../settings/app_settings_store.dart';

/// أنواع الاهتزاز اللي التطبيق بيستخدمها.
///
/// الأنواع دي بتغطي كل نداءات `HapticFeedback` اللي كانت مكتوبة في الشاشات،
/// فأي نداء جديد بيختار نوع من هنا بدل ما ينادي الـ API بتاع فلاتر مباشرة.
enum AppHaptic {
  /// نقرة خفيفة: تغيير اختيار، سحب، مرور على عنصر.
  selection,

  /// ارتداد خفيف: ضغطة زر.
  light,

  /// ارتداد متوسط: إجراء أساسي (فتح قايمة، بدء تسجيل).
  medium,

  /// ارتداد قوي: تنبيه (رنة مكالمة، إلغاء).
  heavy,

  /// اهتزاز النظام الطويل (نفس اللي بيستخدمه `HapticFeedback.vibrate`).
  vibrate,
}

/// البوابة الوحيدة لكل اهتزاز في التطبيق.
///
/// ليه بوابة واحدة؟ قبل كده كل شاشة كانت بتنادي `HapticFeedback.x()` على
/// طول، ومفتاح «الاهتزازات» في الإعدادات كان لازم يتكرر في كل مكان (وكان
/// هيتنسي في واحد). دلوقتي الشرط مكتوب مرة واحدة هنا، والشاشات بتنادي
/// [AppHaptics.trigger] وخلاص.
///
/// الافتراضي **مفتوح** (`ux.haptics_enabled` = true)، فلو التخزين مش متاح
/// أو المفتاح لسه ما اتحمّلش، الاهتزاز بيفضل شغال زي الأول.
abstract final class AppHaptics {
  /// اهتزاز من غير انتظار — دي اللي الشاشات بتناديها.
  ///
  /// بترجّع `void` عن قصد: الاهتزاز مش إجراء المستخدم مستني نتيجته، ولو
  /// خلّيناها `Future` كل مكان كان هيحتاج `unawaited`.
  static void trigger(AppHaptic haptic) {
    unawaited(triggerAsync(haptic));
  }

  /// نفس الاهتزاز بس بشكل تقدر تنتظره (للاختبارات وللمسارات اللي بتتأكد
  /// إن النداء حصل فعلًا).
  static Future<void> triggerAsync(AppHaptic haptic) async {
    if (!AppSettingsStore.instance.hapticsEnabled.value) return;
    try {
      switch (haptic) {
        case AppHaptic.selection:
          await HapticFeedback.selectionClick();
        case AppHaptic.light:
          await HapticFeedback.lightImpact();
        case AppHaptic.medium:
          await HapticFeedback.mediumImpact();
        case AppHaptic.heavy:
          await HapticFeedback.heavyImpact();
        case AppHaptic.vibrate:
          await HapticFeedback.vibrate();
      }
    } on PlatformException {
      // جهاز من غير هزّاز، أو النظام رفض النداء: مش خطأ نبلّغ عنه.
    } on MissingPluginException {
      // الويب وسطح المكتب: القناة مش موجودة أصلًا.
    }
  }
}
