import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/design/widgets/design.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary row(int i) => ChatSummary(
      id: 'c$i',
      type: ChatType.group,
      title: 'فريق $i',
      myRole: ChatRole.owner,
      seq: i,
      members: const [
        ChatMemberInfo(userId: 'me', role: ChatRole.owner, username: 'abdullah', displayName: 'عبدالله'),
        ChatMemberInfo(userId: 'friend', role: ChatRole.member, username: 'sara', displayName: 'سارة'),
      ],
      lastMessageText: 'آخر رسالة $i',
      lastMessageAt: DateTime(2026, 12, 20, 4, 29),
    );

/// الزر العائم كان بيركب على آخر صف في القايمة: توقيت آخر محادثة بيقع
/// تحت الـFAB، فالمستخدم مش شايفه ومش قادر يدوس عليه.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final size in const <Size>[
    Size(1280, 800),
    Size(390, 800),
    Size(320, 640),
  ]) {
    for (final count in const <int>[3, 10, 15]) {
    testWidgets('الـFAB مش بيركب على آخر صف — ${size.width.toInt()} · $count محادثة', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = FakeRepository(
        chats: [for (var i = 1; i <= count; i++) row(i)],
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
      ));
      await tester.pumpAndSettle();

      // ننزل لآخر القايمة زي المستخدم.
      // السحب الواحد مش مضمون يوصل لآخر القايمة: القايمة lazy فالحد الأقصى
      // بيكبر وهي بتبني، فبنكرر السحب لحد ما نوصل لآخرها فعلاً.
      final scrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      // السحب بالإيد مش مضمون يوصل لآخر القايمة (القايمة lazy والحد الأقصى
      // بيكبر وهي بتبني)، وبيرمي hit-test لو نقطة السحب وقعت على عنصر
      // بياكل الـgesture. بنحرّك الموضع نفسه لحد آخر القايمة فعلاً.
      for (var attempt = 0; attempt < 8; attempt++) {
        final position = tester.state<ScrollableState>(scrollable).position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        final after = tester.state<ScrollableState>(scrollable).position;
        if (after.pixels >= after.maxScrollExtent) break;
      }

      final fab = tester.getRect(find.byKey(const Key('new_chat_fab')));
      // آخر صف مبني في القايمة (القايمة lazy، فاللي تحت خالص هو المهم).
      final lastTile = tester.getRect(find.byType(RsListTile).last);
      expect(lastTile.overlaps(fab), isFalse,
          reason: 'آخر صف (${lastTile.bottom}) تحت الـFAB (${fab.top})');
    });
    }
  }
}
