import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// قناة الأذونات الأصلية (`messenger/permissions`) مالهاش وجود في بيئة
/// الاختبار، والرد عليها ما بيجيش خالص.
///
/// من غير الـmock ده، `PermissionService.supported` بيفضل مستني، و
/// `PlatformPermissionGateway.status` بيسيب مؤقت مهلته ٩٠ ثانية شغّال.
/// المؤقت ده بيفضل معلّق بعد ما الشجرة تتقفل، فكل تست بيفتح شاشة القايمة
/// كان بيفشل بـ:
///
///   A Timer is still pending even after the widget tree was disposed.
///
/// يعني عيب هارنيس واحد كان بيقفل ١٧ ملف تست سلوكي كامل.
///
/// الرد هنا `MissingPluginException` مش `granted`/`denied`: ده نفس معنى
/// «مفيش منصة» اللي الكود بيعالجه أصلًا (`on MissingPluginException` في
/// `PermissionService.status`)، فمفيش حوار إذن بيطلع في التستات ومفيش
/// مؤقت بيفضل شغّال.
///
/// التست اللي بيفحص تدفّق الأذونات بيسجّل الـhandler بتاعه بعد كده،
/// وساعتها ردّه هو اللي بيتنفّذ.
void mockPermissionChannel() {
  const MethodChannel channel = MethodChannel('messenger/permissions');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
    throw MissingPluginException(
      'messenger/permissions مش موجودة في بيئة الاختبار',
    );
  });
}
