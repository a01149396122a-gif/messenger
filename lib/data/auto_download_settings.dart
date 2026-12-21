import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/privacy_settings.dart' show MediaNetwork, mediaNetworkFromDb;

/// أنواع الميديا اللي التطبيق بيسأل عن «هل تنزل لوحدها؟» قبل أي طلب شبكة.
///
/// [images] بتشمل صور الشات، الملصقات، صور البروفايل، ومعاينات اللينكات —
/// كلها صور بتتحمّل من غير ما المستخدم يدوس على حاجة.
/// [video] هي مصغرة الفيديو: عشان تطلع مصغرة، التطبيق بينزّل الفيديو نفسه.
/// [statuses] صور وفيديوهات الحالات لما تتفرج عليها.
///
/// المستندات والرسايل الصوتية مش هنا عن قصد: دي مش بتتنزّل غير لما المستخدم
/// يدوس عليها بنفسه، فمفيش اختيار يتعملها (ومفتاح مالوش أثر = منظر).
enum MediaKind { images, video, statuses }

String mediaKindLabel(MediaKind kind) => switch (kind) {
      MediaKind.images => 'الصور والملصقات',
      MediaKind.video => 'الفيديو',
      MediaKind.statuses => 'الحالات',
    };

String mediaKindHint(MediaKind kind) => switch (kind) {
      MediaKind.images =>
        'صور الشات، صور البروفايل، والملصقات ومعاينات اللينكات',
      MediaKind.video => 'مصغرة الفيديو بتتعمل من الفيديو نفسه، فتنزيلها تنزيل',
      MediaKind.statuses => 'صور وفيديوهات الحالات وقت ما تتفرج عليها',
    };

/// إعدادات التنزيل التلقائي: لكل نوع ميديا، الشبكات المسموح لها.
///
/// **محلية على الجهاز** زي نغمة الإشعار وحجم الخط: نفس السبب (تفضيل بيخص
/// الجهاز والشبكة اللي هو عليها)، وكمان عشان تشتغل من غير نت ومن غير ما
/// تعتمد على صف في السيرفر.
///
/// **الافتراضي: مفيش أي شبكة** — مفيش ميديا بتنزل لوحدها غير لما المستخدم
/// يفعّلها بنفسه. قبل كده كان الافتراضي كل الشبكات، وده كان معناه إن أول
/// تشغيل بيستهلك نت من غير إذن.
class AutoDownloadSettings {
  AutoDownloadSettings._();

  static final AutoDownloadSettings instance = AutoDownloadSettings._();

  static const String _key = 'auto_download_v1';

  /// بيتغير مع أي تعديل، والشاشات بتسمع عليه عشان تعرض القيمة الجديدة.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  final Map<MediaKind, Set<MediaNetwork>> _networks = <MediaKind, Set<MediaNetwork>>{
    for (final kind in MediaKind.values) kind: <MediaNetwork>{},
  };

  bool _loaded = false;

  /// هل المستخدم اختار بنفسه قبل كده؟ (لو لأ، بنقدر نستخدم تفضيل قديم مرة).
  bool _stored = false;

  bool get hasStoredChoice => _stored;

  /// للاختبارات: رجّع الحالة الأولية (مفيش اختيار محفوظ، كله مقفول).
  @visibleForTesting
  void resetForTest() {
    _loaded = false;
    _stored = false;
    for (final kind in MediaKind.values) {
      _networks[kind] = <MediaNetwork>{};
    }
    revision.value++;
  }

  Set<MediaNetwork> networksFor(MediaKind kind) =>
      Set<MediaNetwork>.of(_networks[kind] ?? const <MediaNetwork>{});

  /// كل حاجة مقفولة؟ الشاشة بتعرض السطر ده كحالة عامة.
  bool get allOff => MediaKind.values
      .every((kind) => (_networks[kind] ?? const <MediaNetwork>{}).isEmpty);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return;
      _stored = true;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        for (final kind in MediaKind.values) {
          final value = decoded[kind.name];
          final networks = <MediaNetwork>{};
          if (value is List) {
            for (final item in value) {
              final network = mediaNetworkFromDb('$item');
              if (network != null) networks.add(network);
            }
          }
          _networks[kind] = networks;
        }
      }
      revision.value++;
    } catch (_) {
      // مفيش تخزين: الافتراضي (مقفول) هو الأأمن.
    }
  }

  Future<void> setNetworks(MediaKind kind, Set<MediaNetwork> networks) async {
    _networks[kind] = Set<MediaNetwork>.of(networks);
    _stored = true;
    revision.value++;
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = <String, List<String>>{
        for (final kind in MediaKind.values)
          kind.name: (_networks[kind] ?? const <MediaNetwork>{})
              .map((network) => network.name)
              .toList()
            ..sort(),
      };
      await prefs.setString(_key, jsonEncode(data));
    } catch (_) {
      // الجلسة دي بس
    }
  }

  /// تفضيل قديم (السيرفر كان بيحفظ شبكات لصور الشات بس): بنستخدمه مرة
  /// واحدة، وبس لو المستخدم غيّره بنفسه فعلًا (أي حاجة غير «كل الشبكات»،
  /// اللي كانت مجرد القيمة الافتراضية القديمة).
  Future<void> seedFromLegacy(Set<MediaNetwork> legacy) async {
    await load();
    if (_stored || legacy.isEmpty) return;
    if (legacy.length == MediaNetwork.values.length) return;
    await setNetworks(MediaKind.images, legacy);
  }

}
