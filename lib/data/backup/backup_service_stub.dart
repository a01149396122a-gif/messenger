import 'backup_crypto.dart';
import 'backup_types.dart';

/// الويب: مفيش ملف محلي نكتب فيه ولا مجلد تخزين، فالنسخة الاحتياطية على
/// الجهاز مش متاحة. الكلاس هنا بنفس واجهة النسخة الحقيقية عشان الشاشة
/// تتكتب مرة واحدة، والشاشة بتخفي القسم لو [backupSupported] بfalse.
class BackupService {
  BackupService({this.iterations = BackupCrypto.defaultIterations});

  final int iterations;

  Future<String> resolveTarget(String preferred, String fileName) async =>
      preferred;

  Future<BackupResult> create({
    required String targetPath,
    required String password,
    required bool includeMedia,
    void Function(BackupProgress progress)? onProgress,
    bool Function()? isCanceled,
  }) async {
    throw const BackupException('النسخ الاحتياطي مش متاح على الويب');
  }

  Future<RestoreResult> restore({
    required String sourcePath,
    required String password,
    RestoreMode mode = RestoreMode.merge,
    void Function(BackupProgress progress)? onProgress,
    bool Function()? isCanceled,
  }) async {
    throw const BackupException('النسخ الاحتياطي مش متاح على الويب');
  }
}
