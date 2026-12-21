import 'package:flutter/services.dart';

import 'models/privacy_settings.dart';

/// Automatic downloads only. Explicit downloads and saved files bypass this.
class MediaDownloadPreferences {
  MediaDownloadPreferences({Future<String?> Function()? network})
      : _network = network ?? _androidNetwork;

  static final instance = MediaDownloadPreferences();
  final Future<String?> Function() _network;
  Set<MediaNetwork>? _allowed;
  Future<String?>? _probe;
  DateTime? _checkedAt;
  String? _user;

  void useUser(String? uid) {
    if (_user == uid) return;
    _user = uid;
    _allowed = null;
  }

  void apply(String uid, PrivacySettings settings) {
    if (_user == uid) _allowed = Set.of(settings.mediaAutoDownload);
  }

  Future<bool> permitsPrefetch() async {
    final allowed = _allowed;
    // Preserve the prior behavior until a server preference is available.
    if (allowed == null) return true;
    if (allowed.isEmpty) return false;
    if (allowed.length == MediaNetwork.values.length) return true;
    final now = DateTime.now();
    if (_probe == null ||
        now.difference(_checkedAt!) > const Duration(seconds: 1)) {
      // design-lint: ok // design-lint: ok
      _checkedAt = now;
      _probe = _network();
    }
    final raw = await _probe;
    final latest = _allowed;
    // نوع الشبكة مش معروف (ويب، أو بلجن مش متاح): منمنعش التنزيل التلقائي.
    // قبل كده كان بيرجع false، فكانت كل صور الشات بتظهر كزرار «نزّل» من
    // غير أي محاولة تحميل — على الويب خصوصًا، حيث مفيش نوع شبكة أصلًا.
    if (raw == null) return true;
    return latest?.contains(mediaNetworkFromDb(raw)) ?? true;
  }

  static Future<String?> _androidNetwork() async {
    try {
      return await const MethodChannel('messenger/app_settings')
          .invokeMethod<String>('mediaNetwork');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
