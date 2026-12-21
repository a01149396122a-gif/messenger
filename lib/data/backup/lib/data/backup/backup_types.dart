/// وضع الاستعادة.
enum RestoreMode {
  /// بضيف الناقص ويسيب اللي على الجهاز زي ما هو (الافتراضي).
  merge,

  /// بمسح البيانات المحلية الحالية وأحط اللي في الملف مكانها.
  replace,
}

/// نسبة التقدم: بايتات خلصت من إجمالي معروف من الأول.
class BackupProgress {
  const BackupProgress(this.done, this.total);

  final int done;
  final int total;

  double get fraction {
    if (total <= 0) return 0;
    final value = done / total;
    if (value < 0) return 0;
    if (value > 1) return 1;
    return value;
  }

  int get percent => (fraction * 100).round();
}

class BackupResult {
  const BackupResult({
    required this.path,
    required this.bytes,
    required this.entries,
    required this.mediaFiles,
    required this.messageCount,
    required this.elapsed,
  });

  final String path;
  final int bytes;
  final int entries;
  final int mediaFiles;
  final int messageCount;
  final Duration elapsed;
}

class RestoreResult {
  const RestoreResult({
    required this.entries,
    required this.mediaFiles,
    required this.addedMessages,
    required this.mode,
    required this.elapsed,
  });

  final int entries;
  final int mediaFiles;
  final int addedMessages;
  final RestoreMode mode;
  final Duration elapsed;
}
