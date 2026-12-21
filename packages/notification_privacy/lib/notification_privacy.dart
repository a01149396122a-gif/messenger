import 'package:flutter/services.dart';

/// النسخة العامة من الإشعار.
///
/// أندرويد بيبني لكل إشعار نسختين: واحدة كاملة بتتعرض والتطبيق أو الجهاز
/// مفتوح، وواحدة «عامة» بتتعرض على شاشة قفل الموبايل. من غيرها شاشة القفل
/// بتوري النص زي ما هو، وده اللي بنقفله هنا: العامة فيها اسم المرسل
/// و«رسالة جديدة» بس.
///
/// ليه بلجن مش قناة في `MainActivity`؟ عشان الإشعار اللي بيتبعت والتطبيق
/// مقتول بيتولّد في isolate تاني، والقنوات اللي في الـActivity مش موصولة
/// بيه. البلجن بيتسجّل على الـisolate ده كمان، فبيشتغل في الحالتين.
class NotificationPrivacy {
  NotificationPrivacy._();

  static const MethodChannel _channel =
      MethodChannel('messenger/notification_privacy');

  /// بيحط نسخة عامة على إشعار متسجّل بالفعل. بيرجّع false لو الإشعار لسه
  /// ما اتسجّلش أو الجهاز رفض — ساعتها الإشعار بيفضل زي ما هو.
  static Future<bool> addPublicVersion({
    required String tag,
    required int id,
    required String title,
    required String body,
  }) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final done = await _channel.invokeMethod<bool>('addPublicVersion', {
          'tag': tag,
          'id': id,
          'title': title,
          'body': body,
        });
        if (done ?? false) return true;
      } catch (_) {
        // القناة مش موجودة (ويب/سطح مكتب) — مفيش نسخة عامة أصلًا
        return false;
      }
      // الإشعار بياخد لحظة لحد ما يتسجّل عند النظام
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    return false;
  }
}
