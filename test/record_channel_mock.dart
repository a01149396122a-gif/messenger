import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// بلجن `record` مالوش تنفيذ على منصة الاختبار، وشاشة المحادثة بتبني
/// `AudioRecorder` وقت الرسم. من غير الـmock ده بيطلع
/// `MissingPluginException` أثناء بناء الشجرة، والاختبار بيموت قبل أي مقارنة
/// صورة — يعني اللقطة ما بتتقارنش أصلًا. ده مش عيب في الشاشة: البلجن بيشتغل
/// على الجهاز الحقيقي، والناقص هو المنصة في بيئة الاختبار.
void mockRecordChannel({bool inTest = true}) {
  const channel = MethodChannel('com.llfbandit.record/messages');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
    switch (call.method) {
      case 'hasPermission':
      case 'isEncoderSupported':
        return true;
      case 'stop':
        return '';
      default:
        // create/dispose/start/pause/resume... كلها void.
        return null;
    }
  });

  if (inTest) {
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }
}
