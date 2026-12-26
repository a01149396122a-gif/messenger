// عطل ٢٥٣: التفاعل على حالة (❤️) مفيش أي تأكيد إنه اتسجل، والشاشة بتقفل
// وترجع للقائمة بعد التفاعل.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 22, 18);

  StatusGroup otherPersonStatus() {
    final item = fakeTextStatus(
      id: 's1',
      userId: 'sara',
      text: 'حالة سارة',
      createdAt: now.subtract(const Duration(minutes: 5)),
    );
    return StatusGroup(
      author: const StatusAuthor(id: 'sara', displayName: 'سارة'),
      items: <StatusItem>[item],
      seenIds: const <String>{},
    );
  }

  Future<void> open(WidgetTester tester, FakeStatusRepository repo) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StatusViewerScreen(
                    groups: <StatusGroup>[otherPersonStatus()],
                    initialGroup: 0,
                    repository: repo,
                    meId: 'me',
                    now: () => now,
                    textDuration: const Duration(seconds: 30),
                    imageDuration: const Duration(seconds: 30),
                  ),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('التفاعل بيتسجل، وبيبان تأكيد، والعارض بيفضل مفتوح',
      (WidgetTester tester) async {
    final repo = FakeStatusRepository()..myId = 'me';
    await open(tester, repo);

    // أقصى شمال الشريط في RTL = آخر إمبوجي، ونفس المنطقة اللي العارض
    // بياخدها كـ«التالي» — فدوسة التفاعل كانت بتتفسّر كتنقّل كمان.
    final String emoji = statusReactionEmojis.last;
    await tester.tap(find.text(emoji));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'الشاشة لازم تفضل مكانها بعد التفاعل');
    expect(find.textContaining('تم إرسال التفاعل'), findsOneWidget,
        reason: 'المستخدم لازم يشوف إن التفاعل اتسجل');
    expect(repo.reactionsByStatus['s1']?[emoji], contains('me'));
  });
}
