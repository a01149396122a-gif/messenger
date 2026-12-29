// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـmaterial_ui مش
// جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/calls/new_call_screen.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «مكالمة جديدة»: منتقي جهة اتصال قبل المكالمة، بشكل فريم
/// `docs/wa-reference/wa_060.jpg`.
///
/// كل البيانات هنا محلية وصناعية: دفتر جهات مكتوب في mock
/// `SharedPreferences`، ومحلّل أرقام ومشغّل مكالمة محقونين — مفيش شبكة
/// ومفيش `CallService`.

const List<AppContact> _book = <AppContact>[
  AppContact(id: 'c1', name: 'سارة', phone: '+201001234567'),
  AppContact(id: 'c2', name: 'منى', phone: '+201112223334'),
  AppContact(id: 'c3', name: 'كريم', phone: '+201555556666'),
];

String _bookJson(List<AppContact> contacts) =>
    jsonEncode(contacts.map((AppContact c) => c.toJson()).toList());

Future<void> _pump(
  WidgetTester tester, {
  List<AppContact> contacts = _book,
  Future<DialerTarget?> Function(String phone)? resolve,
  Future<void> Function(BuildContext context, DialerTarget target)?
      launchCall,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    ContactsStore.storageKey: _bookJson(contacts),
  });
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: NewCallScreen(resolve: resolve, launchCall: launchCall),
  ));
  await tester.pumpAndSettle();
}

bool _radioSelected(WidgetTester tester, String id) =>
    tester.widget<CallPickRadio>(find.byKey(Key('new-call-radio-$id'))).selected;

void main() {
  testWidgets('كل جهة اتصال ليها صف، والاختيار واحد بس (radio)',
      (WidgetTester tester) async {
    await _pump(tester);

    // العنوان والجهات من الدفتر نفسه.
    expect(find.text('جهات الاتصال في Kokly'), findsOneWidget);
    for (final AppContact c in _book) {
      expect(find.byKey(Key('new-call-row-${c.id}')), findsOneWidget,
          reason: 'صف ${c.name}');
    }
    expect(find.byType(CallPickRadio), findsNWidgets(_book.length));
    // مفيش اختيار مبدئي.
    for (final AppContact c in _book) {
      expect(_radioSelected(tester, c.id), isFalse);
    }

    await tester.tap(find.byKey(const Key('new-call-row-c1')));
    await tester.pump();
    expect(_radioSelected(tester, 'c1'), isTrue);
    expect(_radioSelected(tester, 'c2'), isFalse);

    // اختيار تاني بيشيل الأول — اختيار واحد بس مش تشيك بوكس متعدد.
    await tester.tap(find.byKey(const Key('new-call-row-c2')));
    await tester.pump();
    expect(_radioSelected(tester, 'c2'), isTrue);
    expect(_radioSelected(tester, 'c1'), isFalse);
    expect(_radioSelected(tester, 'c3'), isFalse);
  });

  testWidgets('جهات الاتصال لها مدخل واضح مباشر من الشاشة',
      (WidgetTester tester) async {
    await _pump(tester);

    final Finder entry = find.byKey(const Key('open-contacts'));
    expect(entry, findsOneWidget);
    expect(find.byTooltip('جهات الاتصال'), findsOneWidget);
    expect(find.text('جهة اتصال جديدة'), findsOneWidget);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(ContactsScreen), findsOneWidget);
  });

  testWidgets('البحث بيصفّي بالاسم وبالرقم', (WidgetTester tester) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField), 'منى');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-call-row-c2')), findsOneWidget);
    expect(find.byKey(const Key('new-call-row-c1')), findsNothing);

    // الرقم بيتطابق بالخانات من غير رموز: «0100» يلاقي «+20100…».
    await tester.enterText(find.byType(TextField), '0100');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-call-row-c1')), findsOneWidget);
    expect(find.byKey(const Key('new-call-row-c2')), findsNothing);

    // بحث من غير نتايج بيقول كده، مش قايمة فاضية في صمت.
    await tester.enterText(find.byType(TextField), 'مفيش حد كده');
    await tester.pumpAndSettle();
    expect(find.text('مفيش نتايج'), findsOneWidget);
  });

  testWidgets('زرار الاتصال مقفول قبل الاختيار، وبيبدأ المكالمة باللي اتختار',
      (WidgetTester tester) async {
    String? askedNumber;
    DialerTarget? launched;
    await _pump(
      tester,
      resolve: (String phone) async {
        askedNumber = phone;
        return const DialerTarget(
            chatId: 'chat-9', peerId: 'peer-9', name: 'منى');
      },
      launchCall: (BuildContext context, DialerTarget target) async {
        launched = target;
      },
    );

    InkWell button() => tester.widget<InkWell>(
        find.byKey(const Key('new-call-call-button')));

    expect(button().onTap, isNull, reason: 'من غير اختيار مفيش مكالمة');
    await tester.tap(find.byKey(const Key('new-call-call-button')));
    await tester.pumpAndSettle();
    expect(askedNumber, isNull);
    expect(launched, isNull);

    await tester.tap(find.byKey(const Key('new-call-row-c2')));
    await tester.pump();
    expect(button().onTap, isNotNull);

    await tester.tap(find.byKey(const Key('new-call-call-button')));
    await tester.pumpAndSettle();
    // الرقم اللي اتبعت هو رقم الجهة المختارة، مش أول صف في الدفتر.
    expect(askedNumber, '+201112223334');
    expect(launched?.chatId, 'chat-9');
    expect(launched?.peerId, 'peer-9');
  });

  testWidgets('جهة اتصال من غير حساب: رسالة واضحة ومفيش مكالمة',
      (WidgetTester tester) async {
    bool launched = false;
    await _pump(
      tester,
      resolve: (String phone) async => null,
      launchCall: (BuildContext context, DialerTarget target) async {
        launched = true;
      },
    );

    await tester.tap(find.byKey(const Key('new-call-row-c3')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('new-call-call-button')));
    await tester.pumpAndSettle();

    expect(find.textContaining('مفيش حد على'), findsOneWidget);
    expect(launched, isFalse);
  });

  testWidgets('تبويب المكالمات: الزر العائم لسه على لوحة الأرقام، والمنتقي زيادة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: CallHistoryScreen(repository: _EmptyCallRepository()),
    ));
    await tester.pumpAndSettle();

    // المسار القديم زي ما هو.
    await tester.tap(find.byTooltip('لوحة الأرقام'));
    await tester.pumpAndSettle();
    expect(find.byType(CallDialerScreen), findsOneWidget);

    // والمنتقي مسار تاني، مش بديل.
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('مكالمة جديدة'));
    await tester.pumpAndSettle();
    expect(find.byType(NewCallScreen), findsOneWidget);
  });
}

/// سجل مكالمات فاضي: الشاشة بتفتح من غير شبكة ولا سوبابيز.
class _EmptyCallRepository extends CallRepository {
  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      const <CallSession>[];

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      const <String, String>{};
}
