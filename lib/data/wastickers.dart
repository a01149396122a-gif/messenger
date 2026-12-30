import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'sticker_import.dart';

/// استيراد حزم واتساب (`.wastickers`).
///
/// الملف ده zip فيه مانيفست + أيقونة الحزمة + ملفات الملصقات. الملف جاي من
/// تطبيق تاني مش من عندنا، فكل حاجة فيه بتتحقق هنا قبل أي رفع:
///
///   * الحجم الكلي والعدد: حد أقصى للبايتات اللي بتتفك، عشان ملف مضغوط
///     صغير (zip bomb) ما يبلعش الذاكرة.
///   * المسارات: ممنوع `..` أو `/` في الأول أو `\` — إحنا بنقرا من الذاكرة
///     مش بنفك على القرص، بس نفس القاعدة بتمنع أي التباس في الأسماء.
///   * التشفير وzip64: الاتنين مرفوضين برسالة واضحة بدل ما نفك ملف نصه.
///   * كل ملصق: البصمة (WebP) والحجم (٥١٢ ك.ب) والبعد (٥١٢ بكسل) — نفس
///     حدود الباكت في patch_023، فالرفض بيحصل قبل الشبكة.
///
/// اللي بيتحول (PNG/JPG) بياخد علامة `needsConversion` وبيتحول بعد كده في
/// [WastickersImportService]، لأن التحويل محتاج منصة (flutter_image_compress)
/// والملف ده نقي عشان الاختبارات تشتغل من غير منصة.

/// أقصى حجم لملف `.wastickers` نفسه (المضغوط). ٢٥ ميجا كفاية لحزمة ١٢٠
/// ملصق بحجم ٥١٢ ك.ب لكل واحد، وأي حاجة أكبر منها مش حزمة ملصقات.
const int wastickersMaxArchiveBytes = 25 * 1024 * 1024;

/// أقصى عدد مدخلات في الـzip. حزمة ١٢٠ ملصق + أيقونة + مانيفست = ١٢٢،
/// والباقي هامش للأيقونات والأصوات.
const int wastickersMaxEntries = 512;

/// أقصى مجموع بايتات بعد فك الضغط. ٤٨ ميجا = ١٢٠ ملصق × ٥١٢ ك.ب +
/// هامش؛ أي حاجة أكبر معناها ملف مضغوط بنسبة مبالغ فيها (bomb).
const int wastickersMaxUncompressedBytes = 48 * 1024 * 1024;

/// أقصى حجم لملف صورة خام (PNG/JPG) قبل التحويل. الحد ده مش حد الرفع —
/// هو بس بيمنع صورة ضخمة إنها تتقرا في الذاكرة كلها.
const int wastickersMaxSourceImageBytes = 8 * 1024 * 1024;

/// أسماء المانيفست المعروفة في الحزم اللي في السوق:
///   * `sticker_packs.json` — مانيفست واتساب (contents.json) زي ما بيطلع
///     من أدوات زي GIFDB.
///   * `manifest.json` — الاسم الشائع في حزم ستيكر ميكر.
///   * `contents.json` — نفس شكل واتساب الرسمي.
///   * `pack.json` — الشكل المسطّح (`name`/`author`/`tray`/`stickers`).
const List<String> wastickersManifestNames = <String>[
  'sticker_packs.json',
  'manifest.json',
  'contents.json',
  'pack.json',
];

/// المانيفست النصّي البديل: بعض الحزم (Sticker Maker Alpha 3) بتحط اسم
/// الحزمة والمؤلف في ملفين نصّيين بدل JSON.
const String wastickersTitleFile = 'title.txt';
const String wastickersAuthorFile = 'author.txt';

/// سبب رفض حزمة. كل سبب ليه رسالة عربية واحدة، والشاشة بتعرضها زي ما هي —
/// مش «حصل خطأ» ولا رفض صامت.
enum WastickersProblem {
  notZip,
  encrypted,
  zip64,
  tooManyEntries,
  tooLarge,
  unsafePath,
  noManifest,
  badManifest,
  emptyName,
  emptyAuthor,
  noTray,
  noStickers,
  tooManyStickers,
  stickerInvalid,
}

extension WastickersProblemText on WastickersProblem {
  String get arabic => switch (this) {
        WastickersProblem.notZip => 'الملف ده مش حزمة ملصقات (.wastickers).',
        WastickersProblem.encrypted =>
          'الحزمة مشفّرة بكلمة سر، ومقدرناش نقراها.',
        WastickersProblem.zip64 =>
          'الحزمة بصيغة zip64، والصيغة دي مش مدعومة.', // numerals-lint: ok (zip64 اسم صيغة)
        WastickersProblem.tooManyEntries =>
          'الحزمة فيها ملفات أكتر من المسموح.',
        WastickersProblem.tooLarge =>
          'الحزمة أكبر من المسموح بعد فك الضغط.',
        WastickersProblem.unsafePath =>
          'الحزمة فيها مسار ملف غير آمن.',
        WastickersProblem.noManifest =>
          'مفيش ملف بيانات (مانيفست) جوه الحزمة.',
        WastickersProblem.badManifest =>
          'بيانات الحزمة مش مقروءة أو ناقصة.',
        WastickersProblem.emptyName => 'اسم الحزمة فاضي.',
        WastickersProblem.emptyAuthor => 'اسم مؤلف الحزمة فاضي.',
        WastickersProblem.noTray => 'مفيش أيقونة للحزمة جوه الملف.',
        WastickersProblem.noStickers => 'الحزمة مفيهاش ملصقات.',
        WastickersProblem.tooManyStickers =>
          'الحزمة فيها ملصقات أكتر من المسموح.',
        WastickersProblem.stickerInvalid => 'فيه ملصق في الحزمة مرفوض.',
      };
}

/// رفض حزمة كاملة. [detail] بيقول أنهي ملف بالظبط وليه (بيتعرض تحت
/// الرسالة العامة عشان المستخدم يعرف يصلّح الحزمة).
class WastickersException implements Exception {
  const WastickersException(this.problem, {this.detail});

  final WastickersProblem problem;
  final String? detail;

  String get message =>
      detail == null ? problem.arabic : '${problem.arabic}\n$detail';

  @override
  String toString() => 'WastickersException(${problem.name}): $message';
}

/// نوع الصورة من البصمة، مش من الامتداد.
enum ImageKind { webp, png, jpeg, unknown }

/// ملصق واحد جوه الحزمة، بعد التحقق.
class WastickersSticker {
  const WastickersSticker({
    required this.sourceName,
    required this.bytes,
    required this.emojis,
    required this.needsConversion,
  });

  /// اسم الملف زي ما هو في المانيفست (بيستخدم في رسايل الرفض).
  final String sourceName;
  final Uint8List bytes;
  final List<String> emojis;

  /// PNG/JPG: لازم يتحول لـWebP قبل الرفع.
  final bool needsConversion;
}

/// حزمة كاملة مقروءة ومتحققة (لسه محتاجة تحويل/رفع).
class WastickersPack {
  const WastickersPack({
    required this.identifier,
    required this.name,
    required this.publisher,
    required this.trayName,
    required this.trayBytes,
    required this.trayNeedsConversion,
    required this.stickers,
  });

  final String identifier;
  final String name;
  final String publisher;
  final String trayName;
  final Uint8List trayBytes;
  final bool trayNeedsConversion;

  /// ترتيب الملصقات هو ترتيب المانيفست بالحرف — ده اللي بيتحول لعمود
  /// `stickers.position` في الآخر.
  final List<WastickersSticker> stickers;
}

/// بصمة الصورة: أول بايتات الملف.
ImageKind sniffImageKind(Uint8List bytes) {
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 && // R
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x46 && // F
      bytes[8] == 0x57 && // W
      bytes[9] == 0x45 && // E
      bytes[10] == 0x42 && // B
      bytes[11] == 0x50) {
    return ImageKind.webp;
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return ImageKind.png;
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return ImageKind.jpeg;
  }
  return ImageKind.unknown;
}

/// هل الملف ده zip64؟ بنبص على نهاية الـcentral directory: القيم
/// `0xFFFF` / `0xFFFFFFFF` في العدّاد أو الإزاحة معناها «شوف سجل zip64».
bool looksLikeZip64(Uint8List bytes) {
  final eocd = _endOfCentralDirectory(bytes);
  if (eocd < 0) return false;
  final data = ByteData.sublistView(bytes);
  final entries = data.getUint16(eocd + 10, Endian.little);
  final size = data.getUint32(eocd + 12, Endian.little);
  final offset = data.getUint32(eocd + 16, Endian.little);
  return entries == 0xFFFF || size == 0xFFFFFFFF || offset == 0xFFFFFFFF;
}

/// إزاحة سجل نهاية الـcentral directory، أو -1 لو مش موجود.
int _endOfCentralDirectory(Uint8List bytes) {
  final minStart = bytes.length - 65557 < 0 ? 0 : bytes.length - 65557;
  for (var i = bytes.length - 22; i >= minStart; i--) {
    if (bytes[i] == 0x50 &&
        bytes[i + 1] == 0x4B &&
        bytes[i + 2] == 0x05 &&
        bytes[i + 3] == 0x06) {
      return i;
    }
  }
  return -1;
}

/// هل الحزمة فيها أي مدخل مشفّر؟
///
/// بنمشي على سجلات الـcentral directory من إزاحتها المسجّلة في نهاية
/// الملف (مش بحث في البايتات كلها — البايتات المضغوطة ممكن تحتوي نفس
/// التسلسل بالصدفة). علامة التشفير هي البت ٠ في general purpose flags.
bool hasEncryptedEntries(Uint8List bytes) {
  final eocd = _endOfCentralDirectory(bytes);
  if (eocd < 0) return false;
  final data = ByteData.sublistView(bytes);
  final entries = data.getUint16(eocd + 10, Endian.little);
  var at = data.getUint32(eocd + 16, Endian.little);
  for (var i = 0; i < entries; i++) {
    if (at + 46 > bytes.length) return false;
    if (bytes[at] != 0x50 || bytes[at + 1] != 0x4B) return false;
    if (bytes[at + 2] != 0x01 || bytes[at + 3] != 0x02) return false;
    final flags = data.getUint16(at + 8, Endian.little);
    if ((flags & 0x01) != 0) return true;
    at += 46 +
        data.getUint16(at + 28, Endian.little) +
        data.getUint16(at + 30, Endian.little) +
        data.getUint16(at + 32, Endian.little);
  }
  return false;
}

/// مسار آمن جوه الحزمة: من غير `..` ولا `/` في الأول ولا `\` ولا حرف
/// محرك أقراص. إحنا مش بنكتب على القرص، بس الاسم بيوصل لمسار التخزين.
bool isSafeEntryName(String name) {
  if (name.isEmpty || name.length > 200) return false;
  if (name.startsWith('/') || name.startsWith('\\')) return false;
  if (name.contains('\\')) return false;
  if (name.contains(':')) return false;
  final segments = name.split('/');
  for (final segment in segments) {
    if (segment == '..') return false;
  }
  return true;
}

String _baseName(String path) {
  final slash = path.lastIndexOf('/');
  return slash < 0 ? path : path.substring(slash + 1);
}

String _lower(String value) => value.toLowerCase();

/// بيقرا حزمة `.wastickers` من بايتاتها.
///
/// بيرمي [WastickersException] بأول سبب بيقابله — مش بيرجع حزمة نص مقروءة.
WastickersPack readWastickers(Uint8List bytes) {
  if (bytes.length > wastickersMaxArchiveBytes) {
    throw const WastickersException(WastickersProblem.tooLarge);
  }
  if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
    throw const WastickersException(WastickersProblem.notZip);
  }
  if (looksLikeZip64(bytes)) {
    throw const WastickersException(WastickersProblem.zip64);
  }
  if (hasEncryptedEntries(bytes)) {
    throw const WastickersException(WastickersProblem.encrypted);
  }

  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes, verify: false);
  } on ArchivePasswordException {
    throw const WastickersException(WastickersProblem.encrypted);
  } on ArchiveException {
    throw const WastickersException(WastickersProblem.notZip);
  } catch (_) {
    throw const WastickersException(WastickersProblem.notZip);
  }

  final files = archive.files.where((f) => f.isFile).toList();
  if (files.length > wastickersMaxEntries) {
    throw const WastickersException(WastickersProblem.tooManyEntries);
  }

  var total = 0;
  final byLowerName = <String, ArchiveFile>{};
  for (final file in files) {
    if (!isSafeEntryName(file.name)) {
      throw WastickersException(
        WastickersProblem.unsafePath,
        detail: file.name,
      );
    }
    total += file.size;
    if (total > wastickersMaxUncompressedBytes) {
      throw const WastickersException(WastickersProblem.tooLarge);
    }
    byLowerName.putIfAbsent(_lower(file.name), () => file);
  }

  Uint8List read(ArchiveFile file) {
    final Uint8List? data;
    try {
      data = file.readBytes();
    } on ArchivePasswordException {
      throw const WastickersException(WastickersProblem.encrypted);
    } on ArchiveException {
      throw WastickersException(
        WastickersProblem.stickerInvalid,
        detail: file.name,
      );
    }
    if (data == null) {
      throw WastickersException(
        WastickersProblem.stickerInvalid,
        detail: file.name,
      );
    }
    return data;
  }

  /// البحث بالاسم الكامل الأول، وبعدين بأي ملف ليه نفس الاسم الأخير —
  /// بعض الحزم بتحط الملفات في مجلد فرعي والمانيفست بيشاور عليها باسمها.
  ArchiveFile? find(String rawName) {
    final name = rawName.replaceAll('\\', '/').trim();
    final exact = byLowerName[_lower(name)];
    if (exact != null) return exact;
    final base = _lower(_baseName(name));
    for (final file in files) {
      if (_lower(_baseName(file.name)) == base) return file;
    }
    return null;
  }

  final manifestFile = _manifestFile(files, byLowerName);
  if (manifestFile != null) {
    return _fromJsonManifest(
      manifest: read(manifestFile),
      manifestName: manifestFile.name,
      find: find,
      read: read,
    );
  }
  return _fromTextManifest(files: files, find: find, read: read);
}

ArchiveFile? _manifestFile(
  List<ArchiveFile> files,
  Map<String, ArchiveFile> byLowerName,
) {
  for (final wanted in wastickersManifestNames) {
    final exact = byLowerName[wanted];
    if (exact != null) return exact;
  }
  for (final file in files) {
    if (wastickersManifestNames.contains(_lower(_baseName(file.name)))) {
      return file;
    }
  }
  return null;
}

/// أول مفتاح موجود من مجموعة أسماء بديلة (الحزم مش متفقين على أسماء
/// الحقول، وده مش خطأ مننا).
Object? _pick(Map<String, Object?> map, List<String> keys) {
  for (final key in keys) {
    if (map.containsKey(key) && map[key] != null) return map[key];
  }
  return null;
}

String _text(Object? value) => value?.toString().trim() ?? '';

/// نص من ملف جوه الحزمة: من غير BOM.
///
/// بعض الأدوات بتكتب `title.txt` بـUTF-8 BOM، و`trim()` مش بتشيله — فاسم
/// الحزمة كان بيطلع فيه حرف خفي في أوله.
String _archiveText(Uint8List bytes) =>
    _text(utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', ''));

WastickersPack _fromJsonManifest({
  required Uint8List manifest,
  required String manifestName,
  required ArchiveFile? Function(String name) find,
  required Uint8List Function(ArchiveFile file) read,
}) {
  Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(manifest, allowMalformed: true));
  } catch (_) {
    throw WastickersException(
      WastickersProblem.badManifest,
      detail: manifestName,
    );
  }
  if (decoded is! Map) {
    throw WastickersException(
      WastickersProblem.badManifest,
      detail: manifestName,
    );
  }
  final root = Map<String, Object?>.from(decoded);

  // الشكل الرسمي: {"sticker_packs": [ {...} ]}. الملف الواحد = حزمة
  // واحدة، ولو فيه أكتر بناخد الأولى وبنقولها في التعليق هنا بدل ما
  // نرفض ملف فيه حزمتين.
  Map<String, Object?> pack = root;
  final packs = root['sticker_packs'];
  if (packs is List) {
    final first = packs.whereType<Map>().isEmpty
        ? null
        : packs.whereType<Map>().first;
    if (first == null) {
      throw WastickersException(
        WastickersProblem.badManifest,
        detail: manifestName,
      );
    }
    pack = Map<String, Object?>.from(first);
  }

  final name = _text(_pick(pack, <String>['name', 'pack_name', 'title']));
  if (name.isEmpty) {
    throw const WastickersException(WastickersProblem.emptyName);
  }
  final publisher = _text(_pick(
    pack,
    <String>['publisher', 'author', 'creator', 'publisher_name'],
  ));
  if (publisher.isEmpty) {
    throw const WastickersException(WastickersProblem.emptyAuthor);
  }
  // الحزم المتحركة بقت مقبولة: واتساب بيسمح للملصق المتحرك لحد ٥٠٠
  // كيلوبايت، والحد الثابت (١٠٠) بيتطبق على الثابت بس. الرفض هنا كان
  // بيرمي كل حزمة متحركة قبل حتى ما تتقرا ملصقاتها.

  final trayName = _text(_pick(
    pack,
    <String>['tray_image_file', 'tray', 'tray_icon', 'icon', 'tray_image'],
  ));
  if (trayName.isEmpty) {
    throw const WastickersException(WastickersProblem.noTray);
  }
  final trayFile = find(trayName);
  if (trayFile == null) {
    throw WastickersException(WastickersProblem.noTray, detail: trayName);
  }

  final rawStickers = _pick(pack, <String>['stickers', 'sticker_files']);
  if (rawStickers is! List || rawStickers.isEmpty) {
    throw const WastickersException(WastickersProblem.noStickers);
  }
  if (rawStickers.length > stickerMaxPackFiles) {
    throw const WastickersException(WastickersProblem.tooManyStickers);
  }

  final stickers = <WastickersSticker>[];
  for (final item in rawStickers) {
    String fileName;
    List<String> emojis = const <String>[];
    if (item is Map) {
      final entry = Map<String, Object?>.from(item);
      fileName = _text(_pick(entry, <String>[
        'image_file',
        'file',
        'image',
        'path',
        'name',
      ]));
      emojis = _emojis(entry['emojis']);
    } else {
      fileName = _text(item);
    }
    if (fileName.isEmpty) {
      throw const WastickersException(WastickersProblem.badManifest);
    }
    final file = find(fileName);
    if (file == null) {
      throw WastickersException(
        WastickersProblem.stickerInvalid,
        detail: 'ملف ناقص: $fileName',
      );
    }
    stickers.add(_sticker(fileName, read(file), emojis));
  }

  return WastickersPack(
    identifier: _text(_pick(pack, <String>['identifier', 'id'])),
    name: name,
    publisher: publisher,
    trayName: trayName,
    trayBytes: read(trayFile),
    trayNeedsConversion: sniffImageKind(read(trayFile)) != ImageKind.webp,
    stickers: stickers,
  );
}

/// المانيفست النصّي: `title.txt` و`author.txt`، والأيقونة هي الصورة اللي
/// اسمها بيبدأ بـ`tray`، والملصقات هي باقي الصور.
WastickersPack _fromTextManifest({
  required List<ArchiveFile> files,
  required ArchiveFile? Function(String name) find,
  required Uint8List Function(ArchiveFile file) read,
}) {
  final title = find(wastickersTitleFile);
  final author = find(wastickersAuthorFile);
  if (title == null || author == null) {
    throw const WastickersException(WastickersProblem.noManifest);
  }
  final name = _archiveText(read(title));
  if (name.isEmpty) {
    throw const WastickersException(WastickersProblem.emptyName);
  }
  final publisher = _archiveText(read(author));
  if (publisher.isEmpty) {
    throw const WastickersException(WastickersProblem.emptyAuthor);
  }

  final images = <ArchiveFile>[];
  for (final file in files) {
    final base = _lower(_baseName(file.name));
    if (base == wastickersTitleFile || base == wastickersAuthorFile) continue;
    if (!base.endsWith('.webp') &&
        !base.endsWith('.png') &&
        !base.endsWith('.jpg') &&
        !base.endsWith('.jpeg')) {
      continue;
    }
    images.add(file);
  }
  ArchiveFile? tray;
  for (final file in images) {
    if (_lower(_baseName(file.name)).startsWith('tray')) {
      tray = file;
      break;
    }
  }
  // مفيش ملف اسمه tray: بنعرف الأيقونة بأبعادها (٩٦×٩٦، أو صغيرة أوي
  // مقارنة بالملصق ٥١٢). من غير ده حزمة سليمة كان بيترفض اسمها «مفيش
  // أيقونة» لمجرد إن الأيقونة اسمها `icon.png`.
  tray ??= _trayBySize(images, read);
  if (tray == null) {
    throw const WastickersException(WastickersProblem.noTray);
  }
  final stickerFiles = images.where((f) => f != tray).toList()
    ..sort((a, b) => naturalCompare(_baseName(a.name), _baseName(b.name)));
  if (stickerFiles.isEmpty) {
    throw const WastickersException(WastickersProblem.noStickers);
  }
  if (stickerFiles.length > stickerMaxPackFiles) {
    throw const WastickersException(WastickersProblem.tooManyStickers);
  }

  return WastickersPack(
    identifier: '',
    name: name,
    publisher: publisher,
    trayName: tray.name,
    trayBytes: read(tray),
    trayNeedsConversion: sniffImageKind(read(tray)) != ImageKind.webp,
    stickers: <WastickersSticker>[
      for (final file in stickerFiles)
        _sticker(_baseName(file.name), read(file), const <String>[]),
    ],
  );
}

List<String> _emojis(Object? raw) {
  if (raw is List) {
    return <String>[
      for (final item in raw)
        if (_text(item).isNotEmpty) _text(item),
    ];
  }
  final text = _text(raw);
  if (text.isEmpty) return const <String>[];
  return text
      .split(RegExp(r'[\s,]+'))
      .where((part) => part.isNotEmpty)
      .toList();
}

/// ملصق واحد: النوع من البصمة، والحدود من نفس أرقام الباكت.
WastickersSticker _sticker(String name, Uint8List bytes, List<String> emojis) {
  final kind = sniffImageKind(bytes);
  if (kind == ImageKind.webp) {
    final check = validateSticker(bytes: bytes, size: bytes.length);
    if (!check.passed) {
      throw WastickersException(
        WastickersProblem.stickerInvalid,
        detail: '$name — ${check.reason!.arabic}',
      );
    }
    return WastickersSticker(
      sourceName: name,
      bytes: bytes,
      emojis: emojis,
      needsConversion: false,
    );
  }
  if (kind == ImageKind.png || kind == ImageKind.jpeg) {
    if (bytes.length > wastickersMaxSourceImageBytes) {
      throw WastickersException(
        WastickersProblem.stickerInvalid,
        detail: '$name — ${StickerRejectReason.tooLarge.arabic}',
      );
    }
    return WastickersSticker(
      sourceName: name,
      bytes: bytes,
      emojis: emojis,
      needsConversion: true,
    );
  }
  throw WastickersException(
    WastickersProblem.stickerInvalid,
    detail: '$name — ${StickerRejectReason.notWebp.arabic}',
  );
}

/// أقصى بعد للأيقونة لما نعرفها من المقاس مش من الاسم (زي أيقونات
/// الأدوات: ٩٦ أو ١٠٢ أو ١٩٢).
const int _trayMaxSide = 256;

/// أول صورة أبعادها ٩٦×٩٦، وإلا أصغر صورة بعدها ≤ [_trayMaxSide].
ArchiveFile? _trayBySize(
  List<ArchiveFile> images,
  Uint8List Function(ArchiveFile file) read,
) {
  ArchiveFile? smallest;
  var smallestSide = 1 << 30;
  for (final file in images) {
    final bytes = read(file);
    final size = _imageSide(bytes);
    if (size == null) continue;
    if (size == stickerTrayRequiredSide) return file;
    if (size <= _trayMaxSide && size < smallestSide) {
      smallest = file;
      smallestSide = size;
    }
  }
  return smallest;
}

/// الضلع الأكبر للصورة من هيدرها (WebP أو PNG)، من غير فك ترميز.
int? _imageSide(Uint8List bytes) {
  final webp = parseWebpHeader(bytes);
  if (webp != null) {
    return webp.width > webp.height ? webp.width : webp.height;
  }
  // PNG: توقيع ٨ بايت + طول + "IHDR" + العرض والطول (big-endian).
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[12] == 0x49 &&
      bytes[13] == 0x48 &&
      bytes[14] == 0x44 &&
      bytes[15] == 0x52) {
    final width = (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];
    final height = (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
    final side = width > height ? width : height;
    return side > 0 ? side : null;
  }
  return null;
}
