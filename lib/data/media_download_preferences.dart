import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import 'auto_download_settings.dart';
import '../domain/models/privacy_settings.dart';
import '../core/settings/app_settings_store.dart';

/// بوّابة التنزيل التلقائي: كل طلب ميديا بيحصل من غير ما المستخدم يدوس
/// بيسأل هنا الأول.
///
/// القرار بيتاخد من [AutoDownloadSettings] (نوع الميديا → الشبكات المسموحة)،
/// ونوع الشبكة الحالي بيتقري من أندرويد. التنزيل اليدوي (المستخدم دوس
/// «نزّل» أو فتح فيديو أو شغّل فويس) **مش** بيمر من هنا — ده إذن صريح.
class MediaDownloadPreferences {
  MediaDownloadPreferences({Future<String?> Function()? network})
      : _network = network ?? _androidNetwork;

  static final instance = MediaDownloadPreferences();

  final Future<String?> Function() _network;
  Future<String?>? _probe;
  DateTime? _checkedAt;

  /// هل نسمح بتنزيل [kind] لوحده على الشبكة اللي احنا عليها دلوقتي؟
  Future<bool> permits(MediaKind kind) async {
    // على الويب مفيش نوع شبكة نقيس عليه: الإعداد ده بيحمي باقة المستخدم
    // على الموبايل، والويب اللي بيحمّل هو المتصفح. وكمان النداء الأصلي
    // (MethodChannel) ملوش تنفيذ ويب، فكان بيعلّق المصغّرات كلها.
    if (kIsWeb) return true;
    final allowed = AutoDownloadSettings.instance.networksFor(kind);
    // المستخدم قافل النوع ده: مفيش طلب شبكة خالص.
    if (allowed.isEmpty) return false;
    // كل الشبكات مسموحة والباب الرئيسي مفتوح على الاتنين: مفيش أي احتمال
    // إن القرار يتغيّر، فمفيش داعي نسأل أندرويد عن نوع الشبكة أصلًا.
    if (allowed.length == MediaNetwork.values.length &&
        AppSettingsStore.instance.autodownloadMobile.value &&
        AppSettingsStore.instance.autodownloadWifi.value) {
      return true;
    }
    final raw = await _networkType();
    // نوع الشبكة مش معروف (ويب، أو بلجن مش متاح): الاختيار نفسه هو الإذن،
    // ومفيش حاجة نقيس عليها — مش بنمنع بعد ما المستخدم فعّل النوع.
    if (raw == null) return true;
    final network = mediaNetworkFromDb(raw);
    if (network == null) return true;
    // البوّابة الرئيسية (`media.autodownload_mobile/wifi`): قفلها بيوقف
    // التحميل التلقائي على الشبكة دي لكل الأنواع، حتى اللي مفعّلة في
    // [AutoDownloadSettings]. التجوال بيمشي مع بيانات الموبايل لأنه نفس
    // الباقة ونفس التكلفة.
    if (!_networkEnabled(network)) return false;
    return allowed.contains(network);
  }

  /// هل التحميل التلقائي مفتوح على الشبكة دي من الإعدادات العامة؟
  bool _networkEnabled(MediaNetwork network) {
    final store = AppSettingsStore.instance;
    switch (network) {
      case MediaNetwork.wifi:
        return store.autodownloadWifi.value;
      case MediaNetwork.mobile:
      case MediaNetwork.roaming:
        return store.autodownloadMobile.value;
    }
  }

  /// فحص فوري من غير سؤال النظام: هل النوع ده مفعّل على أي شبكة؟
  ///
  /// بيستخدمه اللي بيتعرض في كل مكان (صور البروفايل): مفيش استنى لنداء
  /// أصلي، والصور الصغيرة دي مش هي اللي بتاكل الباقة.
  bool allowsKind(MediaKind kind) =>
      AutoDownloadSettings.instance.networksFor(kind).isNotEmpty;

  /// نوع الشبكة الحالي، مع كاش ثانية واحدة: فتح شات فيه ٥٠ صورة كان
  /// بيسأل أندرويد ٥٠ مرة في نفس اللحظة.
  Future<String?> _networkType() async {
    final now = DateTime.now();
    final probe = _probe;
    if (probe != null &&
        _checkedAt != null &&
        now.difference(_checkedAt!) < const Duration(seconds: 1)) { // design-lint: ok (مؤقت أو مهلة، مش حركة)
      return probe;
    }
    _checkedAt = now;
    final future = _network();
    _probe = future;
    return future;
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

