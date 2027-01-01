/// فشل جلب أجهزة الحساب.
///
/// **ليه استثناء مش قايمة فاضية؟** لأن «مفيش أجهزة» و«مش قادر أجيب الأجهزة»
/// حاجتين مختلفتين، والقايمة الفاضية بتخلّي الشاشة تقول للمستخدم حاجة مش
/// صحيحة («مفيش أجهزة مسجّلة») وهو عنده أجهزة على السيرفر.
///
/// `list_my_devices()` ممكن تفشل لثلاث أسباب مختلفة، وكل واحد ليه كلام
/// مختلف للمستخدم:
/// - `rpcMissing`: الدالة لسه ما اتنشرتش على السيرفر (`patch_133`).
/// - `network`: مفيش نت أو السيرفر مش رادّ.
/// - `denied`: السيرفر رفض الطلب (جلسة بايظة/صلاحية).
class LinkedDevicesUnavailable implements Exception {
  const LinkedDevicesUnavailable(this.reason, {this.cause});

  final LinkedDevicesFailureReason reason;

  /// الاستثناء الأصلي، للّوج والتشخيص — مش بيتعرض للمستخدم.
  final Object? cause;

  /// سبب الفشل بالعربي، جاهز للعرض تحت العنوان.
  String get arabicReason => switch (reason) {
        LinkedDevicesFailureReason.rpcMissing =>
          'خدمة الأجهزة لسه ما اتنشرتش على السيرفر. '
              'محتاجة تحديث قاعدة البيانات الخاص بالأجهزة.',
        LinkedDevicesFailureReason.network => 'مفيش اتصال بالسيرفر. '
            'اتأكد من النت وجرّب تاني.',
        LinkedDevicesFailureReason.denied =>
          'السيرفر رفض الطلب. سجّل الدخول تاني وجرّب.',
        LinkedDevicesFailureReason.unknown =>
          'السيرفر مردّش بشكل متوقع. جرّب تاني بعد شوية.',
      };

  @override
  String toString() => 'LinkedDevicesUnavailable(${reason.name}'
      '${cause == null ? '' : ', cause: $cause'})';
}

/// أسباب الفشل اللي الشاشة بتفرّق بينها.
enum LinkedDevicesFailureReason { rpcMissing, network, denied, unknown }

/// بيحوّل أي استثناء من نداء الأجهزة لسبب معروف.
LinkedDevicesFailureReason linkedDevicesReasonOf(Object error) {
  if (error is LinkedDevicesUnavailable) return error.reason;
  final String text = error.toString().toLowerCase();
  // PostgREST: 42883 = function does not exist، 42P01 = relation does not exist.
  if (text.contains('42883') || text.contains('42p01')) {
    return LinkedDevicesFailureReason.rpcMissing;
  }
  if (text.contains('socketexception') ||
      text.contains('timeout') ||
      text.contains('failed host lookup') ||
      text.contains('connection closed') ||
      text.contains('clientexception')) {
    return LinkedDevicesFailureReason.network;
  }
  if (text.contains('401') ||
      text.contains('403') ||
      text.contains('jwt') ||
      text.contains('permission denied') ||
      text.contains('row-level security')) {
    return LinkedDevicesFailureReason.denied;
  }
  return LinkedDevicesFailureReason.unknown;
}
