import 'backup_service_stub.dart';

/// الويب: نفس واجهة [BackupAutoService] الحقيقية، ومن غير أي كتابة.
class BackupAutoService {
  BackupAutoService({BackupService? service});

  Future<String> defaultBackupPath(String name) async => name;

  Future<bool> isEnabled() async => false;
  Future<String?> maybeRun({
    bool includeMedia = true,
    bool Function()? isCanceled,
  }) async =>
      null;
  Future<void> enable(String password) async {}
  Future<void> disable() async {}
  Future<DateTime?> lastBackupAt() async => null;
  Future<int> lastBackupBytes() async => 0;
  Future<String?> lastError() async => null;
  Future<List<String>> listBackups() async => <String>[];
  Future<List<String>> prune() async => <String>[];
}
