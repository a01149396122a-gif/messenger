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
String wallpaperPresetLabel(ChatWallpaper wallpaper) =>
    switch (wallpaper.kind) {
      WallpaperKind.inherit => 'زي المحادثة',
      WallpaperKind.solid => 'لون واحد',
      WallpaperKind.gradient => 'تدرّج لونين',
      WallpaperKind.doodle => 'رسم',
      WallpaperKind.customLocal => 'صورة من عندك',
    };
