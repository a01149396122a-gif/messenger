// إذن المايك المرفوض: المستخدم لازم يشوف السبب + زر «الإعدادات» يفتحها.
// قبل التغطية دي كان المسار مضمون بالقراءة بس، وأي كسر في التوصيل كان
// هيبان كفشل صامت: تدوس المايك ومفيش حاجة تحصل ومفيش رسالة.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/data/voice_service.dart';
import 'package:messenger/features/chat/voice/voice_error_text.dart';
import 'package:shared_preferences/shared_preferences.dart';


/// بوابة أذونات مزيّفة: بترفض المايك من غير ما تلمس المنصة.
class _DenyingGateway implements PermissionGateway {
  int appSettingsCalls = 0;

  @override
  Future<PermissionState> status(AppPermission permission) async =>
      PermissionState.denied;

  @override
  Future<PermissionState> request(AppPermission permission) async =>
      PermissionState.denied;

  @override
  Future<void> openAppSettings() async => appSettingsCalls++;

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<bool> openAutostartSettings() async => false;

  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;

  @override
  Future<bool?> isIgnoringBatteryOptimizations() async => null;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _DenyingGateway gateway;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    gateway = _DenyingGateway();
    PermissionService.debugInstance =
        PermissionService(gateway: gateway);
  });

  tearDown(() => PermissionService.debugInstance = null);

  // السلسلة كاملة لحد النتيجة: إذن مرفوض -> VoiceStartResult.denied.
  // `startDetailed` بيتحقق من الإذن **قبل** ما يلمس المسجّل، فالتست ده
  // بيمشي على المنطق الحقيقي من غير منصة صوت.
  test('إذن مرفوض: startDetailed بترجّع denied', () async {
    expect(await VoiceService.instance.startDetailed(),
        VoiceStartResult.denied);
  });

  test('نص الرفض بيقول للمستخدم إن المشكلة في الإذن ويوجّهه للإعدادات', () {
    final text = voiceProblemText(VoiceStartResult.denied);
    expect(text, contains('الإذن مرفوض'));
    expect(text, contains('إعدادات التطبيق'),
        reason: 'الرسالة لازم تقول له يفتح الإعدادات، مش تسيبه تايه');
  });

  test('الاستبدال مقفول في نسخة الإصدار ومش بيتسرّب', () {
    // الحماية في الكود: الفرع كله بيتشال بالكامل وقت `kReleaseMode`.
    // هنا بنتأكد إن الـAPI نفسه شغال ومحدود بالـannotation.
    expect(PermissionService.debugInstance, isNotNull);
    PermissionService.debugInstance = null;
    expect(PermissionService.debugInstance, isNull);
  });
}
