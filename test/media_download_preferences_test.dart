import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_download_preferences.dart';
import 'package:messenger/data/models/privacy_settings.dart';

void main() {
  PrivacySettings partial() => PrivacySettings(
        mediaAutoDownload: const <MediaNetwork>{MediaNetwork.wifi},
      );

  test('من غير تفضيل من السيرفر: التنزيل التلقائي شغال', () async {
    final prefs = MediaDownloadPreferences(network: () async => null);
    expect(await prefs.permitsPrefetch(), isTrue);
  });

  test('نوع الشبكة مش معروف: منمنعش الصور إنها تتحمل', () async {
    final prefs = MediaDownloadPreferences(network: () async => null)
      ..useUser('u1')
      ..apply('u1', partial());
    expect(await prefs.permitsPrefetch(), isTrue);
  });

  test('واي فاي مسموح وموبايل لأ', () async {
    final wifi = MediaDownloadPreferences(network: () async => 'wifi')
      ..useUser('u2')
      ..apply('u2', partial());
    expect(await wifi.permitsPrefetch(), isTrue);
    final mobile = MediaDownloadPreferences(network: () async => 'mobile')
      ..useUser('u3')
      ..apply('u3', partial());
    expect(await mobile.permitsPrefetch(), isFalse);
  });

  test('كل الشبكات مسموحة: من غير أي فحص', () async {
    var probed = false;
    final prefs = MediaDownloadPreferences(network: () async {
      probed = true;
      return 'mobile';
    })..useUser('u4')
      ..apply('u4', PrivacySettings.defaults);
    expect(await prefs.permitsPrefetch(), isTrue);
    expect(probed, isFalse);
  });
}
