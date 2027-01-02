import 'dart:convert';

/// خلفية محادثة — اختيار شخصي لكل مستخدم، مش مشترك مع الطرف التاني.
///
/// الأنواع:
/// - [inherit]: مفيش اختيار → الافتراضي (أسود).
/// - [solid]: لون واحد.
/// - [gradient]: لونين.
/// - [doodle]: لون + نقاط خفيفة مرسومة (مفيش أصل صورة، فمفيش حجم زيادة).
/// - [customLocal]: صورة من معرض المستخدم — الصورة نفسها **مش** بتترفع،
///   اللي بيتخزن بصمة اسمها (`sha256`) والملف بيفضل على الجهاز.
class ChatWallpaper {
  const ChatWallpaper({
    required this.kind,
    this.colorA,
    this.colorB,
    this.sha256,
    this.dim = 0.45,
  });

  const ChatWallpaper.inherit() : this(kind: WallpaperKind.inherit);

  final WallpaperKind kind;

  /// ألوان بصيغة `#RRGGBB`.
  final String? colorA;
  final String? colorB;

  /// بصمة الصورة المحلية (customLocal بس).
  final String? sha256;

  /// تعتيم فوق الخلفية من 0 لـ 1 — عشان الفقاعات تفضل مقروءة.
  final double dim;

  bool get isInherit => kind == WallpaperKind.inherit;

  ChatWallpaper copyWith({
    WallpaperKind? kind,
    String? colorA,
    String? colorB,
    String? sha256,
    double? dim,
  }) =>
      ChatWallpaper(
        kind: kind ?? this.kind,
        colorA: colorA ?? this.colorA,
        colorB: colorB ?? this.colorB,
        sha256: sha256 ?? this.sha256,
        dim: dim ?? this.dim,
      );

  Map<String, dynamic>? toJson() {
    if (kind == WallpaperKind.inherit) return null;
    return <String, dynamic>{
      'kind': kind.name,
      if (colorA != null) 'colorA': colorA,
      if (colorB != null) 'colorB': colorB,
      if (sha256 != null) 'sha256': sha256,
      'dim': double.parse(dim.toStringAsFixed(2)),
    };
  }

  static ChatWallpaper fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ChatWallpaper.inherit();
    final kindName = json['kind'] as String?;
    final kind = WallpaperKind.values.firstWhere(
      (k) => k.name == kindName,
      orElse: () => WallpaperKind.inherit,
    );
    final dim = (json['dim'] as num?)?.toDouble() ?? 0.45;
    return ChatWallpaper(
      kind: kind,
      colorA: json['colorA'] as String?,
      colorB: json['colorB'] as String?,
      sha256: json['sha256'] as String?,
      dim: dim.clamp(0.0, 0.85).toDouble(),
    );
  }

  static ChatWallpaper? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ChatWallpaper &&
      other.kind == kind &&
      other.colorA == colorA &&
      other.colorB == colorB &&
      other.sha256 == sha256 &&
      other.dim == dim;

  @override
  int get hashCode => Object.hash(kind, colorA, colorB, sha256, dim);
}

enum WallpaperKind { inherit, solid, gradient, doodle, customLocal }

/// اسم الخلفية للعرض ولقارئ الشاشة — سواتش الخلفية لون من غير أي نص.
///
/// **اسم اللون جزء من الاسم عن قصد.** قبل كده كل السواتشات المصمتة كانت
/// بتتسمى «لون واحد» وكل التدرّجات «تدرّج لونين»، فقارئ الشاشة بيقرا ست
/// أزرار بنفس الاسم بالحرف والمستخدم مش قادر يفرّق بينهم. الاسم دلوقتي
/// مشتق من اللون نفسه (`_colorName`)، فأي بريست جديد بياخد اسمه تلقائي.
/// أسماء بريستات الخلفية بلونها.
///
/// الأسماء مكتوبة صريحة مش مشتقة بالكامل: الباليتة الفاتحة ألوانها كلها
/// بيج/أوف وايت بفروق صغيرة، والاشتقاق الآلي بيطلّع نفس الاسم لأكتر من
/// سواتش (وده بالظبط العيب اللي بنصلحه). اللي مش في الجدول بياخد اسم
/// مشتق من لونه، فأي بريست جديد لسه بياخد اسم.
const Map<String, String> kWallpaperColorNames = <String, String>{
  // غامق
  '#0B0E11': 'أسود',
  '#101820': 'كحلي غامق',
  '#141018': 'بنفسجي غامق',
  '#0E1A14': 'أخضر غامق',
  '#1A1410': 'بني غامق',
  '#072229': 'تركواز غامق',
  // فاتح
  '#EFEAE2': 'بيج دافي',
  '#E7F0EC': 'أخضر باهت',
  '#F3EDE4': 'بيج فاتح',
  '#EAF1F6': 'لبني فاتح',
  '#F6F1E7': 'أوف وايت',
  '#DCE9E2': 'أخضر فاتح',
};

String _nameOf(String? hex) {
  final String key = (hex ?? '').toUpperCase().trim();
  return kWallpaperColorNames[key] ?? _colorName(hex);
}

String wallpaperPresetLabel(ChatWallpaper wallpaper) {
  final String a = _nameOf(wallpaper.colorA);
  return switch (wallpaper.kind) {
    WallpaperKind.inherit => 'زي المحادثة',
    WallpaperKind.solid => 'لون $a',
    WallpaperKind.gradient =>
      'تدرّج $a و${_nameOf(wallpaper.colorB ?? wallpaper.colorA)}',
    WallpaperKind.doodle => 'رسم $a',
    WallpaperKind.customLocal => 'صورة من عندك',
  };
}

/// اسم عربي تقريبي للون من قيمة `#RRGGBB`.
///
/// تقريبي مش دقيق: الغرض إن قارئ الشاشة يفرّق بين الأزرار، مش تعريف اللون.
/// العتبات مبنية على HSL: الإضاءة أولًا (أسود/رمادي/أبيض)، وبعدين زاوية
/// الصبغة بتحدد العيلة.
String _colorName(String? hex) {
  final String value = (hex ?? '').replaceAll('#', '').trim();
  if (value.length != 6) return 'غامق';
  final int? rgb = int.tryParse(value, radix: 16);
  if (rgb == null) return 'غامق';
  final double r = ((rgb >> 16) & 0xFF) / 255.0;
  final double g = ((rgb >> 8) & 0xFF) / 255.0;
  final double b = (rgb & 0xFF) / 255.0;
  final double maxC = [r, g, b].reduce((double x, double y) => x > y ? x : y);
  final double minC = [r, g, b].reduce((double x, double y) => x < y ? x : y);
  final double light = (maxC + minC) / 2;
  final double delta = maxC - minC;
  if (delta < 0.06) {
    if (light < 0.18) return 'أسود';
    if (light < 0.45) return 'رمادي غامق';
    if (light < 0.75) return 'رمادي';
    return 'أبيض';
  }
  double hue;
  if (maxC == r) {
    hue = 60 * (((g - b) / delta) % 6);
  } else if (maxC == g) {
    hue = 60 * (((b - r) / delta) + 2);
  } else {
    hue = 60 * (((r - g) / delta) + 4);
  }
  if (hue < 0) hue += 360;
  final String family = hue < 15 || hue >= 345
      ? 'أحمر'
      : hue < 40
          ? 'بني'
          : hue < 65
              ? 'برتقالي'
              : hue < 90
                  ? 'أصفر'
                  : hue < 150
                      ? 'أخضر'
                      : hue < 190
                          ? 'تركواز'
                          : hue < 240
                              ? 'أزرق'
                              : hue < 270
                                  ? 'كحلي'
                                  : hue < 320
                                      ? 'بنفسجي'
                                      : 'وردي';
  // الأسود المائل: الباليتة الغامقة ألوانها إضاءتها واطية جدًا، فاسم العيلة
  // لوحده بيوهم إنها فاتحة.
  return light < 0.18 ? 'أسود مائل ل$family' : family;
}
