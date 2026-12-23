import 'dart:typed_data';

/// تجريد ميتاداتا الصور قبل الرفع — EXIF وGPS والنصوص والوقت.
///
/// ليه؟ صورة الكاميرا بتحمل معاها مكان التصوير (GPS) وموديل الجهاز ووقت
/// التصوير ورقم تسلسلي أحيانًا. الصور اللي بتعدّي من غير إعادة ترميز
/// (أصغر من حد الضغط، أو لما الناتج المضغوط يطلع أكبر من الأصل فيرجع
/// للأصل) كانت بتوصل للطرف التاني بكل ده. الملف ده بيشيله من البايتات
/// نفسها، من غير أي إعادة ترميز ومن غير فقدان جودة.
///
/// القاعدة اللي بيمشي عليها: **مفيش مسح أعمى**. كل صيغة ليها حاويات
/// معروفة، وبنشيل منها اللي فيه ميتاداتا بس، ونسيب أي حاجة ليها لازمة
/// للفك (SOF/DHT/DQT/SOS في JPEG، IHDR/IDAT في PNG، VP8/VP8L/ALPH في
/// WebP).
class ImageMetadataStripper {
  ImageMetadataStripper._();

  /// الصيغ اللي بنعرف نجرّدها. أي صيغة تانية (GIF مثلًا) بتعدي زي ما هي:
  /// مش عارفين نقرا حاوياتها، والمسح بالتخمين بيكسرها.
  static bool supports(String? mime) =>
      mime == 'image/jpeg' || mime == 'image/png' || mime == 'image/webp';

  /// بايتات من غير ميتاداتا، أو `null` لو مفيش حاجة اتشالت.
  ///
  /// `null` مش خطأ: معناه إن الملف نضيف أصلاً (أو صيغته مش مدعومة)،
  /// وساعتها اللي بينادي بيسيب الأصل زي ما هو من غير ما يكتب ملف جديد.
  static Uint8List? strip(Uint8List bytes) {
    if (isJpeg(bytes)) return stripJpeg(bytes);
    if (isPng(bytes)) return stripPng(bytes);
    if (isWebp(bytes)) return stripWebp(bytes);
    return null;
  }

  static bool isJpeg(Uint8List b) =>
      b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;

  static bool isPng(Uint8List b) {
    if (b.length < 8) return false;
    const List<int> sig = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    for (var i = 0; i < 8; i++) {
      if (b[i] != sig[i]) return false;
    }
    return true;
  }

  static bool isWebp(Uint8List b) {
    if (b.length < 12) return false;
    return b[0] == 0x52 && // R
        b[1] == 0x49 && // I
        b[2] == 0x46 && // F
        b[3] == 0x46 && // F
        b[8] == 0x57 && // W
        b[9] == 0x45 && // E
        b[10] == 0x42 && // B
        b[11] == 0x50; // P
  }

  // ───────────────────────────── JPEG ─────────────────────────────

  /// وسم الاتجاه في EXIF.
  static const int orientationTag = 0x0112;

  /// بايتات "Exif\0\0" في أول حمولة APP1.
  static const List<int> _exifMagic = <int>[0x45, 0x78, 0x69, 0x66, 0, 0];

  /// اتجاه EXIF (1–8) من بايتات JPEG كاملة، أو null لو مفيش.
  static int? jpegOrientation(Uint8List b) {
    if (!isJpeg(b)) return null;
    var offset = 2;
    while (offset + 4 <= b.length && offset < 131072) {
      if (b[offset] != 0xFF) return null;
      final int marker = b[offset + 1];
      if (marker == 0xDA) return null; // بداية بيانات الصورة
      if (marker == 0xD8 ||
          marker == 0x01 ||
          (marker >= 0xD0 && marker <= 0xD7)) {
        offset += 2;
        continue;
      }
      final int length = (b[offset + 2] << 8) | b[offset + 3];
      if (length < 2) return null;
      final int end = offset + 2 + length;
      if (end > b.length) return null;
      if (marker == 0xE1) {
        final int? found = orientationInExif(
          Uint8List.sublistView(b, offset + 4, end),
        );
        if (found != null) return found;
      }
      offset = end;
    }
    return null;
  }

  /// وسم 0x0112 من حمولة APP1 (بتبدأ بـ"Exif\0\0").
  static int? orientationInExif(Uint8List payload, [int start = 0]) {
    const int tiff = 6;
    final int base = start + tiff;
    if (payload.length < base + 8) return null;
    for (var i = 0; i < _exifMagic.length; i++) {
      if (payload[start + i] != _exifMagic[i]) return null;
    }
    final bool little = payload[base] == 0x49 && payload[base + 1] == 0x49;
    final bool big = payload[base] == 0x4D && payload[base + 1] == 0x4D;
    if (!little && !big) return null;
    int u16(int at) => little
        ? payload[at] | (payload[at + 1] << 8)
        : (payload[at] << 8) | payload[at + 1];
    int u32(int at) => little
        ? payload[at] |
            (payload[at + 1] << 8) |
            (payload[at + 2] << 16) |
            (payload[at + 3] << 24)
        : (payload[at] << 24) |
            (payload[at + 1] << 16) |
            (payload[at + 2] << 8) |
            payload[at + 3];
    final int ifd = base + u32(base + 4);
    if (ifd < 0 || ifd + 2 > payload.length) return null;
    final int count = u16(ifd);
    for (var i = 0; i < count; i++) {
      final int entry = ifd + 2 + i * 12;
      if (entry + 12 > payload.length) return null;
      if (u16(entry) == orientationTag) {
        final int value = u16(entry + 8);
        return value >= 1 && value <= 8 ? value : null;
      }
    }
    return null;
  }

  /// تجريد APP1–APP15 وCOM من JPEG مع الحفاظ على بايتات الصورة نفسها.
  ///
  /// **الاتجاه (0x0112) هو الفخ هنا:** مسح APP1 كله معناه مسح وسم الاتجاه،
  /// وصورة الكاميرا الطولية بتخرج نايمة على جنبها ٩٠° في أي عارض مش
  /// بيفكّها بنفس ترتيبنا. الحل: لو الاتجاه 1 أو مش موجود، بنشيل كل APP1.
  /// لو الاتجاه 2–8، بنستبدل أول APP1 بـAPP1 صغير جدًا (٣٦ بايت) فيه وسم
  /// الاتجاه بس — مفيش GPS ولا Make/Model ولا وقت ولا IFD تانية.
  ///
  /// ليه استبدال مش إعادة ترميز؟ إعادة الترميز بتخبز التدوير في البكسلات
  /// (حل صحيح برضه) بس بتكلّف: فك وترميز كامل لكل صورة صغيرة، وفقدان
  /// جودة، وحجم أكبر. الاستبدال بدون فقدان، وبيدخل في نفس مهلة الرفع،
  /// وبيحافظ على شكل الصورة عند أي عارض.
  static Uint8List? stripJpeg(Uint8List b) {
    if (!isJpeg(b)) return null;
    final int? orientation = jpegOrientation(b);
    final BytesBuilder out = BytesBuilder(copy: false);
    out.add(<int>[0xFF, 0xD8]);
    var offset = 2;
    var removed = 0;
    var wroteOrientation = false;
    while (offset + 1 < b.length) {
      if (b[offset] != 0xFF) return null; // تيار مش سليم: منلمسش حاجة
      final int marker = b[offset + 1];
      if (marker == 0xFF) {
        offset++; // بايت حشو قبل العلامة
        continue;
      }
      // علامات من غير طول.
      if (marker == 0x01 || marker == 0xD8 || (marker >= 0xD0 && marker <= 0xD7)) {
        out.add(Uint8List.sublistView(b, offset, offset + 2));
        offset += 2;
        continue;
      }
      if (marker == 0xD9) {
        out.add(Uint8List.sublistView(b, offset));
        break;
      }
      if (offset + 4 > b.length) return null;
      final int length = (b[offset + 2] << 8) | b[offset + 3];
      if (length < 2 || offset + 2 + length > b.length) return null;
      if (marker == 0xDA) {
        // SOS: اللي بعده بيانات الصورة المضغوطة (ممكن تحتوي 0xFF جوه
        // البايتات)، فبناخد الباقي زي ما هو.
        out.add(Uint8List.sublistView(b, offset));
        break;
      }
      final bool metadata =
          (marker >= 0xE1 && marker <= 0xEF) || marker == 0xFE;
      if (metadata) {
        removed++;
        final int payload = offset + 4;
        final int end = offset + 2 + length;
        final bool isExif = marker == 0xE1 &&
            end - payload >= _exifMagic.length &&
            _hasExifMagic(b, payload);
        if (isExif &&
            !wroteOrientation &&
            orientation != null &&
            orientation != 1) {
          out.add(_orientationSegment(orientation));
          wroteOrientation = true;
        }
        offset = end;
        continue;
      }
      out.add(Uint8List.sublistView(b, offset, offset + 2 + length));
      offset += 2 + length;
    }
    if (removed == 0) return null;
    return out.takeBytes();
  }

  static bool _hasExifMagic(Uint8List b, int at) {
    for (var i = 0; i < _exifMagic.length; i++) {
      if (b[at + i] != _exifMagic[i]) return false;
    }
    return true;
  }

  /// APP1 بحجم ٣٦ بايت: "Exif\0\0" + رأس TIFF + IFD0 فيه وسم اتجاه واحد.
  static Uint8List _orientationSegment(int orientation) {
    final Uint8List seg = Uint8List(36);
    var i = 0;
    void put(List<int> values) {
      for (final int v in values) {
        seg[i++] = v;
      }
    }

    // طول القطعة (بايتين): ٣٤ = ٢ (الطول نفسه) + ٣٢ (الحمولة).
    put(<int>[0xFF, 0xE1, 0x00, 0x22]);
    put(_exifMagic);
    // رأس TIFF بترتيب البايتات الكبير (MM).
    put(<int>[0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08]);
    // IFD0: عدد الإدخالات = 1.
    put(<int>[0x00, 0x01]);
    // إدخال واحد: الوسم، النوع SHORT (3)، العدد 1، القيمة.
    put(<int>[0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01]);
    put(<int>[0x00, orientation & 0xFF, 0x00, 0x00]);
    // مفيش IFD تانية.
    put(<int>[0x00, 0x00, 0x00, 0x00]);
    return seg;
  }

  // ───────────────────────────── PNG ─────────────────────────────

  /// الحاويات اللي بتحمل ميتاداتا في PNG.
  static const Set<String> _pngMetadataChunks = <String>{
    'eXIf', // EXIF (ومنه GPS)
    'tEXt', // نص
    'zTXt', // نص مضغوط
    'iTXt', // نص دولي (ومنه XML:com.adobe.xmp)
    'tIME', // وقت آخر تعديل
  };

  /// تجريد حاويات الميتاداتا من PNG.
  ///
  /// كل حاوية ليها CRC خاص بيها، وبنشيلها كاملة — الحاويات اللي بتفضل
  /// بايتاتها وCRC بتاعها زي ما هي، فمفيش إعادة حساب ولا خطر على الفك.
  static Uint8List? stripPng(Uint8List b) {
    if (!isPng(b)) return null;
    final BytesBuilder out = BytesBuilder(copy: false);
    out.add(Uint8List.sublistView(b, 0, 8));
    var offset = 8;
    var removed = 0;
    while (offset + 12 <= b.length) {
      final int length = (b[offset] << 24) |
          (b[offset + 1] << 16) |
          (b[offset + 2] << 8) |
          b[offset + 3];
      final int end = offset + 12 + length;
      if (length < 0 || end > b.length) return null; // حاوية مش سليمة
      final String type = String.fromCharCodes(b, offset + 4, offset + 8);
      if (_pngMetadataChunks.contains(type)) {
        removed++;
      } else {
        out.add(Uint8List.sublistView(b, offset, end));
      }
      offset = end;
      if (type == 'IEND') break;
    }
    if (offset < b.length) out.add(Uint8List.sublistView(b, offset));
    if (removed == 0) return null;
    return out.takeBytes();
  }

  // ───────────────────────────── WebP ─────────────────────────────

  /// بتّات VP8X: EXIF وXMP لازم يتصفّروا لما الحاويات بتتشال، وإلا
  /// المفكّ بيدوّر على حاوية مش موجودة.
  static const int _vp8xXmp = 0x04;
  static const int _vp8xExif = 0x08;

  /// تجريد حاويتَي EXIF وXMP من WebP، مع ظبط حجم RIFF وبتّات VP8X.
  ///
  /// حاويات WebP ليها طول فردي لازم يتظبط (الحشو لعدد زوجي)، وحجم RIFF
  /// في أول الملف بيحسب الملف كله — لو اتشالت حاوية من غير ما يتحدّث،
  /// الملف بيبقى تالف.
  static Uint8List? stripWebp(Uint8List b) {
    if (!isWebp(b)) return null;
    final BytesBuilder out = BytesBuilder(copy: false);
    out.add(Uint8List.sublistView(b, 0, 12)); // RIFF + الحجم (هيتكتب تحت) + WEBP
    var offset = 12;
    var removed = 0;
    var vp8xFlagsAt = -1;
    while (offset + 8 <= b.length) {
      final String fourcc = String.fromCharCodes(b, offset, offset + 4);
      final int size = b[offset + 4] |
          (b[offset + 5] << 8) |
          (b[offset + 6] << 16) |
          (b[offset + 7] << 24);
      if (size < 0 || offset + 8 + size > b.length) return null;
      // الحشو لعدد زوجي بيبقى موجود في الملفات السليمة، وممكن يغيب في
      // آخر حاوية — بناخد اللي موجود.
      final int padded = (size.isOdd && offset + 9 + size <= b.length)
          ? size + 1
          : size;
      if (fourcc == 'EXIF' || fourcc == 'XMP ') {
        removed++;
      } else {
        if (fourcc == 'VP8X') vp8xFlagsAt = out.length + 8;
        out.add(Uint8List.sublistView(b, offset, offset + 8 + padded));
      }
      offset += 8 + padded;
    }
    if (removed == 0) return null;
    final Uint8List result = out.takeBytes();
    if (vp8xFlagsAt >= 0 && vp8xFlagsAt < result.length) {
      result[vp8xFlagsAt] &= ~(_vp8xExif | _vp8xXmp);
    }
    final int riffSize = result.length - 8;
    result[4] = riffSize & 0xFF;
    result[5] = (riffSize >> 8) & 0xFF;
    result[6] = (riffSize >> 16) & 0xFF;
    result[7] = (riffSize >> 24) & 0xFF;
    return result;
  }
}
