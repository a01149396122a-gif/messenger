import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backup_crypto.dart';
import 'backup_service.dart';

/// النسخة التلقائية اليومية.
///
/// ليه المفتاح بيتحفظ على الجهاز؟ لأن النسخة اليومية المفروض تشتغل من غير
/// ما تسأل المستخدم الباسورد كل يوم. المفتاح (مش الباسورد) بيتحفظ في تخزين
/// التطبيق الخاص، ومقفول افتراضيًا: اللي بيفعّله بياخد حماية الملف لو طلع
/// من الجهاز، والجهاز نفسه هو خط الدفاع التاني. اللي مش عايز ده بيقفل
/// النسخة التلقائية ويكمل بالنسخ اليدوي.
class BackupAutoService {
  BackupAutoService({
    BackupService? service,
    Future<Directory> Function()? dirProvider,
  })  : _service = service ?? BackupService(),
        _dirProvider = dirProvider;

  final BackupService _service;
  final Future<Directory> Function()? _dirProvider;

  static const String enabledKey = 'backup_auto_enabled_v1';
  static const String lastAtKey = 'backup_auto_last_at_v1';
  static const String lastBytesKey = 'backup_auto_last_bytes_v1';
  static const String saltKey = 'backup_auto_salt_v1';
  static const String keyKey = 'backup_auto_key_v1';
  static const String lastErrorKey = 'backup_auto_error_v1';
  static const String mediaKey = 'backup_auto_media_v1';

  /// آخر ٣ نسخ بتفضل. الأربعة القديمة بتتشال.
  static const int keepCount = 3;

  /// النسخة اليومية بتتأخر لحد ما يعدّي يوم كامل من آخر واحدة.
  static const Duration interval = Duration(hours: 24); // design-lint: ok (جدولة نسخ، مش حركة)

  Future<Directory> backupsDir() async {
    final custom = _dirProvider;
    if (custom != null) return custom();
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/backups');
  }

  /// مسار افتراضي لملف نسخة جديد جوه مجلد التطبيق.
  Future<String> defaultBackupPath(String name) async {
    final dir = await backupsDir();
    if (!await dir.exists()) await dir.create(recursive: true);
    return '${dir.path}/$name';
  }

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(enabledKey) ?? false;
  }

  /// تشغيل النسخة التلقائية: بيتفّحص وقت آخر نسخة، ولو عدّى يوم بياخد
  /// نسخة جديدة. بيرجّع ملف النسخة لو اتعملت، أو null لو مش مستحقّة.
  /// الوسائط في النسخة اليومية **مقفولة افتراضيًا**: كاش الميديا ممكن
  /// يوصل ٢٥٠ ميجا، و٣ نسخ بيه معناها ٧٥٠ ميجا على موبايل. اللي عايزها
  /// بيفتحها بنفسه من الشاشة.
  Future<bool> includesMedia() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(mediaKey) ?? false;
  }

  Future<void> setIncludesMedia(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(mediaKey, value);
  }

  Future<String?> maybeRun({
    bool? includeMedia,
    bool Function()? isCanceled,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(enabledKey) ?? false)) return null;
    final saltB64 = prefs.getString(saltKey);
    final keyB64 = prefs.getString(keyKey);
    if (saltB64 == null || keyB64 == null) return null;
    final lastAt = DateTime.tryParse(prefs.getString(lastAtKey) ?? '');
    final now = DateTime.now();
    if (lastAt != null && now.difference(lastAt) < interval) return null;

    final dir = await backupsDir();
    if (!await dir.exists()) await dir.create(recursive: true);
    final stamp = now.toUtc().toIso8601String().replaceAll(':', '-');
    final target = File('${dir.path}/backup_$stamp.rsbak');
    try {
      final withMedia = includeMedia ?? await includesMedia();
      final result = await _service.create(
        targetPath: target.path,
        password: '',
        includeMedia: withMedia,
        isCanceled: isCanceled,
        keyOverride: base64Decode(keyB64),
        saltOverride: base64Decode(saltB64),
      );
      await prefs.setString(lastAtKey, now.toIso8601String());
      await prefs.setInt(lastBytesKey, result.bytes);
      await prefs.remove(lastErrorKey);
      await prune();
      return target.path;
    } catch (error) {
      // الفشل بيتسجل ويظهر في الإعدادات، ومش بيرمي: نسخة فاشلة ماينفعش
      // توقف التطبيق عن الشغل.
      await prefs.setString(lastErrorKey, error.toString());
      return null;
    }
  }

  /// تفعيل النسخة التلقائية بمفتاح مشتق من باسورد المستخدم.
  Future<void> enable(String password) async {
    final prefs = await SharedPreferences.getInstance();
    final salt = BackupCrypto.randomBytes(BackupCrypto.saltLength);
    // نفس عدد دورات الخدمة اللي بتكتب الملف، وإلا الهيدر يقول رقم
    // والمفتاح مشتق برقم تاني والباسورد يبان غلط وقت الاستعادة.
    final key = BackupCrypto.deriveKey(
      password,
      salt,
      iterations: _service.iterations,
    );
    await prefs.setString(saltKey, base64Encode(salt));
    await prefs.setString(keyKey, base64Encode(key));
    await prefs.setBool(enabledKey, true);
  }

  /// القفل بيمسح المفتاح: من غير المفتاح مفيش نسخة تلقائية، وده المقصود.
  Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(enabledKey, false);
    await prefs.remove(keyKey);
    await prefs.remove(saltKey);
  }

  /// النسخة اليدوية بتتسجل كمان: من غيرها سطر «آخر نسخة» بيفضل يقول
  /// «مفيش نسخة» بعد ما المستخدم يعمل نسخة بنجاح.
  Future<void> recordManualBackup(int bytes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(lastAtKey, DateTime.now().toIso8601String());
    await prefs.setInt(lastBytesKey, bytes);
    await prefs.remove(lastErrorKey);
  }

  Future<DateTime?> lastBackupAt() async {
    final prefs = await SharedPreferences.getInstance();
    return DateTime.tryParse(prefs.getString(lastAtKey) ?? '');
  }

  Future<int> lastBackupBytes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(lastBytesKey) ?? 0;
  }

  Future<String?> lastError() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(lastErrorKey);
  }

  /// بيسيب آخر [keepCount] نسخ ويمسح الباقي.
  Future<List<File>> prune() async {
    final dir = await backupsDir();
    if (!await dir.exists()) return <File>[];
    final files = <File>[];
    await for (final entity in dir.list()) {
      // النسخ اليدوية (rasael-backup-…) مالهاش علاقة بالاحتفاظ: لو
      // المستخدم عمل نسخة بنفسه مش منطقي إن التنظيف اليومي يمسحها.
      if (entity is File && _isAutoBackup(entity)) files.add(entity);
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    while (files.length > keepCount) {
      final old = files.removeAt(0);
      try {
        await old.delete();
      } catch (_) {
        // ملف مقفول: هيتشال في المرة الجاية
      }
    }
    return files;
  }

  static bool _isAutoBackup(File file) {
    final name = file.uri.pathSegments.last;
    return name.startsWith('backup_') && name.endsWith('.rsbak');
  }

  /// قائمة النسخ الموجودة، الأحدث الأول.
  Future<List<File>> listBackups() async {
    final dir = await backupsDir();
    if (!await dir.exists()) return <File>[];
    final files = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.rsbak')) files.add(entity);
    }
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  /// للاختبارات: تصفير الحالة.
  @visibleForTesting
  Future<void> resetForTest() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in <String>[
      enabledKey,
      lastAtKey,
      lastBytesKey,
      saltKey,
      keyKey,
      lastErrorKey,
    ]) {
      await prefs.remove(key);
    }
  }
}
