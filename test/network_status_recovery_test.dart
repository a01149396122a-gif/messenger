// استرجاع حالة الشبكة: الحالة «أوفلاين» مش بتفضل صح لوحدها.
//
// العيب اللي كان: الحالة بتتغيّر من حدث (سوكيت وقع، أو المتصفح قال
// offline) وخلاص — مفيش حاجة بتعيد الفحص. فلو الحدث كان قديم (النت رجع
// والمتصفح ما بلّغش، أو تاب كان نايم) التطبيق يفضل «مفيش نت» للأبد:
// الشريط ظاهر والطابور واقف والرسايل المستنية ما بتتبعتش.
//
// الحل: فحص عند رجوع التطبيق/التاب، وفحص مجدول كل ١٥ ثانية طول ما إحنا
// أوفلاين. الاختبارات دي بتشتغل على المنطق الحقيقي بمؤقتات مزيفة.
//
// بيتشغل بـ: flutter test test/network_status_recovery_test.dart
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/network_status.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    NetworkStatus.instance.debugStopLatch();
    NetworkStatus.instance.debugSetOnline(true);
  });

  testWidgets('الفحص بيرجّع الحالة من أوفلاين لأونلاين وبيبعت حدث واحد',
      (tester) async {
    final status = NetworkStatus.instance;
    status.debugSetOnline(false);
    status.registerProbe(() async => true);

    final changes = <bool>[];
    final sub = status.changes.listen(changes.add);
    addTearDown(sub.cancel);

    await status.probeNow();
    await tester.pump();

    expect(status.isOnline, isTrue);
    expect(changes, <bool>[true],
        reason: 'الحدث ده هو اللي بيفرّغ الطابور في الشاشات');
  });

  testWidgets('طول ما إحنا أوفلاين: فحص تلقائي كل ١٥ ثانية', (tester) async {
    final status = NetworkStatus.instance;
    var probes = 0;
    var online = false;
    status.registerProbe(() async {
      probes++;
      return online;
    });

    // السوكيت وقع وقال «أوفلاين»: من غير أي حدث تاني بعدها.
    status.reportLink(online: false);
    expect(status.isOnline, isFalse);

    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(probes, 1, reason: 'الفحص المجدول لازم يشتغل وأنا أوفلاين');
    expect(status.isOnline, isFalse, reason: 'النت لسه مقطوع فعلًا');

    // النت رجع من غير ما حد يبلّغ: الفحص الجاي بيلقطه.
    online = true;
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(probes, 2);
    expect(status.isOnline, isTrue);
    status.debugStopLatch();
  });

  testWidgets('أونلاين: مفيش فحص مجدول (مفيش شبكة بتتحرق ببلاش)',
      (tester) async {
    final status = NetworkStatus.instance;
    var probes = 0;
    status.registerProbe(() async {
      probes++;
      return true;
    });
    status.debugSetOnline(true);

    await tester.pump(const Duration(minutes: 1));
    expect(probes, 0);
  });

  testWidgets('فحصين ورا بعض = فحص واحد (مش طلب لكل إشارة)', (tester) async {
    final status = NetworkStatus.instance;
    var probes = 0;
    final gate = Completer<bool>();
    status.registerProbe(() {
      probes++;
      return gate.future;
    });

    final first = status.probeNow();
    final second = status.probeNow();
    await tester.pump();
    expect(probes, 1, reason: 'الفحص الشغال مش بيتزاحم مع نفسه');

    gate.complete(true);
    await first;
    await second;
    expect(status.isOnline, isTrue);
    status.debugStopLatch();
  });

  testWidgets('فحص فاشل وإحنا أونلاين: بنعلن أوفلاين بدل ما نكدب',
      (tester) async {
    final status = NetworkStatus.instance;
    status.registerProbe(() async => false);
    status.debugSetOnline(true);

    await status.probeNow();
    expect(status.isOnline, isFalse,
        reason: 'السيرفر مش موصول — الرسايل تتحفظ في الطابور بدل ما تضيع');
    status.debugStopLatch();
  });
}
