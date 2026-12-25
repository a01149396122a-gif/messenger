/// جهاز الحساب مفتوح عليه — صف من `list_my_devices()`.
///
/// المصدر: جدول `device_tokens` (عمود `device_id` من `patch_095`)، مش جدول
/// أجهزة منفصل: نفس الصف اللي بيتبعت له الإشعار هو نفسه اللي بيظهر هنا،
/// فمفيش نسختين من الحقيقة.
class LinkedDevice {
  const LinkedDevice({
    required this.deviceId,
    required this.name,
    required this.platform,
    this.createdAt,
    this.lastActiveAt,
  });

  final String deviceId;

  /// الاسم اللي المستخدم يشوفه. ممكن يبقى فاضي لو الجهاز سجّل قبل
  /// ما نخزّن الأسماء (صفوف قديمة).
  final String name;

  final String platform;
  final DateTime? createdAt;
  final DateTime? lastActiveAt;

  /// الاسم للعرض: الاسم المخزّن، وإلا اسم افتراضي حسب المنصة.
  String get displayName {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) return trimmed;
    if (platform.isEmpty) return 'جهاز';
    return 'جهاز ${platform[0].toUpperCase()}${platform.substring(1)}';
  }

  static LinkedDevice? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['device_id'];
    if (id is! String || id.isEmpty) return null;
    final Object? name = raw['device_name'];
    final Object? platform = raw['platform'];
    return LinkedDevice(
      deviceId: id,
      name: name is String ? name : '',
      platform: platform is String ? platform : '',
      createdAt: _parse(raw['created_at']),
      lastActiveAt: _parse(raw['last_active_at']),
    );
  }

  static DateTime? _parse(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;
}
