/// استيراد ملصقات من مجلد واتساب عن طريق SAF (Storage Access Framework).
///
/// ليه SAF ومش MediaStore ولا مسار ملف عادي:
///   * واتساب بيحط ملف `.nomedia` في مجلده، فـMediaStore بيرجّع صفر نتائج.
///   * `java.io.File` على `Android/media/<تطبيق تاني>` مش موثوق من أندرويد
///     ١١ — النظام نفسه بيغيّر السلوك بين إصدار وإصدار.
///   * SAF بيتجاوز الاتنين: المستخدم بيختار المجلد مرة واحدة، والصلاحية
///     بتفضل محفوظة (`takePersistableUriPermission`).
///
/// الملف ده نقي (مفيش نداءات منصة) عشان التجميع ومنع التكرار والترتيب
/// يتختبروا في `flutter test` من غير جهاز.
library;

import 'package:shared_preferences/shared_preferences.dart';

import '../../design/numerals.dart';
import '../sticker_import.dart';

/// ملف واحد جوه مجلد واتساب، زي ما الطبقة الأصلية رجّعته.
///
/// البيانات الوصفية (اسم الحزمة/المؤلف/الإيموجي) بتتقرا من الـEXIF اللي
/// واتساب بيكتبه جوه ملف الـWebP نفسه — من غيره المجلد عبارة عن ملصقات
/// مبعثرة بلا حزم.
class SafStickerFile {
  const SafStickerFile({
    required this.uri,
    required this.displayName,
    required this.sizeBytes,
    this.width,
    this.height,
    this.animated = false,
    this.contentHash,
    this.packId,
    this.packName,
    this.publisher,
    this.emojis = const <String>[],
    this.skipReason,
  });

  /// معرّف المستند في SAF (`content://…/document/…`).
  final String uri;

  /// اسم الملف زي ما هو (`STK-20261230-WA0001.webp`).
  final String displayName;
  final int sizeBytes;

  /// أبعاد مقروءة من هيدر الـWebP، مش من الاسم.
  final int? width;
  final int? height;
  final bool animated;

  /// بصمة SHA-256 للمحتوى، بتحسبها الطبقة الأصلية وهي بتقرا الملف.
  final String? contentHash;

  /// بيانات الحزمة من الـEXIF (null = ملف من غير بيانات، أو EXIF مش
  /// مقروء — وساعتها بيتحسب في حزمة «ملصقات مبعثرة»).
  final String? packId;
  final String? packName;
  final String? publisher;
  final List<String> emojis;

  /// سبب استبعاد الملف من الطبقة الأصلية (كبير أوي، مش صورة، مقروء
  /// ناقص). null معناها الملف سليم.
  final String? skipReason;

  /// أيقونة الحزمة: واتساب بيعرّفها ٩٦×٩٦، أو باسم بيبدأ بـ`tray`.
  bool get isTray {
    if (width == stickerTrayRequiredSide && height == stickerTrayRequiredSide) {
      return true;
    }
    return displayName.toLowerCase().startsWith('tray');
  }

  /// ملصق قابل للاستيراد: WebP فعلي، مش أيقونة، ومش مستبعد من الأصل.
  bool get isStickerFile {
    if (skipReason != null) return false;
    if (isTray) return false;
    return displayName.toLowerCase().endsWith('.webp');
  }

  factory SafStickerFile.fromMap(Map<Object?, Object?> map) {
    final rawEmojis = map['emojis'];
    var emojis = const <String>[];
    if (rawEmojis is List) {
      emojis = <String>[
        for (final item in rawEmojis)
          if (item != null && item.toString().trim().isNotEmpty)
            item.toString().trim(),
      ];
    } else if (rawEmojis is String && rawEmojis.trim().isNotEmpty) {
      emojis = rawEmojis
          .split(RegExp(r'[\s,]+'))
          .where((part) => part.isNotEmpty)
          .toList();
    }
    return SafStickerFile(
      uri: _text(map['uri']),
      displayName: _text(map['name']),
      sizeBytes: _int(map['size']) ?? 0,
      width: _int(map['width']),
      height: _int(map['height']),
      animated: map['animated'] == true,
      contentHash: _textOrNull(map['hash']),
      packId: _textOrNull(map['packId']),
      packName: _textOrNull(map['packName']),
      publisher: _textOrNull(map['publisher']),
      emojis: emojis,
      skipReason: _textOrNull(map['skipReason']),
    );
  }

  /// نسخة بالبيانات الوصفية اللي اتقرت من الـEXIF (بعد قراءة البايتات).
  SafStickerFile copyWith({
    String? packId,
    String? packName,
    String? publisher,
    List<String>? emojis,
    String? contentHash,
    String? skipReason,
  }) =>
      SafStickerFile(
        uri: uri,
        displayName: displayName,
        sizeBytes: sizeBytes,
        width: width,
        height: height,
        animated: animated,
        contentHash: contentHash ?? this.contentHash,
        packId: packId ?? this.packId,
        packName: packName ?? this.packName,
        publisher: publisher ?? this.publisher,
        emojis: emojis ?? this.emojis,
        skipReason: skipReason ?? this.skipReason,
      );

  static String _text(Object? value) => value?.toString().trim() ?? '';

  static String? _textOrNull(Object? value) {
    final text = _text(value);
    return text.isEmpty ? null : text;
  }

  static int? _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(_text(value));
  }
}

/// حزمة اتجمّعت من ملفات المجلد.
class SafPackGroup {
  const SafPackGroup({
    required this.id,
    required this.name,
    required this.publisher,
    required this.stickers,
    this.tray,
    this.duplicates = 0,
    this.skipped = 0,
  });

  /// معرّف ثابت: معرّف الحزمة من الـEXIF، أو `folder:<اسم المجلد>`.
  final String id;
  final String name;
  final String publisher;

  /// الملصقات اللي هتتستورد، بترتيب طبيعي (`sticker2` قبل `sticker10`).
  final List<SafStickerFile> stickers;

  /// أيقونة الحزمة لو فيه واحدة في المجلد (٩٦×٩٦).
  final SafStickerFile? tray;

  /// عدد الملفات اللي اتشالت لأن نفس محتواها اتستورد قبل كده.
  final int duplicates;

  /// عدد الملفات اللي اتشالت لأنها مش ملصقات صالحة.
  final int skipped;

  int get count => stickers.length;
  bool get isEmpty => stickers.isEmpty;

  /// هل الحزمة فيها ملصقات متحركة؟ (بيتعرض للمستخدم قبل الاستيراد).
  bool get hasAnimated => stickers.any((sticker) => sticker.animated);

  /// الوصف اللي تحت الاسم في القايمة.
  String get subtitle {
    final parts = <String>[stickerCountText(count)];
    if (hasAnimated) parts.add('فيه متحرك');
    if (duplicates > 0) parts.add('${Ar.number(duplicates)} مكرر اتشال');
    if (skipped > 0) parts.add('${Ar.number(skipped)} ملف اتجاهل');
    return parts.join(' · ');
  }
}

/// عدد الملصقات بالجمع العربي الصح.
///
/// «٦ ملصق» غلط: ٣–١٠ بياخدوا «ملصقات»، و١١+ بياخدوا المفرد. الأرقام
/// عربية-هندية زي باقي التطبيق.
String stickerCountText(int count) {
  if (count <= 0) return 'بدون ملصقات';
  if (count == 1) return 'ملصق واحد';
  if (count == 2) return 'ملصقان';
  if (count <= 10) return '${Ar.number(count)} ملصقات';
  return '${Ar.number(count)} ملصق';
}

/// عزل اتجاه الاسم اللاتيني جوه نص عربي (First Strong Isolate … Pop
/// Directional Isolate). من غيره اسم زي «WhatsApp Backup Excluded
/// Stickers» بيتقلب ويخلط علامات التنصيص حواليه.
String bidiIsolate(String text) => '\u2068$text\u2069';

/// اسم الحزمة الافتراضي للملصقات اللي ملهاش بيانات EXIF.
const String safScatteredPackName = 'ملصقات مبعثرة';

/// أقصى عدد ملفات بنقرا بايتاتها عشان نعرف بيانات حزمتها (الـEXIF) قبل
/// العرض. الحد بيمنع مجلد فيه آلاف الملفات من إنه يعلّق الشاشة، والباقي
/// بيتستورد عادي من غير بيانات حزمة.
const int safMaxMetadataReads = 500;

/// اسم المؤلف الافتراضي لما الـEXIF مش فيه ناشر.
const String safDefaultPublisher = 'واتساب';

/// بترتّب ملفات المجلد لحزم.
///
/// القواعد:
///   * ملف عنده `packId` → حزمة بالمعرّف ده، واسمها من الـEXIF.
///   * ملف من غير `packId` → حزمة واحدة اسمها اسم المجلد اللي اختاره
///     المستخدم (أو [safScatteredPackName] لو الاسم فاضي).
///   * أيقونة (٩٦×٩٦) مش بتتحسب ملصق، وبتتربط بحزمتها.
///   * نفس المحتوى (نفس الـhash) بيتحسب مرة واحدة — سواء اتكرر في نفس
///     المجلد أو كان مستورد قبل كده ([knownHashes]).
List<SafPackGroup> groupSafFiles(
  List<SafStickerFile> files, {
  required String folderName,
  Set<String> knownHashes = const <String>{},
}) {
  final seen = <String>{...knownHashes};
  final buckets = <String, _Bucket>{};
  final byPackId = <String, String>{};
  final cleanFolderName = normalizePackName(folderName);
  final fallbackName =
      cleanFolderName.isEmpty ? safScatteredPackName : cleanFolderName;

  for (final file in files) {
    final packId = file.packId?.trim() ?? '';
    // التجميع بالاسم + المؤلف الأول، **مش** بالمعرّف: بعض المكتبات
    // بتولّد `sticker-pack-id` عشوائي لكل ملصق، فالتجميع بالمعرّف كان
    // بيطلّع حزمة لكل ملصق. المعرّف بيتستخدم كتأكيد بس لما الاسم ناقص.
    final name = normalizePackName(file.packName ?? '');
    var key = name.isNotEmpty
        ? 'name:${name.toLowerCase()}|${normalizePackName(file.publisher ?? '').toLowerCase()}'
        : (packId.isEmpty ? '' : 'pack:$packId');
    // أيقونة الحزمة بتيجي من غير اسم حزمة أحيانًا: بترجع لحزمة نفس
    // المعرّف لو الحزمة اتفتحت من ملف تاني فيه الاسم.
    if (name.isEmpty && packId.isNotEmpty) {
      key = byPackId[packId] ?? key;
    }
    if (name.isNotEmpty && packId.isNotEmpty) {
      byPackId.putIfAbsent(packId, () => key);
    }
    final bucket = buckets.putIfAbsent(key, () => _Bucket(
          id: key.isEmpty ? 'folder:$fallbackName' : key,
          name: _groupName(file: file, packId: packId, fallback: fallbackName),
          publisher: _groupPublisher(file),
        ));

    if (file.skipReason != null) {
      bucket.skipped++;
      continue;
    }
    if (file.isTray) {
      bucket.tray ??= file;
      continue;
    }
    if (!file.isStickerFile) {
      bucket.skipped++;
      continue;
    }
    final hash = file.contentHash;
    if (hash != null && hash.isNotEmpty && !seen.add(hash)) {
      bucket.duplicates++;
      continue;
    }
    bucket.stickers.add(file);
  }

  final groups = <SafPackGroup>[];
  for (final bucket in buckets.values) {
    bucket.stickers.sort((a, b) => naturalCompare(a.displayName, b.displayName));
    groups.add(SafPackGroup(
      id: bucket.id,
      name: bucket.name,
      publisher: bucket.publisher,
      stickers: List<SafStickerFile>.unmodifiable(bucket.stickers),
      tray: bucket.tray,
      duplicates: bucket.duplicates,
      skipped: bucket.skipped,
    ));
  }
  groups.sort((a, b) => naturalCompare(a.name, b.name));
  return groups;
}

String _groupName({
  required SafStickerFile file,
  required String packId,
  required String fallback,
}) {
  if (packId.isEmpty) return fallback;
  final fromExif = normalizePackName(file.packName ?? '');
  if (fromExif.isNotEmpty) return fromExif;
  // حزمة من غير اسم: أول ٨ حروف من المعرّف أوضح من «حزمة» لوحدها،
  // والمستخدم يقدر يغيّر الاسم بعد كده من شاشة الحزمة.
  final short = packId.length > 8 ? packId.substring(0, 8) : packId;
  return 'حزمة $short';
}

String _groupPublisher(SafStickerFile file) {
  final fromExif = normalizePackName(file.publisher ?? '');
  return fromExif.isEmpty ? safDefaultPublisher : fromExif;
}

class _Bucket {
  _Bucket({required this.id, required this.name, required this.publisher});

  final String id;
  final String name;
  final String publisher;
  final List<SafStickerFile> stickers = <SafStickerFile>[];
  SafStickerFile? tray;
  int duplicates = 0;
  int skipped = 0;
}

/// سجل الملصقات اللي اتستوردت قبل كده (بالـhash).
///
/// الهدف: المستخدم اللي يختار نفس مجلد واتساب مرتين ما ياخدش نسختين من
/// كل ملصق. السجل محلي (على الجهاز) لأن ده اللي بيخص المستخدم نفسه.
abstract class StickerHashLedger {
  Future<Set<String>> knownHashes();

  Future<void> remember(Iterable<String> hashes);
}

/// تنفيذ السجل على `SharedPreferences`.
///
/// السقف مقصود: السجل ملف صغير بيتقرا مع كل فتح للشاشة، فمش معقول يكبر
/// بلا حد على جهاز استخدم التطبيق سنين. بنحتفظ بأحدث [maxEntries].
class PrefsStickerHashLedger implements StickerHashLedger {
  PrefsStickerHashLedger();

  static const String prefsKey = 'sticker_saf_import_hashes_v1';
  static const int maxEntries = 5000;

  @override
  Future<Set<String>> knownHashes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(prefsKey) ?? const <String>[]).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  @override
  Future<void> remember(Iterable<String> hashes) async {
    final incoming = hashes.where((hash) => hash.isNotEmpty).toList();
    if (incoming.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final merged = <String>[
        ...(prefs.getStringList(prefsKey) ?? const <String>[]),
      ];
      for (final hash in incoming) {
        if (!merged.contains(hash)) merged.add(hash);
      }
      final trimmed = merged.length <= maxEntries
          ? merged
          : merged.sublist(merged.length - maxEntries);
      await prefs.setStringList(prefsKey, trimmed);
    } catch (_) {
      // السجل مش حرج: أسوأ حالة إن ملصق مكرر يتستورد تاني.
    }
  }
}
