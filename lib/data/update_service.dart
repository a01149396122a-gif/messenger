import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_config_service.dart';
import 'app_update.dart';

/// نتيجة فحص النسخة: الإعدادات اللي على السيرفر، والنسخة المثبتة، والتحديث
/// المتاح (لو فيه).
class UpdateCheck {
  const UpdateCheck({
    required this.installedBuild,
    this.config,
    this.update,
    this.verificationError,
  });

  final int installedBuild;
  final AppConfig? config;
  final AppUpdate? update;

  /// فيه نسخة أحدث بس مقدرناش نعرف حجمها/بصمتها، فمش هينفع نأمّن التنزيل.
  final String? verificationError;

  bool get hasUpdate => update != null;

  /// التحديث إجباري: النسخة دي مش مسموحة خلاص على السيرفر.
  bool get blocking => update != null && update!.blocksInstalled(installedBuild);
}

/// بيحوّل صف `app_config` لنسخة قابلة للتنزيل، ويجيب بيانات التحقق
/// (الحجم والبصمة) من أول مصدر متاح.
///
/// ترتيب المصادر:
///   1. أعمدة `download_sha256` / `download_size` في نفس الصف.
///   2. بيانات أصل الإصدار من GitHub (متاحة من غير أي تعديل على القاعدة).
///   3. ملف `manifest.json` جنب الـAPK في نفس الإصدار.
///
/// لو مفيش أي مصدر، بنرجّع تحديث من غير تحقق + سبب، والواجهة مش هتعرض
/// تنزيل — التحقق شرط، مش رفاهية.
class UpdateService {
  UpdateService({
    AppConfigService? configService,
    http.Client? httpClient,
    Future<int> Function()? buildLoader,
    Future<AppConfig?> Function()? configLoader,
  })  : _config = configService ?? AppConfigService(),
        _http = httpClient ?? http.Client(),
        _buildLoader = buildLoader,
        _configLoader = configLoader;

  final AppConfigService _config;
  final Future<AppConfig?> Function()? _configLoader;
  final http.Client _http;
  final Future<int> Function()? _buildLoader;

  final Map<String, UpdateVerification> _verificationCache =
      <String, UpdateVerification>{};

  Future<UpdateCheck> check() async {
    final installed = _buildLoader != null
        ? await _buildLoader()
        : await _config.installedBuild();

    final config =
        _configLoader != null ? await _configLoader() : await _config.load();
    if (config == null) return UpdateCheck(installedBuild: installed);
    if (!config.outdated(installed) || config.downloadUrl.isEmpty) {
      return UpdateCheck(installedBuild: installed, config: config);
    }

    final uri = Uri.tryParse(config.downloadUrl);
    // https بس: التحديث ملف بيتنزّل ويتفتح ويتثبّت، ورابط http عادي معناه
    // إن أي حد على الشبكة يقدر يبدّل الملف في الطريق. `config.downloadUrl`
    // جاي من ملف تحديث خارجي، فمينفعش نثق في الـscheme اللي فيه.
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return UpdateCheck(
        installedBuild: installed,
        config: config,
        verificationError: 'رابط التنزيل مش صالح',
      );
    }

    final verification = await _resolveVerification(config, uri);
    final update = AppUpdate(
      build: config.latestBuild,
      version: config.version,
      downloadUrl: uri,
      notes: config.releaseNotes,
      minSupportedBuild: config.minSupportedBuild,
      verification: verification,
    );

    // البصمة هي التحقق: الحجم لوحده مش كفاية (ملف غلط بنفس الطول بيعدّي)،
    // ومفيش تنزيل من غير ما نقدر نتأكد إن اللي نزل هو اللي اتنشر.
    if (!verification.hasHash) {
      return UpdateCheck(
        installedBuild: installed,
        config: config,
        update: update,
        verificationError: verification.hasSize
            ? 'الملف المنشور مالوش بصمة SHA-256 (فيه حجم بس)، فمش هنزّله من '
                'غير ما نتأكد منه.'
            : 'الملف المنشور مالوش حجم أو بصمة، فمش هنزّله من غير ما نتأكد منه.',
      );
    }
    return UpdateCheck(
      installedBuild: installed,
      config: config,
      update: update,
    );
  }

  Future<UpdateVerification> _resolveVerification(
      AppConfig config, Uri uri) async {
    if (config.sha256 != null || config.sizeBytes != null) {
      return UpdateVerification(
        source: UpdateVerificationSource.config,
        sizeBytes: config.sizeBytes,
        sha256: config.sha256,
      );
    }

    final cached = _verificationCache[uri.toString()];
    if (cached != null) return cached;

    // البصمة الأول: مصدر فيه حجم بس مش تحقق، فمش بنوقف عليه لو المصدر
    // اللي بعده معاه بصمة (أصول قديمة على GitHub من غير digest).
    final fromGithub = await _fromGithub(uri);
    if (fromGithub.hasHash) {
      _verificationCache[uri.toString()] = fromGithub;
      return fromGithub;
    }

    final fromManifest = await _fromManifest(uri);
    if (fromManifest.hasHash) {
      _verificationCache[uri.toString()] = fromManifest;
      return fromManifest;
    }

    // مفيش بصمة في أي مصدر: بنرجّع اللي فيه حجم (لو فيه) عشان سبب المنع
    // اللي بيتعرض للمستخدم يبقى أدق، والتنزيل نفسه بيقف على البصمة.
    if (fromGithub.usable) return fromGithub;
    if (fromManifest.usable) return fromManifest;
    return const UpdateVerification.none();
  }

  /// `https://github.com/<owner>/<repo>/releases/download/<tag>/<asset>`
  /// → بيانات الأصل من واجهة GitHub العامة (بلا تسجيل دخول).
  Future<UpdateVerification> _fromGithub(Uri uri) async {
    if (uri.host != 'github.com') return const UpdateVerification.none();
    final parts = uri.pathSegments;
    // owner / repo / releases / download / tag / asset...
    if (parts.length < 6 ||
        parts[2] != 'releases' ||
        parts[3] != 'download') {
      return const UpdateVerification.none();
    }
    final owner = parts[0];
    final repo = parts[1];
    final tag = parts[4];
    final assetName = parts.sublist(5).join('/');

    try {
      final res = await _http.get(
        Uri.parse(
            'https://api.github.com/repos/$owner/$repo/releases/tags/$tag'),
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
        },
      );
      if (res.statusCode != 200) return const UpdateVerification.none();
      final json = jsonDecode(res.body);
      final assets = (json is Map ? json['assets'] : null) as List?;
      if (assets == null) return const UpdateVerification.none();
      for (final asset in assets) {
        if (asset is! Map) continue;
        if (asset['name'] != assetName) continue;
        final digest = asset['digest'] as String?;
        final size = (asset['size'] as num?)?.toInt();
        final sha = digest != null && digest.startsWith('sha256:')
            ? digest.substring('sha256:'.length).toLowerCase()
            : null;
        return UpdateVerification(
          source: UpdateVerificationSource.github,
          sizeBytes: size,
          sha256: sha,
        );
      }
    } catch (_) {
      // الشبكة/الحد الأقصى للطلبات — بنجرّب المصدر اللي بعده.
    }
    return const UpdateVerification.none();
  }

  /// `.../<tag>/messenger.apk` → `.../<tag>/manifest.json`
  Future<UpdateVerification> _fromManifest(Uri uri) async {
    final segments = List<String>.from(uri.pathSegments);
    if (segments.isEmpty) return const UpdateVerification.none();
    segments[segments.length - 1] = 'manifest.json';
    final manifestUri = uri.replace(pathSegments: segments);
    try {
      final res = await _http.get(manifestUri);
      if (res.statusCode != 200) return const UpdateVerification.none();
      final json = jsonDecode(res.body);
      if (json is! Map) return const UpdateVerification.none();
      final sha = json['sha256'] as String?;
      final size = (json['size'] as num?)?.toInt();
      return UpdateVerification(
        source: UpdateVerificationSource.manifest,
        sizeBytes: size,
        sha256: sha?.toLowerCase(),
      );
    } catch (_) {
      return const UpdateVerification.none();
    }
  }
}
