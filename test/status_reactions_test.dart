import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_reaction_bar.dart';
import 'package:messenger/features/status/status_viewers_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  group('StatusReactions.withMine', () {
    test('بيضيف تفاعل جديد', () {
      const base = StatusReactions();
      final next = base.withMine('❤️', 'me');
      expect(next.counts['❤️'], 1);
      expect(next.mine, '❤️');
      expect(next.reactorsFor('❤️'), <String>['me']);
    });

    test('بيشيل تفاعلي لما أضغط نفس الإمبوجي', () {
      const base = StatusReactions(
        counts: <String, int>{'❤️': 1},
        mine: '❤️',
        reactors: <String, List<String>>{
          '❤️': <String>['me'],
        },
      );
      final next = base.withMine(null, 'me');
      expect(next.counts, isEmpty);
      expect(next.mine, isNull);
      expect(next.reactorsFor('❤️'), isEmpty);
    });

    test('بيبدّل من إمبوجي لإمبوجي وبيحافظ على تفاعل الناس التانية', () {
      const base = StatusReactions(
        counts: <String, int>{'❤️': 2},
        mine: '❤️',
        reactors: <String, List<String>>{
          '❤️': <String>['me', 'sara'],
        },
      );
      final next = base.withMine('😂', 'me');
      expect(next.counts['❤️'], 1);
      expect(next.counts['😂'], 1);
      expect(next.reactorsFor('❤️'), <String>['sara']);
      expect(next.mine, '😂');
      expect(next.total, 2);
    });
  });

  testWidgets('شريط الإمبوجي بيبعت التفاعل وبيعلّم المختار', (tester) async {
    final repository = FakeStatusRepository()..myId = 'me';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: StatusReactionBar(
            repository: repository,
            statusId: 's1',
            myId: 'me',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    // ستة إمبوجي زي واتساب.
    expect(statusReactionEmojis.length, 6);
    for (final emoji in statusReactionEmojis) {
      expect(find.text(emoji), findsOneWidget);
    }

    await tester.tap(find.text('❤️'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(repository.toggleCalls, 1);
    expect(repository.reactionsByStatus['s1']?['❤️'], contains('me'));

    // ضغطة تانية على نفس الإمبوجي بتشيل التفاعل.
    await tester.tap(find.text('❤️'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(repository.toggleCalls, 2);
    expect(repository.reactionsByStatus['s1']?['❤️'], isNull);
  });

  testWidgets('صاحب الحالة بيشوف عدد التفاعلات في شيت المشاهدين',
      (tester) async {
    final repository = FakeStatusRepository()
      ..reactionsByStatus['s1'] = <String, List<String>>{
        '❤️': <String>['sara', 'bassem'],
        '😂': <String>['kareem'],
      };

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: StatusViewersSheet(repository: repository, statusId: 's1'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('❤️'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('😂'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });
}
