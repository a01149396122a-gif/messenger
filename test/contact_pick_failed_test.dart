// «مفيش جهات اتصال على الجهاز» لما تكون موجودة = المستخدم يفتكر إن دفتر
// تليفونه ضاع. الفشل التقني ليه رسالته، منفصل عن «دفتر فاضي» وعن «إذن مرفوض».
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/features/chat/contact_pick_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('فشل قراءة جهات الاتصال مابيظهرش كـ«مفيش جهات اتصال»',
      (tester) async {
    // قناة جهات الاتصال بترمي: ده «الفشل التقني» اللي بنحميه (مش رفض
    // إذن، ومش دفتر فاضي).
    const MethodChannel channel =
        MethodChannel('github.com/QuisApp/flutter_contacts');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      throw PlatformException(code: 'error', message: 'read failed');
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => pickDeviceContact(context),
            child: const Text('افتح'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    expect(find.text('مش قادر أقرا جهات الاتصال'), findsOneWidget,
        reason: 'الفشل لازم يقول إنه فشل');
    expect(find.text('جرّب تاني.'), findsOneWidget);
    expect(find.text('مفيش جهات اتصال على الجهاز'), findsNothing,
        reason: 'دي كذبة لما القراءة تكون فشلت — المستخدم هيفتكر الدفتر ضاع');
  });

  testWidgets('قناة ما ردّتش: بعد المهلة بيقفل بحالة فشل مش سبينر', (tester) async {
    // القناة بتستقبل النداء وما بتردّش خالص — الحالة اللي بتخلّي الشيت
    // يفضل على سبينر للأبد لو مفيش سقف.
    const MethodChannel channel =
        MethodChannel('github.com/QuisApp/flutter_contacts');
    final Completer<Object?> never = Completer<Object?>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) => never.future);
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => pickDeviceContact(context),
            child: const Text('افتح'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget,
        reason: 'قبل المهلة لسه بنحمّل');

    // وقت الاختبار وهمي: تقديم الساعة بيعدّي المهلة فورًا.
    await tester.pump(ContactMatchService.contactsReadTimeout +
        const Duration(seconds: 1));
    await tester.pump();

    expect(find.text('مش قادر أقرا جهات الاتصال'), findsOneWidget,
        reason: 'بعد السقف لازم يقول فشل، مش يفضل على سبينر');
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
