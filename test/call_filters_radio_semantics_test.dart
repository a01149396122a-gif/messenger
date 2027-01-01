import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// فلاتر السجل اختيار واحد من متعدد: القارئ لازم يسمعها radio. قبل كده
/// `ChoiceChip` كان بيعرّف نفسه كـcheckbox، والقارئ كان بيقول «مربع اختيار»
/// على فلتر بيسمح باختيار واحد بس.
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

CallSession _call(String id, CallStatus status) => CallSession(
      id: id,
      chatId: 'chat-$id',
      callerId: 'sara',
      calleeId: 'me',
      status: status,
      startedAt: DateTime(2026, 12, 24, 2, 0),
      durationSeconds: status == CallStatus.ended ? 83 : null,
    );

void main() {
  testWidgets('فلاتر السجل بتتعلن radio (checked + مجموعة متبادلة)',
      (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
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
      home: CallHistoryScreen(
        repository: _Repo(<CallSession>[
          _call('1', CallStatus.missed),
          _call('2', CallStatus.ended),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    final SemanticsData all =
        tester.getSemantics(find.text('الكل')).getSemanticsData();
    final SemanticsData missed =
        tester.getSemantics(find.text('الفائتة')).getSemanticsData();

    expect(all.hasFlag(SemanticsFlag.isInMutuallyExclusiveGroup), isTrue,
        reason: 'الفلتر جزء من مجموعة اختيار واحد');
    expect(missed.hasFlag(SemanticsFlag.isInMutuallyExclusiveGroup), isTrue);
    expect(all.hasFlag(SemanticsFlag.isChecked), isTrue,
        reason: '«الكل» هو المختار ابتداءً');
    expect(missed.hasFlag(SemanticsFlag.isChecked), isFalse);

    // الاختيار بيتنقل، والدلالة بتتحدّث معاه.
    await tester.tap(find.text('الفائتة'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('الفائتة')).getSemanticsData()
          .hasFlag(SemanticsFlag.isChecked),
      isTrue,
    );

    handle.dispose();
  });
}
