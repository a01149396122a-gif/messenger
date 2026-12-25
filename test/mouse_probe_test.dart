// تشخيص فقط: مين بيستقبل حدث الماوس فعليًا على الويب؟
//
// التست ده مش بيتحقق من سلوك منتج — بيقول لكل عنصر (سهم الرجوع، الـFAB،
// صف «الرسائل المحفوظة»، أفعال الرسالة): هل هو قابل للـhit-test (يعني
// مفيش حاجة فوقه بتاخد الحدث)، وبعدين بيدوس بماوس ويتحقق من النتيجة.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

Widget host(Widget home) => MaterialApp(theme: AppTheme.dark(), home: home);

void report(WidgetTester tester, String label, Finder finder) {
  if (finder.evaluate().isEmpty) {
    debugPrint('PROBE[$label] مش موجود في الشجرة');
    return;
  }
  final hit = finder.hitTestable();
  debugPrint(
      'PROBE[$label] hitTestable=${hit.evaluate().isNotEmpty} rect=${tester.getRect(finder.first)}');
}

void main() {
  testWidgets('probe: FAB وصف المحفوظات بالماوس', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(host(ChatListScreen(
      repository: repo,
      me: repo.me,
      auth: AuthService(),
      statusRepository: FakeStatusRepository(),
    )));
    await tester.pumpAndSettle();
    final later = find.text('مش دلوقتي');
    if (later.evaluate().isNotEmpty) {
      await tester.tap(later);
      await tester.pumpAndSettle();
    }

    final fab = find.byKey(const Key('new_chat_fab'));
    report(tester, 'FAB', fab);
    if (fab.hitTestable().evaluate().isNotEmpty) {
      await tester.tap(fab, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }
    debugPrint(
        'PROBE[FAB] sheet-open=${find.text('محادثة جديدة').evaluate().isNotEmpty}');

    final saved = find.text('الرسائل المحفوظة');
    report(tester, 'saved', saved);
    if (saved.hitTestable().evaluate().isNotEmpty) {
      await tester.tap(saved.first, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }
    debugPrint(
        'PROBE[saved] navigated=${find.byType(ChatListScreen).evaluate().isEmpty}');
  });

  testWidgets('probe: سهم الرجوع بالماوس', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(
        host(ChatScreen(repository: repo, me: repo.me, chat: directChat())));
    await tester.pumpAndSettle();

    final back = find.byTooltip('رجوع');
    report(tester, 'back', back);
    if (back.hitTestable().evaluate().isNotEmpty) {
      await tester.tap(back.first, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }
    debugPrint(
        'PROBE[back] chat-still-open=${find.byType(ChatScreen).evaluate().isNotEmpty}');
  });

  testWidgets('probe: أفعال الرسالة بالماوس', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(
        host(ChatScreen(repository: repo, me: repo.me, chat: directChat())));
    await tester.pumpAndSettle();

    final bubble = find.textContaining('رسالة');
    report(tester, 'msg', bubble);
    if (bubble.hitTestable().evaluate().isNotEmpty) {
      await tester.tap(bubble.first, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }
    debugPrint('PROBE[msg] menu-open=${find.text('رد').evaluate().isNotEmpty}');
  });
}
