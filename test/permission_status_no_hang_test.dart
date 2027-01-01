import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';

/// العيب اللي الملف ده بيحرسه (206، الويب):
///
/// «المعرض» و«ملفات وصوت» كانوا بيفتحوا منتقي الملفات قبل الـreload، وبعد
/// الـreload الضغط عليهم ما بيعملش أي حاجة: مفيش input=file بيتعمل، مفيش
/// رسالة خطأ، الشريط بيفضل زي ما هو.
///
/// السبب: كل مسار مرفقات بيمر على askForPermission الأول، وهي بتبدأ
/// بـservice.status(). القناة الأصلية messenger/permissions موجودة على
/// أندرويد بس؛ على أي منصة تانية (الويب/اختبار) الرد ما بيجيش، وstatus()
/// كانت بتستنى من غير أي مهلة — فالتدفق كله يقف صامت قبل ما المنتقي يتفتح.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('status() بترجع null بدل ما تعلّق لما المنصة مش بترد', () async {
    final PermissionService service = PermissionService(
      gateway: const PlatformPermissionGateway(
        statusTimeout: Duration(milliseconds: 100),
      ),
    );
    final Stopwatch watch = Stopwatch()..start();
    final PermissionState? state = await service.status(AppPermission.photos);
    watch.stop();
    expect(state, isNull, reason: 'مفيش منصة = null، مش استنى للأبد');
    expect(watch.elapsedMilliseconds, lessThan(3000),
        reason: 'قراءة الحالة لازم تسيب مهلة، مش تعلّق التدفق');
  });
}
