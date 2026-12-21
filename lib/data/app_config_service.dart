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
  });

  final int minSupportedBuild;
  final int latestBuild;
  final String downloadUrl;
  final String releaseNotes;

  /// النسخة القديمة لازم تتحدّث قبل ما تكمل.
  bool blocks(int build) => build < minSupportedBuild && downloadUrl.isNotEmpty;

  /// فيه نسخة أحدث بس مش إجباري.
  bool outdated(int build) => build < latestBuild;
}

class AppConfigService {
  AppConfigService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// رقم نسخة التطبيق المثبتة حاليًا.
  Future<int> installedBuild() async {
    final info = await PackageInfo.fromPlatform();
    return int.tryParse(info.buildNumber) ?? 0;
  }

  Future<AppConfig?> load() async {
    try {
      final row =
          await _client.from('app_config').select().eq('id', 1).maybeSingle();
      if (row == null) return null;
      return AppConfig(
        minSupportedBuild: (row['min_supported_build'] as num?)?.toInt() ?? 1,
        latestBuild: (row['latest_build'] as num?)?.toInt() ?? 1,
        downloadUrl: (row['download_url'] as String?) ?? '',
        releaseNotes: (row['release_notes'] as String?) ?? '',
      );
    } catch (_) {
      // لو الجدول مش موجود أو النت واقف، منمنعش التطبيق من الشغل
      return null;
    }
  }
}
