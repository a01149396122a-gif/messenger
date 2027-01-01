import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import 'package:http/http.dart' as http;

import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// إعدادات النسخة: بنقراها من السيرفر عشان نقدر نجبر التطبيق القديم يتحدّث.
///
/// التطبيق مش بيتوزّع على متجر، فمفيش تحديث تلقائي. من غير الحتة دي، أي
/// تغيير في قاعدة البيانات بعد ما أصحابك يثبتوا يخليهم عالقين على نسخة قديمة.
class AppConfig {
  const AppConfig({
    required this.minSupportedBuild,
    required this.latestBuild,
    required this.downloadUrl,
    required this.releaseNotes,
    this.version = '',
    this.sizeBytes,
    this.sha256,
  });

  final int minSupportedBuild;
  final int latestBuild;
  final String downloadUrl;
  final String releaseNotes;

  /// رقم النسخة المعروض (`0.3.130`) لو السيرفر بيبعته.
  final String version;

  /// حجم الـAPK المنشور بالبايت، لو العمود موجود.
  final int? sizeBytes;

  /// بصمة SHA-256 للملف المنشور، لو العمود موجود.
  final String? sha256;

  /// النسخة القديمة لازم تتحدّث قبل ما تكمل.
  bool blocks(int build) => build < minSupportedBuild && downloadUrl.isNotEmpty;

  /// فيه نسخة أحدث بس مش إجباري.
  bool outdated(int build) => build < latestBuild;

  /// نفس الصف لكن من غير الحقول اللي مش منشورة.
  AppConfig copyWith({int? sizeBytes, String? sha256, String? version}) =>
      AppConfig(
        minSupportedBuild: minSupportedBuild,
        latestBuild: latestBuild,
        downloadUrl: downloadUrl,
        releaseNotes: releaseNotes,
        version: version ?? this.version,
        sizeBytes: sizeBytes ?? this.sizeBytes,
        sha256: sha256 ?? this.sha256,
      );

  static AppConfig? fromJson(Map<String, dynamic> json) {
    final latest = (json['latest_build'] as num?)?.toInt();
    if (latest == null) return null;
    final hash = (json['download_sha256'] ?? json['sha256']) as String?;
    final size = (json['download_size'] ?? json['size']) as num?;
    return AppConfig(
      minSupportedBuild: (json['min_supported_build'] as num?)?.toInt() ?? 1,
      latestBuild: latest,
      downloadUrl: (json['download_url'] as String?) ?? '',
      releaseNotes: (json['release_notes'] as String?) ?? '',
      version: (json['latest_version'] as String?) ?? '',
      sizeBytes: size?.toInt(),
      sha256: hash == null || hash.isEmpty ? null : hash.toLowerCase(),
    );
  }

  /// نسخة الـfeed اللي بتتقرا في الاختبارات/المحاكي بدل السيرفر.
  ///
  /// فاضية في النسخة اللي بتوصل للمستخدم: القيمة الافتراضية دي بتتبني وقت
  /// الترجمة، فمفيش حاجة تقدر تغيّرها من بره.
  static const String feedOverride = String.fromEnvironment('UPDATE_FEED_URL');

  /// خلاصة آخر نسخة كملف ثابت على الموقع.
  ///
  /// **الملف ده قديم ومسيب متعمد** — واقف على 208 ومحدش بيكتبه مع النشر.
  /// المصدر اللي بيحكم هو صف `app_config` في الداتابيز. التطبيق بياخد الأحدث
  /// بين الاتنين (في `load()` تحت)، فالملف القديم مش بيعطّل حد، بس مايتعتمدش
  /// عليه كأنه محدّث.
  static const String releaseFeedUrl =
      'https://a01149396122a-gif.github.io/messenger-web/update.json';

  static Map<String, dynamic>? decodeFeed(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return decoded.cast<String, dynamic>();
    } catch (_) {
      // جسم مش JSON — بنعتبره فشل قراءة مش كارثة.
    }
    return null;
  }
}

class AppConfigService {
  AppConfigService({
    SupabaseClient? client,
    http.Client? httpClient,
    Future<String> Function()? feedLoader,
    bool Function()? hasSession,
  })  : _client = client,
        _http = httpClient ?? http.Client(),
        _feedLoader = feedLoader,
        _hasSession = hasSession;

  final SupabaseClient? _client;
  final http.Client _http;
  final Future<String> Function()? _feedLoader;

  /// هل فيه جلسة مسجّلة دلوقتي؟ (قابل للحقن عشان التست.)
  final bool Function()? _hasSession;

  bool get _session =>
      _hasSession != null ? _hasSession() : client.auth.currentSession != null;

  SupabaseClient get client => _client ?? Supabase.instance.client;

  /// رقم نسخة التطبيق المثبتة حاليًا.
  Future<int> installedBuild() async {
    final info = await PackageInfo.fromPlatform();
    return int.tryParse(info.buildNumber) ?? 0;
  }

  Future<AppConfig?> load() async {
    if (AppConfig.feedOverride.isNotEmpty) return _loadOverride();
    // المصدرين مستقلين (جدول `app_config` وملف الـfeed على الموقع) وكل
    // واحد فيهم بيفشل بهدوء لوحده. كانوا متسلسلين، فالزمن كان مجموعهم
    // وهو ده اللي بيتستنى في فحص التحديث عند فتح التطبيق.
    final results = await Future.wait<AppConfig?>([
      _loadFromDb(),
      _loadReleaseFeed(),
    ]);
    final AppConfig? fromDb = results[0];
    final AppConfig? fromFeed = results[1];
    if (fromDb == null) return fromFeed;
    if (fromFeed == null) return fromDb;
    // الأحدث هو اللي بيحكم: الصف اليدوي ممكن يكون قديم، والملف بيتكتب
    // تلقائي مع كل نشر.
    if (fromFeed.latestBuild > fromDb.latestBuild) {
      // النسخة الأحدث بتحكم بحجمها وبصمتها هي.
      //
      // قبل كده كان بياخد `sizeBytes`/`sha256` من صف الداتابيز — وده صف
      // بيوصف نسخة **أقدم** — ويلزقهم على نسخة الـfeed الأحدث، فالبصمة
      // اللي التنزيل بيتحقق بيها مش بتاعة الملف اللي بيتنزّل. لو الـfeed
      // مبعتهاش، التحقق بيرجع لملف الـrelease على GitHub في
      // `_resolveVerification` — وده المسار الصح.
      return fromFeed;
    }
    return fromDb;
  }

  /// صف الإعدادات من الداتابيز — بيرجع null لو الجدول مش موجود أو النت
  /// واقف، ومنمنعش التطبيق من الشغل.
  Future<AppConfig?> _loadFromDb() async {
    // الطلب قبل ما الجلسة تترجع بيطلع بمفتاح anon، والسياسة على `app_config`
    // للـ`authenticated` بس — فالسيرفر بيرد 42501 permission denied، والكود
    // كان بيبلعها ويرجع null بصمت. النتيجة: الصف ما بيتقراش خالص، وأي إعداد
    // فيه (نسخة مفروضة، حجم، بصمة) مالوش أي أثر. بنمنع الطلب أصلًا من غير
    // جلسة، وبنرجّع null عشان الـfeed يكمّل لوحده.
    if (!_session) {
      debugPrint('app_config: مفيش جلسة — مش بنبعت الطلب (كان هيرجع 401)'); // numerals-lint: ok (سطر لوج)
      return null;
    }
    // تشخيص مباشر للدور اللي الطلب بيمشي بيه: `authenticated` معناه أي
    // 401 بعد كده صلاحية على السيرفر، و`anon` معناه إن الجلسة لسه ما
    // رجعتش. بيتطبع في logcat حتى في نسخة release (بيتنقل لـprint).
    final String role = client.auth.currentSession?.user.role ?? 'anon';
    debugPrint('app_config: role=$role');
    try {
      // أعمدة مسمّاة، مش `select()`:
      // سياسة `app_config` هي `using (true)` لكل `authenticated` (تدقيق
      // RLS ٣١ ديسمبر) — يعني أي مستخدم مسجّل بيقرا الصف كله. `select()`
      // بترجّع **كل** الأعمدة، فأي عمود سرّي يتضاف للجدول بعد كده هيطلع
      // لكل المستخدمين تلقائيًا. دي الأعمدة اللي `AppConfig.fromJson`
      // بيقراها بالحرف.
      final row = await client
          .from('app_config')
          .select('latest_build, latest_version, min_supported_build, '
              'download_url, download_sha256, download_size, release_notes')
          .eq('id', 1)
          .maybeSingle();
      if (row == null) return null;
      return AppConfig.fromJson(row);
    } catch (e) {
      // الجلسة موجودة والطلب فشل — ده مش متوقع، فبيتسجّل بدل ما يتبلع.
      debugPrint('app_config: القراءة فشلت والجلسة موجودة: $e');
      return null;
    }
  }

  /// ملف آخر نسخة على الموقع — بيفشل بهدوء لو النت واقف أو الملف مش موجود.
  Future<AppConfig?> _loadReleaseFeed() async {
    try {
      final body = await _fetchText(Uri.parse(AppConfig.releaseFeedUrl));
      if (body.isEmpty) return null;
      final json = AppConfig.decodeFeed(body);
      if (json == null) return null;
      final config = AppConfig.fromJson(json);
      if (config == null || config.downloadUrl.isEmpty) return null;
      return config;
    } catch (_) {
      return null;
    }
  }

  Future<AppConfig?> _loadOverride() async {
    try {
      final body = _feedLoader != null
          ? await _feedLoader()
          : await _fetchText(Uri.parse(AppConfig.feedOverride));
      if (body.isEmpty) return null;
      final json = AppConfig.decodeFeed(body);
      return json == null ? null : AppConfig.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  /// أقصى استنى لملف النسخة: من غير حد، طلب معلّق بيسيب زر «التحقق من
  /// التحديثات» بيلف للأبد.
  static const Duration feedTimeout = Duration(seconds: 10); // design-lint: ok (مهلة شبكة، مش حركة)

  Future<String> _fetchText(Uri uri) async {
    final response = await _http
        .get(uri, headers: const <String, String>{'Accept': 'application/json'})
        .timeout(feedTimeout);
    if (response.statusCode != 200) {
      // الكود الحقيقي في اللوج: «اتأكد من النت» كانت بتطلع على 403/404 كمان.
      debugPrint('update feed ${uri.path}: HTTP ${response.statusCode}');
      return '';
    }
    return response.body;
  }
}
