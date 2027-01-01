import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// سجل المكالمات بيعرض «مستخدم» بأيقونة عامة بدل هوية جهة الاتصال.
///
/// السببين اللي في العميل:
/// ١. لو الجلسة لسه ما رجعتش، `myUid` فاضي و`peerOf('')` بيرجّع `callerId`
///    — يعني بنجيب اسم **المتصل** بدل الطرف التاني.
/// ٢. `namesFor` كان من غير `try/catch`، فأي فشل بيرجّع فاضي بهدوء وكل
///    الصفوف تبقى «مستخدم».
class _NullUidRepo extends CallRepository {
  _NullUidRepo(this.calls);
  final List<CallSession> calls;
  final List<String> asked = <String>[];

  @override
  String? get myUid => null;

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async {
    asked.addAll(uids);
    return <String, String>{'sara': 'سارة'};
  }
}

class _ThrowingRepo extends CallRepository {
  _ThrowingRepo(this.calls);
  final List<CallSession> calls;

  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      throw StateError('permission denied');
}

CallSession _call({String id = 'c1', String caller = 'sara'}) => CallSession(
      id: id,
      chatId: 'chat-$id',
      callerId: caller,
      calleeId: caller == 'me' ? 'sara' : 'me',
      status: CallStatus.missed,
      startedAt: DateTime(2026, 12, 24, 2, 0),
    );

Future<void> _pump(WidgetTester tester, CallRepository repo) async {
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
    home: CallHistoryScreen(repository: repo),
  ));
  await tester.pumpAndSettle();
  // الاستنظار القصير للجلسة بيخلص بالتايمر.
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('جلسة مش جاهزة: مفيش أسماء بتتطلب بالغلط',
      (WidgetTester tester) async {
    final _NullUidRepo repo = _NullUidRepo(<CallSession>[_call()]);
    await _pump(tester, repo);

    expect(repo.asked, isEmpty,
        reason: 'من غير myUid مفيش طريقة نعرف الطرف التاني — '
            'أي طلب أسماء هنا بيجيب اسم المتصل نفسه');
    expect(find.text('سارة'), findsNothing);
  });

  testWidgets('فشل استعلام الأسماء: السجل بيفضل يترسم',
      (WidgetTester tester) async {
    final _ThrowingRepo repo = _ThrowingRepo(<CallSession>[_call()]);
    await _pump(tester, repo);

    expect(tester.takeException(), isNull,
        reason: 'فشل جلب الأسماء مش المفروض يكسر الشاشة');
    expect(find.text('مستخدم'), findsWidgets);
  });
}
