import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import '../../design/numerals.dart';
import '../../theme/owner_console_tokens.dart';
import 'wcag_contrast.dart';

/// أسماء أقسام `payload` في `public.app_remote_config`.
///
/// دي الأسماء الحقيقية اللي في الصف الافتراضي بتاع
/// `supabase/patch_128_remote_config_admin.sql` — مفيش اسم مخترع هنا.
abstract final class RemoteConfigSections {
  static const String maintenance = 'maintenance';
  static const String versionGate = 'version_gate';
  static const String branding = 'branding';
  static const String limits = 'limits';
  static const String flags = 'flags';
  static const String rollouts = 'rollouts';

  /// مفتاح زايد في الـpayload، مش عمود جديد.
  ///
  /// patch_128 بيقول صريح إن `app_announcements` **مش** في الباتش، ومفيش
  /// جدول إعلانات في القاعدة. فالإعلان بيتحفظ جوه الصف الوحيد اللي موجود،
  /// وده نفس المكان اللي التطبيق بيقرا منه أي إعداد عن بُعد.
  static const String announcement = 'announcement';
}

/// مفاتيح الأقسام اللي بنحررها، عشان دمج الـpayload يبقى صريح.
const List<String> _ownedSections = <String>[
  RemoteConfigSections.maintenance,
  RemoteConfigSections.versionGate,
  RemoteConfigSections.branding,
  RemoteConfigSections.limits,
  RemoteConfigSections.flags,
  RemoteConfigSections.rollouts,
  RemoteConfigSections.announcement,
];

// ---------------------------------------------------------------
// قراءة صف app_remote_config
// ---------------------------------------------------------------

/// صف `app_remote_config` كما هو: النسخة + الـpayload الخام.
///
/// الـpayload الخام بيتسيب زي ما هو (بكل مفتاح مش بنحرره) عشان الحفظ ميمسحش
/// إعدادات حد تاني ضافها بعد ما الباتش ده نزل.
@immutable
class RemoteConfigSnapshot {
  const RemoteConfigSnapshot({required this.version, required this.payload});

  static const RemoteConfigSnapshot empty = RemoteConfigSnapshot(
    version: 0,
    payload: <String, dynamic>{},
  );

  /// `config_version` — السيرفر بيزوّده لوحده مع كل تعديل (trigger)،
  /// فالعميل بيقراه ومش بيكتبه.
  final int version;

  final Map<String, dynamic> payload;

  factory RemoteConfigSnapshot.fromRow(Map<String, dynamic> row) {
    final Object? raw = row['payload'];
    return RemoteConfigSnapshot(
      version: _asInt(row['config_version'], 0),
      payload: raw is Map ? _stringKeyed(raw) : const <String, dynamic>{},
    );
  }

  Map<String, dynamic> section(String key) {
    final Object? raw = payload[key];
    return raw is Map ? _stringKeyed(raw) : const <String, dynamic>{};
  }

  String _text(String sectionKey, String key, String fallback) =>
      _asString(section(sectionKey)[key], fallback);

  int _number(String sectionKey, String key, int fallback) =>
      _asInt(section(sectionKey)[key], fallback);

  // وضع الصيانة
  bool get maintenanceEnabled =>
      _asBool(section(RemoteConfigSections.maintenance)['enabled'], false);
  String get maintenanceMessageAr =>
      _text(RemoteConfigSections.maintenance, 'message_ar', '');

  // بوابة الإصدارات
  int get minBuild => _number(
    RemoteConfigSections.versionGate,
    'min_build',
    OwnerConsoleTokens.fallbackMinBuild,
  );
  int get latestBuild => _number(
    RemoteConfigSections.versionGate,
    'latest_build',
    OwnerConsoleTokens.fallbackLatestBuild,
  );
  String get updateUrl =>
      _text(RemoteConfigSections.versionGate, 'update_url', '');
  String get updateMessageAr =>
      _text(RemoteConfigSections.versionGate, 'message_ar', '');

  // الهوية
  String get appTitle => _text(RemoteConfigSections.branding, 'app_title', '');
  String get developerName =>
      _text(RemoteConfigSections.branding, 'developer_name', '');
  String get supportWhatsapp =>
      _text(RemoteConfigSections.branding, 'support_whatsapp', '');
  String get accentHex => _text(
    RemoteConfigSections.branding,
    'accent_hex',
    OwnerConsoleTokens.fallbackAccentHex,
  );
  String get goldHex => _text(RemoteConfigSections.branding, 'gold_hex', '');
  String get heroBannerUrl =>
      _text(RemoteConfigSections.branding, 'hero_banner_url', '');
  int get heroBannerVersion =>
      _number(RemoteConfigSections.branding, 'hero_banner_version', 0);
  String get chatWallpaperUrl =>
      _text(RemoteConfigSections.branding, 'chat_wallpaper_url', '');
  int get chatWallpaperVersion =>
      _number(RemoteConfigSections.branding, 'chat_wallpaper_version', 0);
  String get splashOverlayUrl =>
      _text(RemoteConfigSections.branding, 'splash_overlay_url', '');
  int get splashOverlayVersion =>
      _number(RemoteConfigSections.branding, 'splash_overlay_version', 0);

  // الحدود التشغيلية
  int get maxVoiceSeconds => _number(
    RemoteConfigSections.limits,
    'max_voice_seconds',
    OwnerConsoleTokens.fallbackMaxVoiceSec,
  );
  int get maxMediaMb => _number(
    RemoteConfigSections.limits,
    'max_media_mb',
    OwnerConsoleTokens.fallbackMaxMediaMb,
  );
  int get editWindowSeconds => _number(
    RemoteConfigSections.limits,
    'edit_window_seconds',
    OwnerConsoleTokens.fallbackEditWindowSec,
  );
  int get deleteEveryoneSeconds => _number(
    RemoteConfigSections.limits,
    'delete_everyone_seconds',
    OwnerConsoleTokens.fallbackDeleteWindowSec,
  );

  // المفاتيح
  Map<String, bool> get flags {
    final Map<String, dynamic> raw = section(RemoteConfigSections.flags);
    return <String, bool>{
      for (final MapEntry<String, dynamic> entry in raw.entries)
        entry.key: _asBool(entry.value, true),
    };
  }

  bool flagValue(String key) => _asBool(
    section(RemoteConfigSections.flags)[key],
    true,
  );

  // الإطلاق التدريجي
  Map<String, int> get rollouts {
    final Map<String, dynamic> raw = section(RemoteConfigSections.rollouts);
    return <String, int>{
      for (final MapEntry<String, dynamic> entry in raw.entries)
        entry.key: _clampPercent(_asInt(entry.value, 0)),
    };
  }

  // الإعلان
  AnnouncementInput get announcement =>
      AnnouncementInput.fromSection(section(RemoteConfigSections.announcement));
}

// ---------------------------------------------------------------
// الإعلان
// ---------------------------------------------------------------

/// لافتة إعلان واحدة، جوه `payload.announcement`.
@immutable
class AnnouncementInput {
  const AnnouncementInput({
    required this.enabled,
    required this.titleAr,
    required this.bodyAr,
    required this.imageUrl,
    required this.actionLabelAr,
    required this.actionDeepLink,
    required this.startsAt,
    required this.endsAt,
    required this.dismissible,
  });

  static const AnnouncementInput empty = AnnouncementInput(
    enabled: false,
    titleAr: '',
    bodyAr: '',
    imageUrl: '',
    actionLabelAr: '',
    actionDeepLink: '',
    startsAt: null,
    endsAt: null,
    dismissible: true,
  );

  final bool enabled;
  final String titleAr;
  final String bodyAr;
  final String imageUrl;
  final String actionLabelAr;
  final String actionDeepLink;

  /// بداية العرض ونهايته. الاتنين UTC في الـpayload، وبيعرضوا بتوقيت الجهاز.
  final DateTime? startsAt;
  final DateTime? endsAt;
  final bool dismissible;

  factory AnnouncementInput.fromSection(Map<String, dynamic> section) {
    if (section.isEmpty) return empty;
    return AnnouncementInput(
      enabled: _asBool(section['enabled'], false),
      titleAr: _asString(section['title_ar'], ''),
      bodyAr: _asString(section['body_ar'], ''),
      imageUrl: _asString(section['image_url'], ''),
      actionLabelAr: _asString(section['action_label_ar'], ''),
      actionDeepLink: _asString(section['action_deep_link'], ''),
      startsAt: _asDateTime(section['starts_at']),
      endsAt: _asDateTime(section['ends_at']),
      dismissible: _asBool(section['dismissible'], true),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enabled': enabled,
    'title_ar': titleAr,
    'body_ar': bodyAr,
    'image_url': imageUrl,
    'action_label_ar': actionLabelAr,
    'action_deep_link': actionDeepLink,
    'starts_at': startsAt?.toUtc().toIso8601String(),
    'ends_at': endsAt?.toUtc().toIso8601String(),
    'dismissible': dismissible,
  };
}

// ---------------------------------------------------------------
// اللي المالك حرّره في الشاشة
// ---------------------------------------------------------------

/// كل قيمة الشاشة بتحررها، مجمّعة في كائن واحد.
///
/// الشاشة بتبني الكائن ده من حقولها، و[checkRemoteConfigInput] بتفحصه،
/// و[buildRemoteConfigPayload] بتحوّله لـpayload. المنطق كله هنا عشان
/// يتفحص من غير ويدجت.
@immutable
class RemoteConfigInput {
  const RemoteConfigInput({
    required this.maintenanceEnabled,
    required this.maintenanceMessageAr,
    required this.minBuild,
    required this.latestBuild,
    required this.updateUrl,
    required this.updateMessageAr,
    required this.appTitle,
    required this.developerName,
    required this.supportWhatsapp,
    required this.accentHex,
    required this.goldHex,
    required this.heroBannerUrl,
    required this.chatWallpaperUrl,
    required this.splashOverlayUrl,
    required this.maxVoiceSeconds,
    required this.maxMediaMb,
    required this.editWindowSeconds,
    required this.deleteEveryoneSeconds,
    required this.flags,
    required this.rollouts,
    required this.announcement,
  });

  final bool maintenanceEnabled;
  final String maintenanceMessageAr;

  final int minBuild;
  final int latestBuild;
  final String updateUrl;
  final String updateMessageAr;

  final String appTitle;
  final String developerName;
  final String supportWhatsapp;
  final String accentHex;
  final String goldHex;
  final String heroBannerUrl;
  final String chatWallpaperUrl;
  final String splashOverlayUrl;

  final int maxVoiceSeconds;
  final int maxMediaMb;
  final int editWindowSeconds;
  final int deleteEveryoneSeconds;

  final Map<String, bool> flags;
  final Map<String, int> rollouts;
  final AnnouncementInput announcement;

  RemoteConfigInput copyWith({String? accentHex, String? goldHex}) =>
      RemoteConfigInput(
        maintenanceEnabled: maintenanceEnabled,
        maintenanceMessageAr: maintenanceMessageAr,
        minBuild: minBuild,
        latestBuild: latestBuild,
        updateUrl: updateUrl,
        updateMessageAr: updateMessageAr,
        appTitle: appTitle,
        developerName: developerName,
        supportWhatsapp: supportWhatsapp,
        accentHex: accentHex ?? this.accentHex,
        goldHex: goldHex ?? this.goldHex,
        heroBannerUrl: heroBannerUrl,
        chatWallpaperUrl: chatWallpaperUrl,
        splashOverlayUrl: splashOverlayUrl,
        maxVoiceSeconds: maxVoiceSeconds,
        maxMediaMb: maxMediaMb,
        editWindowSeconds: editWindowSeconds,
        deleteEveryoneSeconds: deleteEveryoneSeconds,
        flags: flags,
        rollouts: rollouts,
        announcement: announcement,
      );
}

// ---------------------------------------------------------------
// الفحص
// ---------------------------------------------------------------

/// نتيجة فحص الإدخال.
///
/// [blockers] بتمنع الحفظ خالص. [notices] حاجات اتطبّقت على [input] وبس
/// (زي الرجوع للسيان) وبتتعرض للمالك بعد الحفظ.
@immutable
class RemoteConfigCheck {
  const RemoteConfigCheck({
    required this.input,
    required this.blockers,
    required this.notices,
  });

  final RemoteConfigInput input;
  final List<String> blockers;
  final List<String> notices;

  bool get canSave => blockers.isEmpty;
}

/// بيفحص الإدخال قبل أي كتابة على السيرفر.
///
/// القاعدة الحاكمة: أي حاجة ممكن تقفل التطبيق على الناس بتمنع الحفظ، مش
/// بتتحوّل لتحذير. اللي بيتصلّح لوحده (اللون الضعيف ← السيان) بيتصلّح
/// وبيتقال.
RemoteConfigCheck checkRemoteConfigInput(RemoteConfigInput input) {
  final List<String> blockers = <String>[];
  final List<String> notices = <String>[];
  RemoteConfigInput effective = input;

  // 1) min_build أعلى من latest_build = قفل كامل.
  //    التطبيق بيقارن رقم بنائه بالـmin، ولو الـmin أعلى من آخر إصدار
  //    موجود، مفيش إصدار يقدر يعدّي البوابة: كل المستخدمين بيقفوا على شاشة
  //    «حدّث التطبيق» ومفيش تحديث ينزّلوه. الحفظ بيتوقف هنا.
  if (input.minBuild > input.latestBuild) {
    blockers.add(
      'مش هينفع نحفظ: «أقل إصدار مسموح» (${Ar.number(input.minBuild)}) '
      'أكبر من «آخر إصدار» (${Ar.number(input.latestBuild)}). '
      'معنى كده إن كل مستخدم هيتقفل برّه التطبيق ومفيش نسخة ينزّلها، '
      'لأن التطبيق بيطلب تحديث لرقم لسه مش موجود. خلّي الأقل أصغر من '
      'أو يساوي آخر إصدار.',
    );
  }

  // نصوص جاهزة: الأرقام كلها بتمر على Ar، فمفيش رقم لاتيني في نص عربي.
  String ratioText(double ratio) =>
      Ar.digits('${ratio.toStringAsFixed(2)}:1');
  final String minContrastText = Ar.digits(
    OwnerConsoleTokens.minContrast.toStringAsFixed(1),
  );

  // 2) لون الأكسنت: فحص تباين حي على خلفية OLED.
  final Color? accent = parseHexColor(input.accentHex);
  if (accent == null) {
    blockers.add('لون الأكسنت لازم يكون بالشكل #RRGGBB.');
  } else {
    final double ratio = contrastOnOled(accent);
    if (ratio < OwnerConsoleTokens.minContrast) {
      effective = effective.copyWith(
        accentHex: OwnerConsoleTokens.fallbackAccentHex,
      );
      notices.add(
        'لون الأكسنت ${input.accentHex.toUpperCase()} تباينه '
        '${ratioText(ratio)} على خلفية OLED — أقل من '
        '${minContrastText} للمقروئية. '
        'اترفض، واتحفظ السيان الافتراضي '
        '${OwnerConsoleTokens.fallbackAccentHex} مكانه.',
      );
    }
  }

  // 3) اللون الذهبي: نفس الفحص، بس من غير تبديل تلقائي — الذهبي جزء من
  //    الهوية، وتبديله بسيان من غير ما المالك يختار أغيّر الشكل من وراه.
  final String goldHex = input.goldHex.trim();
  if (goldHex.isNotEmpty) {
    final Color? gold = parseHexColor(goldHex);
    if (gold == null) {
      blockers.add('اللون الذهبي لازم يكون بالشكل #RRGGBB.');
    } else {
      final double ratio = contrastOnOled(gold);
      if (ratio < OwnerConsoleTokens.minContrast) {
        blockers.add(
          'اللون الذهبي $goldHex تباينه '
          '${ratioText(ratio)} على خلفية OLED — أقل من '
          '${minContrastText} للمقروئية. '
          'اختار درجة أفتح شوية، أو سيبه فاضي عشان يفضل زي ما هو.',
        );
      }
    }
  }

  // 4) الروابط: https أو فاضي.
  final Map<String, String> urls = <String, String>{
    'رابط التحديث': input.updateUrl,
    'صورة البانر': input.heroBannerUrl,
    'خلفية المحادثات': input.chatWallpaperUrl,
    'صورة شاشة البداية': input.splashOverlayUrl,
    'صورة الإعلان': input.announcement.imageUrl,
  };
  for (final MapEntry<String, String> entry in urls.entries) {
    if (!_isHttpsOrEmpty(entry.value)) {
      blockers.add('${entry.key} لازم يبدأ بـhttps:// أو يفضل فاضي.');
    }
  }

  // 5) الإعلان: لو شغّال لازم يبقى له عنوان ونص، والنهاية بعد البداية.
  final AnnouncementInput announcement = input.announcement;
  if (announcement.enabled) {
    if (announcement.titleAr.trim().isEmpty ||
        announcement.bodyAr.trim().isEmpty) {
      blockers.add('الإعلان شغّال من غير عنوان أو نص — اكتب الاتنين أو اقفله.');
    }
    final DateTime? startsAt = announcement.startsAt;
    final DateTime? endsAt = announcement.endsAt;
    if (startsAt != null &&
        endsAt != null &&
        !endsAt.isAfter(startsAt)) {
      blockers.add(
        'نهاية الإعلان قبل بدايته. الإعلان كده مش هيظهر ولا ثانية — '
        'خلّي النهاية بعد البداية.',
      );
    }
  }

  return RemoteConfigCheck(
    input: effective,
    blockers: List<String>.unmodifiable(blockers),
    notices: List<String>.unmodifiable(notices),
  );
}

// ---------------------------------------------------------------
// بناء الـpayload
// ---------------------------------------------------------------

/// بيبني `payload` جديد من [base] (اللي في السيرفر) + اللي المالك حرّره.
///
/// أي قسم أو مفتاح مش بنحرره بيفضل زي ما هو، وأي مفتاح جديد داخل قسم
/// بنحرره بيفضل برضه — عشان الباتش ده ميمسحش إعداد ضافه حد تاني.
Map<String, dynamic> buildRemoteConfigPayload({
  required Map<String, dynamic> base,
  required RemoteConfigInput input,
}) {
  final Map<String, dynamic> payload = _deepCopy(base);

  _mergeSection(payload, RemoteConfigSections.maintenance, <String, dynamic>{
    'enabled': input.maintenanceEnabled,
    'message_ar': input.maintenanceMessageAr,
  });

  _mergeSection(payload, RemoteConfigSections.versionGate, <String, dynamic>{
    'min_build': input.minBuild,
    'latest_build': input.latestBuild,
    'update_url': input.updateUrl,
    'message_ar': input.updateMessageAr,
  });

  // ترقية رقم صورة الواجهة تلقائيًا لما رابطها يتغيّر: التطبيق بيكاش
  // الصور بالرابط، فلو الرابط هو هو ومفيش نسخة جديدة الصورة القديمة بتفضل
  // مكانها عند كل الناس.
  final Map<String, dynamic> branding = _sectionOf(
    base,
    RemoteConfigSections.branding,
  );
  final String baseHero = _asString(branding['hero_banner_url'], '').trim();
  final String baseWall = _asString(
    branding['chat_wallpaper_url'],
    '',
  ).trim();
  final String baseSplash = _asString(
    branding['splash_overlay_url'],
    '',
  ).trim();

  _mergeSection(payload, RemoteConfigSections.branding, <String, dynamic>{
    'app_title': input.appTitle,
    'developer_name': input.developerName,
    'support_whatsapp': input.supportWhatsapp,
    'accent_hex': input.accentHex.toUpperCase(),
    'gold_hex': input.goldHex.toUpperCase(),
    'hero_banner_url': input.heroBannerUrl,
    'hero_banner_version': _bumpedVersion(
      branding['hero_banner_version'],
      baseHero,
      input.heroBannerUrl,
    ),
    'chat_wallpaper_url': input.chatWallpaperUrl,
    'chat_wallpaper_version': _bumpedVersion(
      branding['chat_wallpaper_version'],
      baseWall,
      input.chatWallpaperUrl,
    ),
    'splash_overlay_url': input.splashOverlayUrl,
    'splash_overlay_version': _bumpedVersion(
      branding['splash_overlay_version'],
      baseSplash,
      input.splashOverlayUrl,
    ),
  });

  _mergeSection(payload, RemoteConfigSections.limits, <String, dynamic>{
    'max_voice_seconds': _clampInt(
      input.maxVoiceSeconds,
      OwnerConsoleTokens.maxVoiceSecMin,
      OwnerConsoleTokens.maxVoiceSecMax,
    ),
    'max_media_mb': _clampInt(
      input.maxMediaMb,
      OwnerConsoleTokens.maxMediaMbMin,
      OwnerConsoleTokens.maxMediaMbMax,
    ),
    'edit_window_seconds': _clampInt(
      input.editWindowSeconds,
      0,
      OwnerConsoleTokens.maxEditWindowSec,
    ),
    'delete_everyone_seconds': _clampInt(
      input.deleteEveryoneSeconds,
      0,
      OwnerConsoleTokens.maxDeleteWindowSec,
    ),
  });

  _mergeSection(payload, RemoteConfigSections.flags, <String, dynamic>{
    for (final MapEntry<String, bool> entry in input.flags.entries)
      entry.key: entry.value,
  });

  _mergeSection(payload, RemoteConfigSections.rollouts, <String, dynamic>{
    for (final MapEntry<String, int> entry in input.rollouts.entries)
      entry.key: _clampPercent(entry.value),
  });

  _mergeSection(
    payload,
    RemoteConfigSections.announcement,
    input.announcement.toJson(),
  );

  return payload;
}

// ---------------------------------------------------------------
// أدوات داخلية
// ---------------------------------------------------------------

int _bumpedVersion(Object? current, String baseUrl, String nextUrl) {
  final int version = _asInt(current, 0);
  return baseUrl == nextUrl.trim() ? version : version + 1;
}

int _clampInt(int value, int min, int max) =>
    value < min ? min : (value > max ? max : value);

int _clampPercent(int value) => _clampInt(
  value,
  OwnerConsoleTokens.rolloutMinPercent,
  OwnerConsoleTokens.rolloutMaxPercent,
);

bool _isHttpsOrEmpty(String raw) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) return true;
  final Uri? uri = Uri.tryParse(trimmed);
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
}

Map<String, dynamic> _sectionOf(Map<String, dynamic> payload, String key) {
  final Object? raw = payload[key];
  return raw is Map ? _stringKeyed(raw) : const <String, dynamic>{};
}

/// بيدمج مفاتيح [values] جوه القسم، وبيسيب أي مفتاح تاني في القسم مكانه.
void _mergeSection(
  Map<String, dynamic> payload,
  String key,
  Map<String, dynamic> values,
) {
  final Map<String, dynamic> merged = <String, dynamic>{
    ..._sectionOf(payload, key),
    ...values,
  };
  payload[key] = merged;
}

Map<String, dynamic> _stringKeyed(Map<dynamic, dynamic> raw) =>
    <String, dynamic>{
      for (final MapEntry<dynamic, dynamic> entry in raw.entries)
        entry.key.toString(): entry.value,
    };

Map<String, dynamic> _deepCopy(Map<String, dynamic> source) {
  final Map<String, dynamic> copy = <String, dynamic>{};
  for (final MapEntry<String, dynamic> entry in source.entries) {
    copy[entry.key] = _deepCopyValue(entry.value);
  }
  return copy;
}

Object? _deepCopyValue(Object? value) {
  if (value is Map) return _deepCopy(_stringKeyed(value));
  if (value is List) {
    return <Object?>[for (final Object? item in value) _deepCopyValue(item)];
  }
  return value;
}

int _asInt(Object? value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

String _asString(Object? value, String fallback) =>
    value is String ? value : fallback;

bool _asBool(Object? value, bool fallback) =>
    value is bool ? value : fallback;

DateTime? _asDateTime(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

/// أسماء الأقسام اللي الشاشة بتحررها — بتتفحص في التست عشان أي قسم جديد
/// يدخل يبقى مقصود.
List<String> get ownedRemoteConfigSections =>
    List<String>.unmodifiable(_ownedSections);
