import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/services.dart';

/// نتيجة محاولة تسليم الملف لمثبّت أندرويد.
enum InstallOutcome {
  /// المتصفح/المثبّت فتح وشاشة التأكيد ظهرت.
  started,

  /// النظام مش سامح للتطبيق إنه يثبّت من بره المتجر.
  permissionMissing,

  /// حصل خطأ تاني (الملف مش موجود، الـFileProvider رفض...).
  failed,
}

class InstallResult {
  const InstallResult(this.outcome, {this.detail});

  final InstallOutcome outcome;
  final String? detail;
}

/// الواجهة مع أندرويد لتثبيت الـAPK اللي نزّلناه.
///
/// التنزيل في Dart، والتسليم لنظام أندرويد في Kotlin: لازم FileProvider
/// عشان النظام يقرا الملف من مساحة التطبيق، ولازم إذن
/// REQUEST_INSTALL_PACKAGES عشان يسمح بالتثبيت من بره المتجر.
class UpdateInstaller {
  UpdateInstaller({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'messenger/update';
  final MethodChannel _channel;

  /// هل النظام بيسمح للتطبيق ده يفتح مثبّت الحزم؟
  Future<bool> canInstall() async {
    // الويب الأول: `Platform` بيرمي على الويب.
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final allowed = await _channel.invokeMethod<bool>('canInstall');
      return allowed ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// بيفتح شاشة «تثبيت تطبيقات مجهولة» لهذا التطبيق بس.
  Future<bool> openInstallPermission() async {
    if (!Platform.isAndroid) return false;
    try {
      final opened = await _channel.invokeMethod<bool>('openInstallSettings');
      return opened ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// بيسلّم الملف للمثبّت.
  Future<InstallResult> install(File apk) async {
    if (!Platform.isAndroid) {
      return const InstallResult(InstallOutcome.failed,
          detail: 'التثبيت من جوه التطبيق على أندرويد بس');
    }
    if (!await apk.exists()) {
      return const InstallResult(InstallOutcome.failed,
          detail: 'ملف التحديث مش موجود');
    }
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'install',
        <String, dynamic>{'path': apk.path},
      );
      final outcome = result?['outcome'] as String?;
      switch (outcome) {
        case 'started':
          return const InstallResult(InstallOutcome.started);
        case 'permission':
          return const InstallResult(InstallOutcome.permissionMissing);
        default:
          return InstallResult(InstallOutcome.failed,
              detail: result?['detail'] as String?);
      }
    } on PlatformException catch (error) {
      if (error.code == 'permission') {
        return const InstallResult(InstallOutcome.permissionMissing);
      }
      return InstallResult(InstallOutcome.failed, detail: error.message);
    } on MissingPluginException {
      return const InstallResult(InstallOutcome.failed,
          detail: 'قناة التثبيت مش متاحة');
    }
  }
}
