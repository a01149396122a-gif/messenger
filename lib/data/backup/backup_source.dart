import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

/// اللي بيدخل في النسخة الاحتياطية، واللي بيطلع منها.
///
/// القاعدة: كل حاجة على الجهاز **تخص المستخدم**، ومفيش أي حاجة تخص الأمان
/// أو الجلسة. يعني الرسايل والمسودات والخلفيات والإعدادات بتدخل، والجلسة
/// (توكن Supabase) وقفل التطبيق (هاش الرقم السري) مايدخلوش أبدًا: نسخة فيها
/// جلسة حد تاني معناها إن أي حد معاه الملف يقدر يدخل الحساب، وقفل الجهاز
/// التاني مالوش معنى على جهاز جديد.
class BackupSource {
  BackupSource._();

  /// مفاتيح مش بتتدخل النسخة.
  static const List<String> excludedPrefixes = <String>[
    'sb-', // جلسة Supabase
    'flutter.', // تخزين جلسة Supabase على الويب
    'app_lock_', // قفل التطبيق: خاص بالجهاز
    'backup_', // إعدادات النسخ نفسها
    'device_install_id_v1', // هوية الجهاز
    'push_at_v1',
    'push_gap_ms_v1',
    'net_bytes_v1',
    'call_turn_bytes_',
  ];

  static bool isIncluded(String key) {
    for (final prefix in excludedPrefixes) {
      if (key.startsWith(prefix)) return false;
    }
    return true;
  }

  /// قراءة كل الإعدادات المحلية دفعة واحدة.
  ///
  /// SharedPreferences بتقرا من الذاكرة بعد أول تحميل، فالسطر ده لحظة واحدة
  /// متسقة: مفيش رسالة بتنزل في نص القراءة. ده اللي بيخلي النسخة «من حالة
  /// متسقة» من غير ما نوقف الشات.
  static Future<Map<String, Object?>> readPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final out = <String, Object?>{};
    for (final key in prefs.getKeys()) {
      if (!isIncluded(key)) continue;
      final value = prefs.get(key);
      if (value == null) continue;
      out[key] = value;
    }
    return out;
  }

  /// ملفات الميديا في الكاش (صور/فويس/ملفات) — الاسم على القرص بصمة،
  /// فمفيش تعارض لما نرجّعها.
  static Future<List<File>> mediaFiles(Directory dir) async {
    if (!await dir.exists()) return <File>[];
    final out = <File>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File) out.add(entity);
    }
    out.sort((a, b) => a.path.compareTo(b.path));
    return out;
  }

  /// ترميز قيمة إعداد بشكل يحافظ على نوعها بعد الاستعادة.
  static Map<String, dynamic> encodeValue(Object value) {
    if (value is String) return <String, dynamic>{'t': 's', 'v': value};
    if (value is bool) return <String, dynamic>{'t': 'b', 'v': value};
    if (value is int) return <String, dynamic>{'t': 'i', 'v': value};
    if (value is double) return <String, dynamic>{'t': 'd', 'v': value};
    if (value is List<String>) return <String, dynamic>{'t': 'ls', 'v': value};
    return <String, dynamic>{'t': 's', 'v': value.toString()};
  }

  static Object? decodeValue(Map<String, dynamic> map) {
    switch (map['t']) {
      case 'b':
        return map['v'] == true;
      case 'i':
        return (map['v'] as num?)?.toInt() ?? 0;
      case 'd':
        return (map['v'] as num?)?.toDouble() ?? 0.0;
      case 'ls':
        return <String>[
          for (final item in (map['v'] as List? ?? const <Object>[]))
            item.toString(),
        ];
      default:
        return map['v']?.toString() ?? '';
    }
  }

  /// دمج رسايل محادثة واحدة: اتحاد بالمعرّف، وترتيب بـseq.
  ///
  /// الدمج مش استبدال: النسخة ممكن تكون أقدم من اللي على الجهاز (جهاز
  /// شغال من أسبوع والنسخة من إمبارح)، والاستبدال ساعتها بيرجّع المستخدم
  /// لورا ويمسح رسايل. الاتحاد بياخد من الاتنين ويسيب الأحدث.
  static String mergeMessages(String current, String incoming) {
    final merged = <String, Map<String, dynamic>>{};
    for (final raw in <String>[incoming, current]) {
      final list = _decodeList(raw);
      for (final item in list) {
        final id = item['id']?.toString();
        final key = id ?? item['seq']?.toString();
        if (key == null) continue;
        final existing = merged[key];
        if (existing == null || _seq(item) > _seq(existing)) {
          merged[key] = item;
        }
      }
    }
    final list = merged.values.toList()
      ..sort((a, b) => _seq(a).compareTo(_seq(b)));
    return jsonEncode(list);
  }

  static List<Map<String, dynamic>> _decodeList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Map<String, dynamic>>[];
      return <Map<String, dynamic>>[
        for (final item in decoded)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static int _seq(Map<String, dynamic> message) {
    final seq = message['seq'];
    if (seq is num) return seq.toInt();
    return 0;
  }

  static Uint8List bytesOf(Object value) => utf8.encode(value as String);
}
