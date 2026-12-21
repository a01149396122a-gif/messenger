import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart' as pc;

/// أخطاء النسخ الاحتياطي. كل واحدة ليها رسالة مختلفة في الشاشة: الباسورد
/// الغلط مش زي الملف التالف، والمستخدم لازم يعرف يعمل إيه في الحالة دي.
class BackupException implements Exception {
  const BackupException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// الباسورد مش هو اللي اتشفّر بيه الملف.
class WrongPasswordException extends BackupException {
  const WrongPasswordException() : super('كلمة السر غلط');
}

/// الملف مش نسخة احتياطية، أو اتعدّل/اتقطع في النص.
class CorruptBackupException extends BackupException {
  const CorruptBackupException([super.message = 'الملف تالف']);
}

/// المستخدم داس إلغاء.
class BackupCanceledException extends BackupException {
  const BackupCanceledException() : super('اتلغى');
}

/// أدوات التشفير: PBKDF2-HMAC-SHA256 للمفتاح، وAES-256-GCM للبيانات.
///
/// ليه PBKDF2 مش الرقم السري نفسه؟ لأن أي حد معاه الملف يقدر يجرّب باسوردات
/// بسرعة؛ PBKDF2 بيبطّأ كل تجربة (مئات الآلاف من دورات HMAC)، فالملف يبقى
/// محمي بالباسورد فعلاً مش بالاسم بس.
///
/// ليه GCM مش CBC؟ GCM بيضمن إن الملف ما اتعدّلش (tag)، فمحاولة تغيير بايت
/// واحدة بتفشل بدل ما تطلع بيانات مقلوبة من غير ما حد ياخد باله.
class BackupCrypto {
  BackupCrypto._();

  /// ٢١٠ ألف دورة: توصية OWASP لـPBKDF2-HMAC-SHA256. بتاخد ثانية تقريبًا
  /// على موبايل متوسط — مقبولة مرة واحدة عند النسخ والاستعادة.
  static const int defaultIterations = 210000;

  /// أقل عدد دورات بنقبله عند الاستعادة: ملف بيقول ١٠٠٠ دورة يبقى حد
  /// حاول يضعّف الحماية، وده تلاعب مش نسخة قديمة.
  static const int minIterations = 10000;

  static const int keyLength = 32;
  static const int saltLength = 16;
  static const int nonceLength = 12;
  static const int tagBits = 128;

  static final Random _rng = Random.secure();

  static Uint8List randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _rng.nextInt(256);
    }
    return out;
  }

  /// مفتاح ٢٥٦-بت من الباسورد والملح.
  ///
  /// الحساب هنا بنفس طريقة قفل التطبيق (`AppLockService`) بدل ما نضيف مكتبة
  /// تانية: نفس النتيجة، ونفس السلوك المختبر.
  static Uint8List deriveKey(
    String password,
    Uint8List salt, {
    int iterations = defaultIterations,
  }) {
    if (iterations < minIterations) {
      throw const CorruptBackupException('عدد دورات التشفير في الملف ضعيف');
    }
    final passwordBytes = utf8.encode(password);
    final hmac = Hmac(sha256, passwordBytes);
    final out = <int>[];
    var block = 1;
    while (out.length < keyLength) {
      final blockBytes = <int>[
        ...salt,
        (block >> 24) & 0xff,
        (block >> 16) & 0xff,
        (block >> 8) & 0xff,
        block & 0xff,
      ];
      var u = hmac.convert(blockBytes).bytes;
      final acc = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < acc.length; j++) {
          acc[j] ^= u[j];
        }
      }
      out.addAll(acc);
      block++;
    }
    return Uint8List.fromList(out.sublist(0, keyLength));
  }

  /// بصمة قصيرة من المفتاح، بتتحفظ في الهيدر.
  ///
  /// من غيرها مش ممكن نفرّق بين «الباسورد غلط» و«الملف تالف»: الاتنين
  /// بيفشلوا في نفس المكان (tag جي سي إم). البصمة دي مش بتسرّب المفتاح —
  /// HMAC بمفتاح مش معروف.
  static String keyCheck(Uint8List key) {
    final mac = Hmac(sha256, key).convert(utf8.encode('rsl-backup-check-v1'));
    return base64Encode(mac.bytes.sublist(0, 16));
  }

  static Uint8List encryptChunk({
    required Uint8List key,
    required Uint8List nonce,
    required Uint8List aad,
    required Uint8List plaintext,
  }) {
    final cipher = pc.GCMBlockCipher(pc.AESEngine())
      ..init(
        true,
        pc.AEADParameters(pc.KeyParameter(key), tagBits, nonce, aad),
      );
    return cipher.process(plaintext);
  }

  static Uint8List decryptChunk({
    required Uint8List key,
    required Uint8List nonce,
    required Uint8List aad,
    required Uint8List ciphertext,
  }) {
    final cipher = pc.GCMBlockCipher(pc.AESEngine())
      ..init(
        false,
        pc.AEADParameters(pc.KeyParameter(key), tagBits, nonce, aad),
      );
    try {
      return cipher.process(ciphertext);
    } catch (_) {
      throw const CorruptBackupException('جزء من الملف اتعدّل أو ناقص');
    }
  }
}
