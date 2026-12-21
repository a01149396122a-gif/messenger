import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../local_message_store.dart';
import 'backup_crypto.dart';
import 'backup_types.dart';

export 'backup_types.dart';
import 'backup_format.dart';
import 'backup_source.dart';

/// النسخ الاحتياطي والاستعادة: ملف واحد مشفّر، مع تقدم وإلغاء.
///
/// قرارات مهمة:
/// - **النسخة بتتاخد من حالة متسقة**: الإعدادات والرسايل بتتقرا مرة واحدة
///   من الذاكرة، والميديا على القرص اسمها بصمة محتوى (ملف ما بيتغيّرش بعد
///   ما يتكتب)، فمفيش رسالة ممكن تنزل في نص النسخ وتطلع ناقصة.
/// - **الاستعادة مش بتلمس أي حاجة قبل ما الملف كله يتفك ويتأكد**: لو
///   الباسورد غلط أو الملف مقطوع، الجهاز بيفضل زي ما هو. الملفات بتتكتب
///   في مجلد مؤقت، وبعد التحقق بس بتتنقل مكانها.
class BackupService {
  BackupService({
    this.iterations = BackupCrypto.defaultIterations,
    Future<Directory> Function()? mediaDirProvider,
  }) : _mediaDirProvider = mediaDirProvider;

  final int iterations;
  final Future<Directory> Function()? _mediaDirProvider;

  /// مجلد كاش الميديا للمستخدم الحالي (نفس مسار MediaCache بالظبط).
  Future<Directory> mediaDir() async {
    final custom = _mediaDirProvider;
    if (custom != null) return custom();
    final base = await getApplicationSupportDirectory();
    final scope = LocalMessageStore.currentUser ?? 'anon';
    return Directory('${base.path}/media_cache/$scope');
  }

  Future<BackupResult> create({
    required String targetPath,
    required String password,
    required bool includeMedia,
    void Function(BackupProgress progress)? onProgress,
    bool Function()? isCanceled,
    Map<String, Object?>? prefsOverride,
    List<File>? mediaOverride,
    Directory? mediaDirOverride,
    Uint8List? keyOverride,
    Uint8List? saltOverride,
  }) async {
    final watch = Stopwatch()..start();
    // النسخة التلقائية بتيجي بمفتاح مشتق جاهز (المستخدم كتب الباسورد مرة
    // واحدة عند التفعيل)، فمفيش باسورد هنا.
    if (password.isEmpty && keyOverride == null) {
      throw const BackupException('اكتب كلمة سر الأول');
    }
    final prefs = prefsOverride ?? await BackupSource.readPrefs();
    final mediaDir = includeMedia
        ? (mediaDirOverride ?? await this.mediaDir())
        : null;
    final media = includeMedia
        ? (mediaOverride ?? await BackupSource.mediaFiles(mediaDir!))
        : <File>[];

    final prefsPayload = <String, Map<String, dynamic>>{
      for (final entry in prefs.entries)
        entry.key: BackupSource.encodeValue(entry.value as Object),
    };

    // الحجم الكلي معروف من الأول: طول JSON + أحجام الملفات على القرص.
    // من غيره نسبة التقدم تبقى تخمين.
    var total = 0;
    final prefsJson = utf8.encode(jsonEncode(prefsPayload));
    total += prefsJson.length;
    final mediaSizes = <File, int>{};
    for (final file in media) {
      final size = await file.length();
      mediaSizes[file] = size;
      total += size;
    }

    final salt = saltOverride ?? BackupCrypto.randomBytes(BackupCrypto.saltLength);
    final key = keyOverride ??
        BackupCrypto.deriveKey(password, salt, iterations: iterations);
    final header = BackupHeader(
      iterations: iterations,
      salt: base64Encode(salt),
      created: DateTime.now().toUtc().toIso8601String(),
      withMedia: includeMedia,
      check: BackupCrypto.keyCheck(key),
    );

    final digestSink = _DigestSink();
    var done = 0;
    var entries = 0;
    var messageCount = 0;
    final target = File(targetPath);
    final temp = File('$targetPath.part');
    BackupWriter? writer;
    try {
      if (await temp.exists()) await temp.delete();
      writer = await BackupWriter.open(
        temp,
        header: header,
        key: key,
        onProgress: (plain) {
          done = plain;
          onProgress?.call(BackupProgress(done, total));
        },
        isCanceled: isCanceled,
      );
      // إعداد واحد كإطار: مفتاح + قيمة مرمّزة. الرسايل ممكن تبقى مئات
      // الكيلوبايتات، وده عادي — الإطار بيتقسم على chunks لوحده.
      for (final entry in prefsPayload.entries) {
        final data = utf8.encode(jsonEncode(entry.value));
        digestSink.add(data);
        if (entry.key.startsWith('msgs_v2_')) {
          messageCount += _countMessages(entry.value);
        }
        await _writeFrame(writer, <String, dynamic>{
          'p': 'prefs/${entry.key}',
          's': data.length,
        }, data);
        entries++;
      }
      // الميديا بتتقرا وتتكتب في قطع، مش دفعة واحدة: فيديو ٢٠٠ ميجا
      // كان بيتقرا كله في الذاكرة قبل التشفير، وده بيكسر التطبيق على
      // موبايل متوسط.
      for (final file in media) {
        final size = mediaSizes[file] ?? 0;
        await _writeFrameHeader(writer, <String, dynamic>{
          'p': 'media/${file.uri.pathSegments.last}',
          's': size,
        });
        var written = 0;
        await for (final chunk in file.openRead()) {
          if (isCanceled?.call() ?? false) {
            throw const BackupCanceledException();
          }
          digestSink.add(chunk);
          await writer.addBytes(chunk);
          written += chunk.length;
        }
        if (written != size) {
          // الملف اتغيّر في نص النسخ: نسخة ناقصة أسوأ من رسالة خطأ.
          throw const BackupException('ملف ميديا اتغيّر أثناء النسخ');
        }
        entries++;
      }
      final endJson = utf8.encode(jsonEncode(<String, dynamic>{
        't': 'end',
        'n': entries,
        'b': digestSink.length,
        'sha': digestSink.hex,
      }));
      await writer.addBytes(_frame(endJson, Uint8List(0)));
      await writer.close();
      // نسبة أخيرة ١٠٠٪: بايتات الإطارات مش محسوبة في الإجمالي، فمن غير
      // السطر ده الشريط بيفضل عند ٩٩٪ والنسخة ناجحة.
      onProgress?.call(BackupProgress(total, total));
      writer = null;
      if (await target.exists()) await target.delete();
      await temp.rename(target.path);
      final bytes = await target.length();
      watch.stop();
      return BackupResult(
        path: target.path,
        bytes: bytes,
        entries: entries,
        mediaFiles: media.length,
        messageCount: messageCount,
        elapsed: watch.elapsed,
      );
    } catch (error) {
      try {
        await writer?.abort();
      } catch (_) {
        // الملف الجزئي بيتشال تحت
      }
      if (await temp.exists()) {
        try {
          await temp.delete();
        } catch (_) {
          // مش حرج: الملف الجزئي اسمه .part ومش بيتقرا كنسخة
        }
      }
      rethrow;
    }
  }

  Future<RestoreResult> restore({
    required String sourcePath,
    required String password,
    RestoreMode mode = RestoreMode.merge,
    void Function(BackupProgress progress)? onProgress,
    bool Function()? isCanceled,
    Directory? mediaDirOverride,
  }) async {
    final watch = Stopwatch()..start();
    final source = File(sourcePath);
    final total = await source.length();
    final reader = await BackupReader.open(source, password: password);
    final staging = await Directory.systemTemp.createTemp('rsl_restore_');
    final prefsOut = <String, Object?>{};
    var entries = 0;
    final digestSink = _DigestSink();
    try {
      Map<String, dynamic>? endFrame;
      while (true) {
        if (isCanceled?.call() ?? false) {
          throw const BackupCanceledException();
        }
        final frame = await _readFrame(reader);
        if (frame == null) {
          throw const CorruptBackupException('الملف ناقص — مفيش علامة نهاية');
        }
        if (frame.meta['t'] == 'end') {
          endFrame = frame.meta;
          break;
        }
        final path = frame.meta['p'] as String?;
        if (path == null) {
          throw const CorruptBackupException('إطار غير معروف في الملف');
        }
        digestSink.add(frame.data);
        if (path.startsWith('prefs/')) {
          final key = path.substring('prefs/'.length);
          try {
            final decoded = jsonDecode(utf8.decode(frame.data));
            prefsOut[key] = BackupSource.decodeValue(
              Map<String, dynamic>.from(decoded as Map),
            );
          } catch (_) {
            throw const CorruptBackupException('إعداد تالف في الملف');
          }
        } else if (path.startsWith('media/')) {
          final name = path.substring('media/'.length);
          if (name.isEmpty || name.contains('/') || name.contains('..')) {
            throw const CorruptBackupException('مسار ملف غير صالح في الملف');
          }
          final file = File('${staging.path}/$name');
          await file.writeAsBytes(frame.data, flush: true);
        }
        entries++;
        final position = await reader.position();
        onProgress?.call(BackupProgress(position, total));
      }
      if (endFrame['sha'] != digestSink.hex ||
          (endFrame['n'] as num?)?.toInt() != entries) {
        throw const CorruptBackupException(
          'الملف ناقص أو اتعدّل — البيانات مش مطابقة',
        );
      }
      final addedMessages = await _applyPrefs(prefsOut, mode);
      final movedMedia = await _applyMedia(
        staging,
        mediaDirOverride ?? await mediaDir(),
        mode,
      );
      onProgress?.call(BackupProgress(total, total));
      watch.stop();
      return RestoreResult(
        entries: entries,
        mediaFiles: movedMedia,
        addedMessages: addedMessages,
        mode: mode,
        elapsed: watch.elapsed,
      );
    } finally {
      await reader.close();
      if (await staging.exists()) {
        try {
          await staging.delete(recursive: true);
        } catch (_) {
          // مجلد مؤقت — النظام بينضفه
        }
      }
    }
  }

  Future<int> _applyPrefs(
    Map<String, Object?> incoming,
    RestoreMode mode,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (mode == RestoreMode.replace) {
      for (final key in prefs.getKeys().toList()) {
        if (BackupSource.isIncluded(key)) await prefs.remove(key);
      }
    }
    var addedMessages = 0;
    for (final entry in incoming.entries) {
      final key = entry.key;
      final value = entry.value;
      // فلتر أمان: ملف نسخة متلاعب بيه ممكن يحقن جلسة حساب أو إعدادات
      // القفل. النسخة بتاعتنا ما بتكتبهمش، والاستعادة ما بتقبلهمش.
      if (!BackupSource.isIncluded(key)) continue;
      if (key.startsWith('msgs_v2_') && value is String) {
        final current = prefs.getString(key);
        if (current == null) {
          await prefs.setString(key, value);
          addedMessages += _countRaw(value);
        } else {
          final merged = BackupSource.mergeMessages(current, value);
          if (merged != current) await prefs.setString(key, merged);
          addedMessages +=
              (_countRaw(merged) - _countRaw(current)).clamp(0, 1 << 30).toInt();
        }
        continue;
      }
      if (key.startsWith('rev_v1_') && value is int) {
        final current = prefs.getInt(key) ?? 0;
        if (value > current) await prefs.setInt(key, value);
        continue;
      }
      if (mode == RestoreMode.merge && prefs.containsKey(key)) continue;
      await _setPref(prefs, key, value);
    }
    return addedMessages;
  }

  Future<void> _setPref(SharedPreferences prefs, String key, Object? value) async {
    if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is int) {
      await prefs.setInt(key, value);
    } else if (value is double) {
      await prefs.setDouble(key, value);
    } else if (value is List<String>) {
      await prefs.setStringList(key, value);
    } else {
      await prefs.setString(key, value?.toString() ?? '');
    }
  }

  Future<int> _applyMedia(
    Directory staging,
    Directory target,
    RestoreMode mode,
  ) async {
    if (!await staging.exists()) return 0;
    final files = await BackupSource.mediaFiles(staging);
    if (files.isEmpty) return 0;
    if (!await target.exists()) await target.create(recursive: true);
    var moved = 0;
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      final dest = File('${target.path}/$name');
      if (mode == RestoreMode.merge && await dest.exists()) continue;
      try {
        await file.rename(dest.path);
      } on FileSystemException {
        // مجلدين على أقسام مختلفة: نقل بنسخ
        await file.copy(dest.path);
      }
      moved++;
    }
    return moved;
  }

  Future<void> _writeFrame(
    BackupWriter writer,
    Map<String, dynamic> meta,
    List<int> data,
  ) async {
    await writer.addBytes(_frame(utf8.encode(jsonEncode(meta)), data));
  }

  /// هيدر إطار بدون بيانات: البيانات بتتكتب بعده في قطع.
  Future<void> _writeFrameHeader(
    BackupWriter writer,
    Map<String, dynamic> meta,
  ) async {
    final metaBytes = utf8.encode(jsonEncode(meta));
    final header = ByteData(4)..setUint32(0, metaBytes.length);
    await writer.addBytes(
      Uint8List.fromList(<int>[...header.buffer.asUint8List(), ...metaBytes]),
    );
  }

  /// مسار ملف النسخة: لو المكان اللي المستخدم اختاره مش قابل للكتابة
  /// (مثلاً SAF على أندرويد بيرجّع مسار مش حقيقي)، بنرجع لمجلد التطبيق
  /// بدل ما النسخة تفشل بعد ما المستخدم يستنى.
  Future<String> resolveTarget(String preferred, String fileName) async {
    if (preferred.isNotEmpty) {
      try {
        final probe = File(preferred);
        await probe.parent.create(recursive: true);
        final raf = await probe.open(mode: FileMode.append);
        await raf.close();
        return preferred;
      } catch (_) {
        // بنكمل للبديل
      }
    }
    final dir = await getApplicationSupportDirectory();
    final backups = Directory('${dir.path}/backups');
    if (!await backups.exists()) await backups.create(recursive: true);
    return '${backups.path}/$fileName';
  }

  Future<_Frame?> _readFrame(BackupReader reader) async {
    final lenBytes = await reader.read(4);
    if (lenBytes.length < 4) return null;
    final metaLen = ByteData.sublistView(Uint8List.fromList(lenBytes)).getUint32(0);
    if (metaLen == 0 || metaLen > 64 * 1024) {
      throw const CorruptBackupException('إطار تالف في الملف');
    }
    final metaBytes = await reader.read(metaLen);
    if (metaBytes.length != metaLen) {
      throw const CorruptBackupException('الملف ناقص');
    }
    final Map<String, dynamic> meta;
    try {
      meta = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(metaBytes)) as Map,
      );
    } catch (_) {
      throw const CorruptBackupException('إطار تالف في الملف');
    }
    final size = (meta['s'] as num?)?.toInt() ?? 0;
    if (size < 0 || size > 512 * 1024 * 1024) {
      throw const CorruptBackupException('حجم غير منطقي في الملف');
    }
    final data = size == 0 ? Uint8List(0) : await reader.read(size);
    if (data.length != size) {
      throw const CorruptBackupException('الملف ناقص');
    }
    return _Frame(meta, data);
  }

  /// إطار = طول الميتا (٤ بايت) | ميتا JSON | البيانات.
  /// طول البيانات جوه الميتا نفسها (`s`)، فمفيش رقمين ممكن يتعارضوا.
  static Uint8List _frame(List<int> meta, List<int> data) {
    final header = ByteData(4)..setUint32(0, meta.length);
    return Uint8List.fromList(
      <int>[...header.buffer.asUint8List(), ...meta, ...data],
    );
  }

  int _countMessages(Map<String, dynamic> encoded) {
    final value = encoded['v'];
    return value is String ? _countRaw(value) : 0;
  }

  int _countRaw(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded.length : 0;
    } catch (_) {
      return 0;
    }
  }
}

class _Frame {
  const _Frame(this.meta, this.data);
  final Map<String, dynamic> meta;
  final Uint8List data;
}

/// مجمّع SHA-256 للتحقق إن الملف كامل مش ناقص.
class _DigestSink {
  final _output = _Accumulator();
  late final ByteConversionSink _input = sha256.startChunkedConversion(_output);
  int length = 0;

  void add(List<int> bytes) {
    _input.add(bytes);
    length += bytes.length;
  }

  String get hex {
    if (!_closed) {
      _input.close();
      _closed = true;
    }
    return _output.value.toString();
  }

  bool _closed = false;
}

class _Accumulator implements Sink<Digest> {
  Digest? _value;
  Digest get value => _value ?? (throw StateError('digest not ready'));
  @override
  void add(Digest data) => _value = data;
  @override
  void close() {}
}
