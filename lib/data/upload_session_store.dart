import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// رفع لسه ما خلصش، محفوظ على الجهاز.
///
/// الغرض: النت بيقطع في نص رفع 30 ميجا، أو المستخدم بيقفل التطبيق. الملف
/// نفسه لسه موجود على الجهاز، فبنحفظ مكانه وبياناته عشان لما يرجع يكمّل
/// من غير ما يختار الملف تاني. البايتات اللي عدّت مش محفوظة، فالرفع
/// بيبدأ من الأول — اللي بيتحفظ هو «فيه إيه بيت رفع»، مش مكانه في الشبكة.
class UploadSession {
  const UploadSession({
    required this.chatId,
    required this.uid,
    required this.path,
    required this.name,
    required this.mime,
    required this.size,
    required this.isImage,
    required this.caption,
    required this.savedAt,
  });

  final String chatId;
  final String uid;
  final String path;
  final String name;
  final String mime;
  final int size;
  final bool isImage;
  final String caption;
  final DateTime savedAt;

  bool get expired =>
      DateTime.now().difference(savedAt) > UploadSessionStore.ttl;

  Map<String, Object?> toJson() => <String, Object?>{
        'chat_id': chatId,
        'uid': uid,
        'path': path,
        'name': name,
        'mime': mime,
        'size': size,
        'is_image': isImage,
        'caption': caption,
        'saved_at': savedAt.toIso8601String(),
      };

  static UploadSession? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final chatId = raw['chat_id'];
    final path = raw['path'];
    final size = raw['size'];
    final savedAt = DateTime.tryParse('${raw['saved_at']}');
    if (chatId is! String || path is! String || size is! int) return null;
    if (savedAt == null) return null;
    return UploadSession(
      chatId: chatId,
      uid: '${raw['uid'] ?? ''}',
      path: path,
      name: '${raw['name'] ?? 'ملف'}',
      mime: '${raw['mime'] ?? ''}',
      size: size,
      isImage: raw['is_image'] == true,
      caption: '${raw['caption'] ?? ''}',
      savedAt: savedAt,
    );
  }
}

/// جلسات الرفع على الجهاز في ملف JSON واحد.
///
/// ليه ملف مش SharedPreferences: القيمة هنا بتكبر (مسار + بيانات) وبنحتاج
/// نمسحها كلها مرة واحدة، وملف JSON بيبان في تصحيح الأخطاء وفي النسخ
/// الاحتياطي أوضح من مفاتيح مبعترة.
class UploadSessionStore {
  UploadSessionStore({Future<Directory> Function()? directory})
      : _directory = directory ?? getApplicationSupportDirectory;

  static const Duration ttl = Duration(hours: 24);

  final Future<Directory> Function() _directory;

  Future<File> _file() async {
    final dir = await _directory();
    return File('${dir.path}/upload_sessions.json');
  }

  Future<Map<String, Object?>> _read() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return <String, Object?>{};
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) return Map<String, Object?>.from(decoded);
    } catch (_) {
      // ملف تالف أو مش مقروء: بنبدأ من جديد بدل ما نكسر شاشة المحادثة.
    }
    return <String, Object?>{};
  }

  Future<void> _write(Map<String, Object?> data) async {
    try {
      final file = await _file();
      await file.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {
      // الفشل في الحفظ مش سبب يمنع الرفع نفسه.
    }
  }

  /// بتحفظ الجلسة، وبتمسح الجلسات اللي عدّى عليها 24 ساعة في نفس الوقت.
  Future<void> save(UploadSession session) async {
    final data = await _read();
    data[session.chatId] = session.toJson();
    data.removeWhere((_, value) {
      final parsed = UploadSession.fromJson(value);
      return parsed == null || parsed.expired;
    });
    await _write(data);
  }

  /// الجلسة المنتظرة لمحادثة، لو فيه واحدة ولسه صالحة والملف موجود.
  Future<UploadSession?> pending(String chatId) async {
    final data = await _read();
    final session = UploadSession.fromJson(data[chatId]);
    if (session == null) return null;
    if (session.expired) {
      await clear(chatId);
      return null;
    }
    if (!File(session.path).existsSync()) {
      await clear(chatId);
      return null;
    }
    return session;
  }

  Future<void> clear(String chatId) async {
    final data = await _read();
    if (data.remove(chatId) == null) return;
    await _write(data);
  }
}
