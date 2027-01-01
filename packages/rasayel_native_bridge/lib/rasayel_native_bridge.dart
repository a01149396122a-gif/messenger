/// تسجيل قناة الجسر الأصلي (`rasayel/native_bridge`) في كل محرّك Flutter.
///
/// ليه باكدج محلية مش تسجيل يدوي في `MainActivity`: أندرويد بيعمل محرّك
/// Flutter تاني (من غير Activity) لما إشعار FCM يوصل والتطبيق مقفول.
/// الـFlutterPlugin بيتسجّل في `GeneratedPluginRegistrant`، والـregistrant
/// بيتنادى لكل محرّك — فالطبقة الأصلية بتتوصل في الحالتين. التسجيل اليدوي
/// في `MainActivity.configureFlutterEngine` كان بيخلي كل نداء من الـisolate
/// الخلفي يرمي `MissingPluginException`.
///
/// مفيش أي كود Dart محتاج يتنفّذ من هنا: القناة نفسها عايشة في
/// `lib/data/native_notification_bridge.dart`، والـKotlin بيسجّل نفسه.
library;
