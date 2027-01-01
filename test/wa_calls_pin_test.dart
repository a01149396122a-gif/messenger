import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/call_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حارس أرقام سجل المكالمات — من `layout/APKTOOL_RENAMED_0x7f0e03a9.xml`
/// (صف تاب المكالمات) و`0x7f0e03a1`/`0x7f0e17bd` (صف المكالمة):
/// - ارتفاع الصف: `?0x7f040406` → `0x7f0703bd` = **66dp** (WDSListItem).
///   الصفوف القديمة (upcoming/joinable) 76dp = `0x7f0703f8`.
/// - حاوية الأفاتار: `0x7f070906` = **54dp**، وهوامش الصف `0x7f070907`
///   → `0x7f070fe2` = **8dp**، و`paddingBottom` = `0x7f071411` = 6dp.
/// - اسم المتصل: `android:textSize="17.0sp"` (maxLines 2).
/// - سطر الوقت/النوع: `time_label` `android:textSize="15.0sp"`.
/// - أيقونة اتجاه المكالمة: `vec_ic_call_received` = **24dp** في `icons.md`.

class _Repo extends CallRepository {
  _Repo(this.calls);
  final List<CallSession> calls;

  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      <String, String>{'sara': 'سارة'};
}

CallSession _one(CallStatus status, {String caller = 'me'}) => CallSession(
      id: 'c1',
      chatId: 'chat-1',
      callerId: caller,
      calleeId: caller == 'me' ? 'sara' : 'me',
      status: status,
      startedAt: DateTime(2026, 12, 24, 2, 0),
      durationSeconds: status == CallStatus.ended ? 245 : null,
    );

Future<void> _pump(WidgetTester tester, CallSession call) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: CallHistoryScreen(repository: _Repo(<CallSession>[call])),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('الصف ٦٦dp والأفاتار ٥٤ وحشو ٨', (WidgetTester tester) async {
    await _pump(tester, _one(CallStatus.ended));
    // الصف جوه الليستة — مش شريحة الفلتر (الشرائح برّه الليستة).
    final Rect row = tester.getRect(find
        .descendant(
            of: find.byType(ListView), matching: find.byType(InkWell))
        .first);
    expect(row.height, closeTo(66, 1), reason: 'APK: WDSListItem 66dp');
    // الأفاتار نفسه بيتقيس من التوكن (54dp) وبيتأكد في `CallTokens`.
    expect(CallTokens.historyAvatar, 54, reason: 'APK: حاوية الأفاتار 54dp');
    // الأيقونة اتنقلت لسطر الوقت، فبقى الاسم بيبدأ بعد 8 + 54 + 8 = 70dp.
    expect(tester.getRect(find.text('سارة').first).right, closeTo(412 - 70, 2),
        reason: 'APK: 8dp هامش + 54dp أفاتار + 8dp paddingStart = 70dp');
  });

  testWidgets('اسم ١٧ والنوع/الوقت ١٥ وأيقونة الاتجاه ٢٤',
      (WidgetTester tester) async {
    await _pump(tester, _one(CallStatus.ended));
    final Text name = tester.widget<Text>(find.text('سارة').first);
    expect(name.style?.fontSize, 17, reason: 'APK: call_title = 17sp');
    expect(name.style?.height, isNull,
        reason: 'الـAPK مابيحطش lineHeight على عنوان الصف');
    final Iterable<Text> texts = tester.widgetList<Text>(find.descendant(
        of: find.byType(ListView), matching: find.byType(Text)));
    final Text sub = texts.firstWhere((Text t) =>
        (t.data ?? '').contains('صادرة') || (t.data ?? '').contains('·'));
    expect(sub.style?.fontSize, 15, reason: 'APK: time_label = 15sp');
    final Iterable<Icon> icons = tester.widgetList<Icon>(find.byType(Icon));
    final Icon arrow = icons.firstWhere((Icon i) =>
        i.icon == Icons.call_made || i.icon == Icons.call_received);
    expect(arrow.size, 24, reason: 'APK: أيقونة الاتجاه 24dp');
  });

  testWidgets('أيقونة الاتجاه في سطر الوقت تحت الاسم', (WidgetTester tester) async {
    await _pump(tester, _one(CallStatus.ended, caller: 'sara'));
    final Rect name = tester.getRect(find.text('سارة').first);
    final Finder icon = find.byIcon(Icons.call_received);
    expect(icon, findsOneWidget, reason: 'مكالمة واردة = سهم داخل');
    final Rect ir = tester.getRect(icon);
    expect(ir.height, closeTo(24, 1), reason: 'APK: vec_ic_call_received 24dp');
    expect(ir.top, greaterThanOrEqualTo(name.bottom - 1),
        reason: 'الـAPK بيحط الأيقونة في سطر الوقت تحت الاسم، مش عمود جنبه');
  });

  testWidgets('الفائتة: الاسم أحمر والوقت نص ثانوي', (WidgetTester tester) async {
    await _pump(tester, _one(CallStatus.missed, caller: 'sara'));
    final Text name = tester.widget<Text>(find.text('سارة').first);
    final Text time = tester.widget<Text>(find.textContaining('·').first);
    final Icon icon = tester.widget<Icon>(find.byIcon(Icons.call_received));
    expect(name.style!.color, icon.color,
        reason: 'الاسم والأيقونة بياخدوا لون الفائتة');
    expect(time.style!.color, isNot(name.style!.color),
        reason: 'الوقت بيفضل نص ثانوي — الـAPK بيحمر الاسم بس');
  });
}
