import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'backup_crypto.dart';

/// شكل ملف النسخة الاحتياطية.
///
/// ملف واحد، مش أرشيف عادي (zip): الأرشيف العادي بيقول للمهاجم إيه اللي جوه
/// وإيه أسماء الملفات قبل ما يفك التشفير. هنا كل حاجة بعد الهيدر مشفّرة،
/// والهيدر نفسه فيه بس بارامترات التشفير (ملح/دورات/نوع) عشان الاستعادة
/// تعرف تشتق المفتاح.
///
/// الشكل:
///   magic(8) | headerLen(u32) | headerJson | chunks...
///   chunk = ctLen(u32) | nonce(12) | ciphertext+tag
///
/// كل chunk بيتشفّر لوحده بنفس المفتاح بس nonce مختلف (بادئة عشوائية +
/// عدّاد)، وAAD بيربطه بالهيدر وبرقمه: لو حد شال chunk أو بدّله بمكان
/// تاني، الفك بيفشل بدل ما يطلع ملف ناقص من غير ما حد ياخد باله.
class BackupFormat {
  BackupFormat._();

  /// 'RSLBAK01' — أول ٨ بايت في أي ملف من النسخة دي.
  static const List<int> magic = <int>[
    0x52, 0x53, 0x4c, 0x42, 0x41, 0x4b, 0x30, 0x31, //
  ];

  static const int version = 1;

  /// ٢٥٦ كيلوبايت: كبيرة كفاية إن التشفير ما يبقاش عنق زجاجة، وصغيرة كفاية
  /// إن الإلغاء والتقدم يبقوا سريعين على الموبايل.
  static const int defaultChunkSize = 256 * 1024;

  static const String kdfName = 'pbkdf2-hmac-sha256';
  static const String cipherName = 'aes-256-gcm';
}

/// هيدر الملف — كل اللي محتاجينه لاشتقاق المفتاح، من غير أي بيانات المستخدم.
class BackupHeader {
  const BackupHeader({
    required this.iterations,
    required this.salt,
    required this.created,
    required this.withMedia,
    required this.check,
    this.chunkSize = BackupFormat.defaultChunkSize,
    this.version = BackupFormat.version,
  });

  final int version;
  final int iterations;
  final String salt;
  final String created;
  final bool withMedia;
  final String check;
  final int chunkSize;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'v': version,
        'kdf': BackupFormat.kdfName,
        'iter': iterations,
        'salt': salt,
        'cipher': BackupFormat.cipherName,
        'chunk': chunkSize,
        'created': created,
        'with_media': withMedia,
        'check': check,
      };

  static BackupHeader fromJson(Map<String, dynamic> json) {
    if (json['kdf'] != BackupFormat.kdfName ||
        json['cipher'] != BackupFormat.cipherName) {
      throw const CorruptBackupException('نوع التشفير في الملف مش معروف');
    }
    final version = (json['v'] as num?)?.toInt() ?? 0;
    if (version < 1 || version > BackupFormat.version) {
      throw const CorruptBackupException('النسخة دي من الملف مش مدعومة');
    }
    final chunk = (json['chunk'] as num?)?.toInt() ?? 0;
    final iter = (json['iter'] as num?)?.toInt() ?? 0;
    final salt = json['salt'] as String?;
    final check = json['check'] as String?;
    if (chunk < 1024 ||
        chunk > 4 * 1024 * 1024 ||
        iter <= 0 ||
        // ملف بيقول مليوني دورة بيخلّي الاستعادة تعلّق الجهاز — ده تلاعب،
        // مش نسخة قديمة.
        iter > 2000000 ||
        salt == null ||
        salt.isEmpty ||
        check == null ||
        check.isEmpty) {
      throw const CorruptBackupException('هيدر الملف تالف');
    }
    return BackupHeader(
      version: version,
      iterations: iter,
      salt: salt,
      created: json['created'] as String? ?? '',
      withMedia: json['with_media'] == true,
      check: check,
      chunkSize: chunk,
    );
  }

  Uint8List get digest => Uint8List.fromList(
        sha256.convert(utf8.encode(jsonEncode(toJson()))).bytes,
      );
}

/// كاتب الملف: بياخد بايتات بالترتيب، بيقسّمها chunks، وبيشفّر كل واحد.
class BackupWriter {
  BackupWriter._(
    this._raf,
    this._key,
    this._digest,
    this._chunkSize,
    this._onProgress,
    this._isCanceled,
  );

  final RandomAccessFile _raf;
  final Uint8List _key;
  final Uint8List _digest;
  final int _chunkSize;
  final void Function(int plainBytes)? _onProgress;
  final bool Function()? _isCanceled;

  final BytesBuilder _buffer = BytesBuilder(copy: true);
  final Uint8List _noncePrefix = BackupCrypto.randomBytes(4);
  int _chunkIndex = 0;
  int _plainWritten = 0;
  bool _closed = false;

  static Future<BackupWriter> open(
    File file, {
    required BackupHeader header,
    required Uint8List key,
    void Function(int plainBytes)? onProgress,
    bool Function()? isCanceled,
  }) async {
    final raf = await file.open(mode: FileMode.write);
    await raf.writeFrom(BackupFormat.magic);
    final headerBytes = utf8.encode(jsonEncode(header.toJson()));
    await raf.writeFrom(_u32(headerBytes.length));
    await raf.writeFrom(headerBytes);
    return BackupWriter._(
      raf,
      key,
      header.digest,
      header.chunkSize,
      onProgress,
      isCanceled,
    );
  }

  /// بايتات خام من الأرشيف (إطارات). بتتجمّع وتتشفّر كل ما توصل chunk.
  Future<void> addBytes(List<int> bytes) async {
    if (_closed) throw StateError('الكاتب مقفول');
    _buffer.add(bytes);
    while (_buffer.length >= _chunkSize) {
      final all = _buffer.takeBytes();
      final head = Uint8List.sublistView(all, 0, _chunkSize);
      final rest = Uint8List.sublistView(all, _chunkSize);
      await _flushChunk(head);
      _buffer.add(rest);
    }
  }

  Future<void> _flushChunk(Uint8List plain) async {
    if (_isCanceled?.call() ?? false) {
      throw const BackupCanceledException();
    }
    final nonce = _nonceFor(_chunkIndex);
    final ct = BackupCrypto.encryptChunk(
      key: _key,
      nonce: nonce,
      aad: _aadFor(_chunkIndex),
      plaintext: plain,
    );
    await _raf.writeFrom(_u32(ct.length + nonce.length));
    await _raf.writeFrom(nonce);
    await _raf.writeFrom(ct);
    _chunkIndex++;
    _plainWritten += plain.length;
    _onProgress?.call(_plainWritten);
  }

  /// إغلاق بدون تفريغ البافر: لما النسخة تتلغي، مش عايزين نكتب آخر جزء
  /// ناقص ولا نسيب الملف مفتوح. من غيرها كان الملف بيفضل مفتوح بعد الإلغاء.
  Future<void> abort() async {
    if (_closed) return;
    _closed = true;
    _buffer.clear();
    try {
      await _raf.close();
    } catch (_) {
      // مقفول أصلًا
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (_buffer.length > 0) {
      await _flushChunk(_buffer.takeBytes());
    }
    await _raf.flush();
    await _raf.close();
  }

  Uint8List _nonceFor(int index) {
    final nonce = Uint8List(BackupCrypto.nonceLength);
    nonce.setRange(0, 4, _noncePrefix);
    final counter = ByteData(8)..setUint64(0, index);
    nonce.setRange(4, 12, counter.buffer.asUint8List());
    return nonce;
  }

  Uint8List _aadFor(int index) {
    final counter = ByteData(8)..setUint64(0, index);
    return Uint8List.fromList(<int>[..._digest, ...counter.buffer.asUint8List()]);
  }
}

/// قارئ الملف: بيفك chunk ورا chunk، وبيرجّع البايتات الخام للأرشيف.
class BackupReader {
  BackupReader._(
    this._raf,
    this._key,
    this._digest,
    this._chunkSize,
  );

  final RandomAccessFile _raf;
  final Uint8List _key;
  final Uint8List _digest;
  final int _chunkSize;
  int _chunkIndex = 0;
  Uint8List _pending = Uint8List(0);
  int _pendingOffset = 0;
  bool _eof = false;

  BackupHeader? _header;
  BackupHeader get header => _header!;

  /// كم بايت اتقرا من الملف — بيستخدم لعرض التقدم أثناء الاستعادة.
  Future<int> position() => _raf.position();

  static Future<BackupReader> open(File file, {required String password}) async {
    if (!await file.exists()) {
      throw const CorruptBackupException('الملف مش موجود');
    }
    final raf = await file.open(mode: FileMode.read);
    try {
      final magicBytes = await raf.read(BackupFormat.magic.length);
      if (magicBytes.length != BackupFormat.magic.length ||
          !_sameBytes(magicBytes, BackupFormat.magic)) {
        throw const CorruptBackupException('ده مش ملف نسخة احتياطية من رسايل');
      }
      final lenBytes = await raf.read(4);
      if (lenBytes.length != 4) {
        throw const CorruptBackupException('الملف ناقص');
      }
      final headerLen = _readU32(lenBytes);
      if (headerLen <= 0 || headerLen > 64 * 1024) {
        throw const CorruptBackupException('هيدر الملف تالف');
      }
      final headerBytes = await raf.read(headerLen);
      if (headerBytes.length != headerLen) {
        throw const CorruptBackupException('الملف ناقص');
      }
      final Map<String, dynamic> json;
      try {
        final decoded = jsonDecode(utf8.decode(headerBytes));
        json = Map<String, dynamic>.from(decoded as Map);
      } catch (_) {
        throw const CorruptBackupException('هيدر الملف تالف');
      }
      final header = BackupHeader.fromJson(json);
      final Uint8List salt;
      try {
        salt = base64Decode(header.salt);
      } catch (_) {
        throw const CorruptBackupException('ملح التشفير في الملف تالف');
      }
      final key = BackupCrypto.deriveKey(
        password,
        salt,
        iterations: header.iterations,
      );
      if (BackupCrypto.keyCheck(key) != header.check) {
        throw const WrongPasswordException();
      }
      final reader = BackupReader._(raf, key, header.digest, header.chunkSize);
      reader._header = header;
      return reader;
    } catch (_) {
      await raf.close();
      rethrow;
    }
  }

  /// بيقرا لحد [length] بايت من البايتات الخام، أو أقل لو الملف خلص.
  Future<Uint8List> read(int length) async {
    while (_pending.length - _pendingOffset < length && !_eof) {
      await _loadChunk();
    }
    final available = _pending.length - _pendingOffset;
    final take = length < available ? length : available;
    final out = Uint8List.sublistView(_pending, _pendingOffset, _pendingOffset + take);
    _pendingOffset += take;
    return out;
  }

  Future<void> _loadChunk() async {
    final lenBytes = await _raf.read(4);
    if (lenBytes.isEmpty) {
      _eof = true;
      return;
    }
    if (lenBytes.length != 4) {
      throw const CorruptBackupException('الملف ناقص');
    }
    final ctLen = _readU32(lenBytes);
    if (ctLen <= BackupCrypto.nonceLength || ctLen > _chunkSize + 4096) {
      throw const CorruptBackupException('الملف تالف');
    }
    final body = await _raf.read(ctLen);
    if (body.length != ctLen) {
      throw const CorruptBackupException('الملف ناقص');
    }
    final nonce = Uint8List.sublistView(body, 0, BackupCrypto.nonceLength);
    final ct = Uint8List.sublistView(body, BackupCrypto.nonceLength);
    final counter = ByteData(8)..setUint64(0, _chunkIndex);
    final aad = Uint8List.fromList(
      <int>[..._digest, ...counter.buffer.asUint8List()],
    );
    final plain = BackupCrypto.decryptChunk(
      key: _key,
      nonce: nonce,
      aad: aad,
      ciphertext: ct,
    );
    // الإطارات بتتقسم على chunks، فبايتات فاضلة من الـchunk اللي فات لازم
    // تفضل قبل الجديد — لو استبدلناها، أي إطار بيعدّي حدود chunk بيتقطع.
    final leftover = _pending.length - _pendingOffset;
    if (leftover > 0) {
      final merged = Uint8List(leftover + plain.length);
      merged.setRange(0, leftover, _pending, _pendingOffset);
      merged.setRange(leftover, merged.length, plain);
      _pending = merged;
    } else {
      _pending = plain;
    }
    _pendingOffset = 0;
    _chunkIndex++;
  }

  Future<void> close() async {
    await _raf.close();
  }
}

Uint8List _u32(int value) {
  final data = ByteData(4)..setUint32(0, value);
  return data.buffer.asUint8List();
}

int _readU32(List<int> bytes) {
  final data = ByteData.sublistView(Uint8List.fromList(bytes));
  return data.getUint32(0);
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
