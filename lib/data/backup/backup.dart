/// الواجهة الواحدة للنسخ الاحتياطي: النسخة الحقيقية (dart:io) على
/// الموبايل/الديسكتوب، ونسخة بتقول «مش متاح» على الويب.
library;

export 'backup_crypto.dart';
export 'backup_types.dart';
export 'backup_service_stub.dart'
    if (dart.library.io) 'backup_service.dart';
export 'backup_support_stub.dart'
    if (dart.library.io) 'backup_support_io.dart';
export 'backup_auto_stub.dart' if (dart.library.io) 'backup_auto.dart';
