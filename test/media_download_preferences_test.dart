import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auto_download_settings.dart';
import 'package:messenger/data/media_download_preferences.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AutoDownloadSettings.instance.resetForTest();
  });

  Future<MediaDownloadPreferences> prefsFor(
    String? raw, {
    Map<MediaKind, Set<MediaNetwork>> networks = const <MediaKind, Set<MediaNetwork>>{},
  }) async {
    final settings = AutoDownloadSettings.instance;
    await settings.load();
    for (final entry in networks.entries) {
      await settings.setNetworks(entry.key, entry.value);
    }
    return MediaDownloadPreferences(network: () async => raw);
  }

  test('الافتراضي: صور على الواي فاي بس، والباقي مقفول', () async {
    final wifi = await prefsFor('wifi');
    expect(await wifi.permits(MediaKind.images), isTrue);
    expect(await wifi.permits(MediaKind.video), isFalse);
    expect(await wifi.permits(MediaKind.statuses), isFalse);
    final mobile = await prefsFor('mobile');
    expect(await mobile.permits(MediaKind.images), isFalse);
    final roaming = await prefsFor('roaming');
    expect(await roaming.permits(MediaKind.images), isFalse);
  });

  test('الصور على واي فاي بس: موبايل ممنوع', () async {
    final wifi = await prefsFor('wifi', networks: <MediaKind, Set<MediaNetwork>>{
      MediaKind.images: <MediaNetwork>{MediaNetwork.wifi},
    });
    expect(await wifi.permits(MediaKind.images), isTrue);
    final mobile =
        await prefsFor('mobile', networks: <MediaKind, Set<MediaNetwork>>{
      MediaKind.images: <MediaNetwork>{MediaNetwork.wifi},
    });
    expect(await mobile.permits(MediaKind.images), isFalse);
  });

  test('نوع الشبكة مش معروف (ويب): الاختيار نفسه هو الإذن', () async {
    final prefs = await prefsFor(null, networks: <MediaKind, Set<MediaNetwork>>{
      MediaKind.images: <MediaNetwork>{MediaNetwork.wifi},
    });
    expect(await prefs.permits(MediaKind.images), isTrue);
  });

  test('كل نوع ليه اختياره: الفيديو مفتوح والصور مقفولة', () async {
    final prefs = await prefsFor('wifi', networks: <MediaKind, Set<MediaNetwork>>{
      MediaKind.images: <MediaNetwork>{},
      MediaKind.video: <MediaNetwork>{MediaNetwork.wifi},
    });
    expect(await prefs.permits(MediaKind.video), isTrue);
    expect(await prefs.permits(MediaKind.images), isFalse);
    expect(await prefs.permits(MediaKind.statuses), isFalse);
  });

  test('كل الشبكات: مفيش فحص لنوع الشبكة', () async {
    var probed = false;
    final settings = AutoDownloadSettings.instance;
    await settings.load();
    await settings.setNetworks(
        MediaKind.statuses, const <MediaNetwork>{...MediaNetwork.values});
    final prefs = MediaDownloadPreferences(network: () async {
      probed = true;
      return 'mobile';
    });
    expect(await prefs.permits(MediaKind.statuses), isTrue);
    expect(probed, isFalse);
  });

  test('التفضيل القديم (صور على واي فاي) بيتبنى عليه مرة واحدة', () async {
    final settings = AutoDownloadSettings.instance;
    await settings.load();
    await settings.seedFromLegacy(const <MediaNetwork>{MediaNetwork.wifi});
    expect(settings.networksFor(MediaKind.images), <MediaNetwork>{MediaNetwork.wifi});
    expect(settings.networksFor(MediaKind.video), isEmpty);
    // القيمة الافتراضية القديمة (كل الشبكات) مش اختيار: بنسيب الحالة
    // الأولى (واي فاي بس).
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AutoDownloadSettings.instance.resetForTest();
    await settings.seedFromLegacy(const <MediaNetwork>{...MediaNetwork.values});
    expect(settings.networksFor(MediaKind.images),
        <MediaNetwork>{MediaNetwork.wifi});
  });

  test('الاختيار بيتحفظ على الجهاز ويرجع بعد إعادة التحميل', () async {
    final settings = AutoDownloadSettings.instance;
    await settings.load();
    await settings.setNetworks(
        MediaKind.video, const <MediaNetwork>{MediaNetwork.wifi});
    final stored = await SharedPreferences.getInstance();
    final raw = stored.getString('auto_download_v1');
    expect(raw, contains('video'));
    expect(raw, contains('wifi'));
  });
}
