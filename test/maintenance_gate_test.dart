// بوابة الصيانة: بتقفل على قراءة طازة + مستخدم مش مالك بس، وأي شك بيفتح.
//
// flutter test test/maintenance_gate_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/remote_config_service.dart';
import 'package:messenger/features/maintenance/maintenance_gate.dart';

void main() {
  // الاتجاه لازم: Text من غير Directionality بيرمي في التست.
  const Widget app = Directionality(
    textDirection: TextDirection.rtl,
    child: Text('التطبيق'),
  );

  const RemoteConfig maintenanceOn = RemoteConfig(
    version: 3,
    maintenanceEnabled: true,
    maintenanceMessage: 'بنحدّث السيرفر',
    fromServer: true,
  );

  Future<void> pump(
    WidgetTester tester, {
    RemoteConfig? config,
    bool? owner,
    bool fail = false,
  }) async {
    // MaintenanceGate بقت بترسم ويدجت محتاجة محليّات (كيوبيرتينو). من غير
    // MaterialApp كانت بترمي «مفيش delegate للعربي». بنلفّها بـMaterialApp
    // باللغة الافتراضية (إنجليزي) — النصوص عربية مكتوبة في الكود، والاتجاه
    // متظبط في `app` نفسها، فالتست مش محتاج محليّات عربية.
    await tester.pumpWidget(MaterialApp(
      home: MaintenanceGate(
        configLoader: () async {
          if (fail) throw StateError('مفيش نت');
          return config;
        },
        ownerLoader: () async => owner,
        authChanges: Stream<void>.empty(),
        child: app,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('الصيانة مقفولة: التطبيق بيفتح عادي', (WidgetTester tester) async {
    await pump(tester,
        config: const RemoteConfig(fromServer: true), owner: false);

    expect(find.text('التطبيق'), findsOneWidget);
    expect(find.text('التطبيق تحت الصيانة'), findsNothing);
  });

  testWidgets('الصيانة شغالة ومستخدم عادي: الشاشة برسالة السيرفر',
      (WidgetTester tester) async {
    await pump(tester, config: maintenanceOn, owner: false);

    expect(find.text('التطبيق تحت الصيانة'), findsOneWidget);
    expect(find.text('بنحدّث السيرفر'), findsOneWidget,
        reason: 'الرسالة اللي المالك كتبها هي اللي بتتعرض');
    expect(find.text('التطبيق'), findsNothing, reason: 'مفيش محتوى تحت الصيانة');
  });

  testWidgets('المالك بيدخل وقت الصيانة', (WidgetTester tester) async {
    await pump(tester, config: maintenanceOn, owner: true);

    expect(find.text('التطبيق'), findsOneWidget);
    expect(find.text('التطبيق تحت الصيانة'), findsNothing,
        reason: 'المالك لازم يقدر يفتح ويطفّي الصيانة');
  });

  testWidgets('مش عارفين مين المستخدم: بيفتح (fail-open)',
      (WidgetTester tester) async {
    await pump(tester, config: maintenanceOn, owner: null);

    expect(find.text('التطبيق'), findsOneWidget);
    expect(find.text('التطبيق تحت الصيانة'), findsNothing);
  });

  testWidgets('فشل قراءة الإعدادات: بيفتح (fail-open)',
      (WidgetTester tester) async {
    await pump(tester, fail: true, owner: false);

    expect(find.text('التطبيق'), findsOneWidget);
    expect(find.text('التطبيق تحت الصيانة'), findsNothing);
  });

  testWidgets('مفيش رسالة من السيرفر: رسالة افتراضية وزرار «جرّب تاني»',
      (WidgetTester tester) async {
    await pump(
      tester,
      config: const RemoteConfig(maintenanceEnabled: true, fromServer: true),
      owner: false,
    );

    expect(find.text(MaintenanceGate.defaultMessage), findsOneWidget);
    expect(find.text('جرّب تاني'), findsOneWidget);
  });
}
