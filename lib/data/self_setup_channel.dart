import 'package:flutter/services.dart';

import 'perf_log.dart';

/// الضبط الذاتي: الحاجات اللي التطبيق بيظبطها بنفسه من غير أي تدخّل من
/// المستخدم، واللي محتاجة نداء أصلي (Intent أو Service).
///
/// كلها على نفس القناة اللي MainActivity بيسجّلها (`messenger/permissions`)،
/// فمفيش قناة جديدة ومفيش أي إذن إضافي بيتطلب من المستخدم.
class SelfSetupChannel {
  SelfSetupChannel._();

  static const MethodChannel _channel = MethodChannel('messenger/permissions');

  /// هل النظام مستثني التطبيق من تحسين البطارية؟
  ///
  /// بيستخدم في: بند «مش بتوصلك إشعارات؟» عشان نعرف الإعفاء متفعّل ولا لأ.
  static Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      final bool? value =
          await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations');
      return value ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// بيفتح حوار النظام `ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` على طول.
  ///
  /// مفيش أي نداء تلقائي للدالة دي: بتتنادى بس لما المستخدم يدوس البند في
  /// الإعدادات بنفسه. بترجع true لو الحوار فتح.
  static Future<bool> requestIgnoreBatteryOptimizations() async {
    try {
      final bool? opened = await _channel
          .invokeMethod<bool>('requestIgnoreBatteryOptimizations');
      return opened ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// أندرويد ١٤+: هل مسموح للتطبيق يستخدم شاشة كاملة لإشعار المكالمة؟
  ///
  /// أقل من ١٤ مفيش شرط، وبترجع true.
  static Future<bool> canUseFullScreenIntent() async {
    try {
      final bool? value =
          await _channel.invokeMethod<bool>('canUseFullScreenIntent');
      return value ?? true;
    } on PlatformException {
      return true;
    } on MissingPluginException {
      return true;
    }
  }

  /// الفحص بيتم في الخلفية وبيتسجل في اللوج بس — مفيش أي كارت ولا طلب
  /// من المستخدم. لو الصلاحية ناقصة، المكالمة الواردة هتظهر كإشعار عادي
  /// بدل شاشة كاملة، وده اللي بنسجّله هنا.
  static Future<void> logFullScreenIntent() async {
    final allowed = await canUseFullScreenIntent();
    if (allowed) return;
    await PerfLog.record('full_screen_intent_missing', 1);
  }

  /// تشغيل الخدمة الأمامية اللي بتحافظ على المكالمة في الخلفية.
  ///
  /// [peerName] اسم الطرف التاني، بيظهر في إشعار المكالمة الجارية. من غيره
  /// الإشعار كان بيقول نص عام فيه كلمة «التطبيق»، والمستخدم كان يقراها
  /// كأنها اسم المتصل.
  static Future<bool> startCallForegroundService({String peerName = ''}) async {
    try {
      final bool? ok = await _channel.invokeMethod<bool>(
        'startCallForegroundService',
        <String, dynamic>{'peerName': peerName},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> stopCallForegroundService() async {
    try {
      final bool? ok = await _channel
          .invokeMethod<bool>('stopCallForegroundService');
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
