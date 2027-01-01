/// تطبيع النص العربي للبحث — نسخة Dart من `public.ar_norm` الحية في القاعدة.
///
/// ليه نسخة محلية أصلًا؟ لأن نص البحث بيتم على الجهاز في مكانين:
///   - فلترة قايمة المحادثات (الاسم وآخر رسالة) — القايمة كلها في الذاكرة.
///   - نتايج البحث المحلية جوه المحادثة (الرسايل المحمّلة) اللي بتظهر فورًا
///     قبل ما السيرفر يرد.
///   - تظليل الكلمة المطابقة: لو التطبيع مختلف، النتيجة اللي جاية من السيرفر
///     بتظهر من غير تظليل والمستخدم بيحس إنها نتيجة غلط.
///
/// القواعد مطابقة لـ ar_norm (اتأكدت منها بالنداء على القاعدة):
///   أ إ آ ٱ → ا · ة → ه · ى → ي · ؤ → و · ئ → ي · تشكيل وتطويل بيتشالوا
///   واللاتيني بيصغّر.
///
/// وزيادة عليها حاجتين ar_norm مش بتعملهم:
///   - الأرقام العربية-الهندية (٠١٢٣٤٥٦٧٨٩) والفارسية (۰۱۲۳۴۵۶۷۸۹) بتتحوّل
///     لاتينية، فـ«٢٠٢٤» و«2024» و«۲۰۲۴» كلهم حاجة واحدة.
///   - محدِّدات الإيموجي (U+FE0F / U+FE0E) وعلامات الاتجاه الخفية بتتشال،
///     فـ«❤️» و«❤» بيدوّروا على بعض.
abstract final class ArText {
  const ArText._();

  /// يطبّع نص للمقارنة. النتيجة صغيرة الحجم وبدون فراغات زايدة.
  static String normalize(String input) {
    if (input.isEmpty) return input;
    return _writeNormalized(input, StringBuffer(), null, null);
  }

  /// نفس [normalize] بس بيسجّل مكان كل حرف في النص الأصلي، عشان التظليل
  /// يعرف يظلّل من غير ما يفترض إن النص المخزَّن مطبَّع أصلًا.
  static String _writeNormalized(
    String input,
    StringBuffer out,
    List<int>? startAt,
    List<int>? endAt,
  ) {
    var space = false;
    for (var i = 0; i < input.length;) {
      final unit = input.codeUnitAt(i);
      final pair = unit >= 0xD800 &&
          unit <= 0xDBFF &&
          i + 1 < input.length &&
          input.codeUnitAt(i + 1) >= 0xDC00 &&
          input.codeUnitAt(i + 1) <= 0xDFFF;
      final rune = pair
          ? 0x10000 +
              ((unit - 0xD800) << 10) +
              (input.codeUnitAt(i + 1) - 0xDC00)
          : unit;
      final width = pair ? 2 : 1;
      var c = rune;

      // تشكيل عربي، تطويل، وعلامات مش بتتكتب.
      final drop = (c >= 0x064B && c <= 0x065F) ||
          c == 0x0670 ||
          c == 0x0640 ||
          c == 0x06D6 ||
          c == 0xFE0E ||
          c == 0xFE0F ||
          c == 0x200E ||
          c == 0x200F ||
          c == 0x061C ||
          c == 0x202A ||
          c == 0x202B ||
          c == 0x202C ||
          c == 0x2066 ||
          c == 0x2067 ||
          c == 0x2068 ||
          c == 0x2069;
      if (drop) {
        i += width;
        continue;
      }

      if (c == 0x0622 || // آ
          c == 0x0623 || // أ
          c == 0x0625 || // إ
          c == 0x0671 || // ٱ
          c == 0x0672 ||
          c == 0x0673 ||
          c == 0x0675) {
        c = 0x0627; // ا
      } else if (c == 0x0629) {
        c = 0x0647; // ة → ه
      } else if (c == 0x0649) {
        c = 0x064A; // ى → ي
      } else if (c == 0x0624) {
        c = 0x0648; // ؤ → و
      } else if (c == 0x0626) {
        c = 0x064A; // ئ → ي
      } else if (c >= 0x0660 && c <= 0x0669) {
        c = 0x30 + (c - 0x0660); // ٠-٩
      } else if (c >= 0x06F0 && c <= 0x06F9) {
        c = 0x30 + (c - 0x06F0); // ۰-۹
      } else if (c >= 0x41 && c <= 0x5A) {
        c = c + 0x20; // لاتيني كبير → صغير
      }

      final isSpace = c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;
      if (isSpace) {
        // فراغات متكررة = فراغ واحد. الفراغ اللي في الأول بيتشال.
        if (space || out.isEmpty) {
          i += width;
          continue;
        }
        space = true;
      } else {
        space = false;
      }

      out.writeCharCode(c);
      startAt?.add(i);
      endAt?.add(i + width);
      i += width;
    }
    // الفراغ اللي في آخر النص مش جزء منه: «  a   b  » = «a b». لازم يتشال
    // من النص ومن خرايط الفهارس مع بعض، وإلا التظليل يزحف حرف.
    var text = out.toString();
    if (text.endsWith(' ')) {
      text = text.substring(0, text.length - 1);
      if (startAt != null && startAt.isNotEmpty) {
        startAt.removeLast();
        endAt?.removeLast();
      }
    }
    return text;
  }

  /// الصيغ اللي ممكن يكون النص متخزَّن بيها. `ar_norm` في القاعدة مش بتحوّل
  /// الأرقام، فالبحث عن «2024» لازم يدوّر كمان على «٢٠٢٤» و«۲۰۲۴»؛
  /// ونفس الحكاية مع الإيموجي اللي متخزَّن بمحدِّد شكله (❤️) واللي من غيره.
  ///
  /// الاستعلام العادي (حروف عربي بس) بيرجّع صيغة واحدة — مفيش أي نداء زايد.
  static List<String> queryVariants(String raw) {
    final base = raw.trim();
    if (base.isEmpty) return const <String>[];
    final variants = <String>{base};
    final digitForms = _digitForms(base);
    variants.addAll(digitForms);
    final plain = _withoutEmojiSelectors(base);
    if (plain != base) variants.add(plain);
    for (final form in digitForms) {
      final noSelectors = _withoutEmojiSelectors(form);
      if (noSelectors != form) variants.add(noSelectors);
    }
    // الحد الأدنى لطول الصيغة موجود عشان الاستعلام بحرف واحد ما يروحش
    // للسيرفر. الاستعلام اللي ملوش حروف ولا أرقام (إيموجي بس) بياخد كل
    // صيغه، وإلا «❤️» مش هتدوّر على «❤».
    final minLength =
        RegExp(r'[0-9A-Za-z\u0600-\u06FF]').hasMatch(base) ? 2 : 1;
    final out =
        variants.where((v) => v.trim().length >= minLength).toList()..sort();
    return out.isEmpty ? <String>[base] : out;
  }

  static List<String> _digitForms(String text) {
    final hasLatin = RegExp('[0-9]').hasMatch(text);
    final hasArabic = RegExp('[٠-٩]').hasMatch(text);
    final hasPersian = RegExp('[۰-۹]').hasMatch(text);
    if (!hasLatin && !hasArabic && !hasPersian) return const <String>[];
    final out = <String>{};
    if (!hasArabic) out.add(_mapDigits(text, 0x0660));
    if (!hasPersian) out.add(_mapDigits(text, 0x06F0));
    if (!hasLatin) out.add(_mapDigits(text, 0x30));
    return out.toList();
  }

  /// بيحوّل أرقام النص لشكل واحد: [base] = 0x30 لاتيني، 0x0660 عربي-هندي،
  /// 0x06F0 فارسي.
  static String _mapDigits(String text, int base) {
    final out = StringBuffer();
    for (final rune in text.runes) {
      var value = -1;
      if (rune >= 0x30 && rune <= 0x39) value = rune - 0x30;
      if (rune >= 0x0660 && rune <= 0x0669) value = rune - 0x0660;
      if (rune >= 0x06F0 && rune <= 0x06F9) value = rune - 0x06F0;
      if (value < 0) {
        out.writeCharCode(rune);
      } else {
        out.writeCharCode(base + value);
      }
    }
    return out.toString();
  }

  static String _withoutEmojiSelectors(String text) =>
      text.replaceAll('\uFE0F', '').replaceAll('\uFE0E', '');

  /// كل كلمات الاستعلام موجودة في النص (مش لازم بنفس الترتيب) — زي
  /// `plainto_tsquery` على السيرفر. الفراغات والتشكيل مش بتفرق.
  static bool matches(String text, String query) {
    final words = normalize(query).split(' ').where((w) => w.isNotEmpty);
    if (words.isEmpty) return true;
    final haystack = normalize(text);
    for (final word in words) {
      if (!haystack.contains(word)) return false;
    }
    return true;
  }

  /// أماكن الكلمة المطابقة في النص الأصلي (للتظليل).
  ///
  /// بيرجّع فهارس على [text] الأصلي، مش على المطبَّع، عشان التظليل يغطّي
  /// «أحمد» كاملة لما البحث يبقى «احمد».
  static List<ArMatch> matchesIn(String text, String query) {
    if (text.isEmpty) return const <ArMatch>[];
    final words = normalize(query).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const <ArMatch>[];
    final starts = <int>[];
    final ends = <int>[];
    final normalized = _writeNormalized(text, StringBuffer(), starts, ends);
    if (normalized.isEmpty) return const <ArMatch>[];

    final ranges = <ArMatch>[];
    for (final word in words) {
      var from = 0;
      while (true) {
        final hit = normalized.indexOf(word, from);
        if (hit < 0) break;
        final last = hit + word.length - 1;
        if (hit < starts.length && last < ends.length) {
          ranges.add(ArMatch(starts[hit], ends[last]));
        }
        from = hit + word.length;
      }
    }
    if (ranges.isEmpty) return const <ArMatch>[];
    ranges.sort((a, b) => a.start.compareTo(b.start));
    // دمج المتقاطعين عشان التظليل ما يتقسمش لأجزاء متداخلة.
    final merged = <ArMatch>[ranges.first];
    for (final range in ranges.skip(1)) {
      final last = merged.last;
      if (range.start <= last.end) {
        if (range.end > last.end) {
          merged[merged.length - 1] = ArMatch(last.start, range.end);
        }
      } else {
        merged.add(range);
      }
    }
    return merged;
  }
}

/// مقطع مطابق جوه نص: [start] شاملة و[end] غير شاملة.
class ArMatch {
  const ArMatch(this.start, this.end);

  final int start;
  final int end;
}
