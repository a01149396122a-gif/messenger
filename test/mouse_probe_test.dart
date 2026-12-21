// تشخيص فقط: مين بيستقبل حدث الماوس فعليًا على الويب؟
//
// التست ده مش بيتحقق من سلوك منتج — بيطبع مسار الـhit-test عند مركز كل
// عنصر (سهم الرجوع، الـFAB، صف «الرسائل المحفوظة»، أفعال الرسالة) وبعدين
// بيدوس بماوس ويتحقق من النتيجة. الغرض: نعرف لو فيه ودجت فوق العنصر
// بيلتقط الحدث قبله.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'package:messenger/data/auth_service.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

Widget host(Widget home) => MaterialApp(theme: AppTheme.dark(), home: home);

void dumpHit(WidgetTester tester, String label, Offset at) {
  final HitTestResult result = HitTestResult();
  try {
    tester.binding.hitTestInView(result, at, tester.view.viewId);
  } catch (_) {
    tester.binding.hitTest(result, at);
  }
  final names = result.path
      .map((HitTestEntry e) => e.target.runtimeType.toString())
      .where((n) => !n.startsWith('_Render') || n.contains('Gesture'))
      .toList();
  // أول ٨ عناصر هي الأقرب للحدث.
  debugPrint('HIT[$label] at $at -> ${names.take(8).join(" > ")}');
}

void main() {
  testWidgets('probe: FAB وصف المحفوظات بالماوس', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(
        host(ChatListScreen(
      repository: repo,
      me: repo.me,
      auth: AuthService(),
      statusRepository: FakeStatusRepository(),
    )));
    await tester.pumpAndSettle();
    // أول فتحة بتيجي سؤال إعفاء البطارية — بنقفله.
    final later = find.text('مش دلوقتي');
    if (later.evaluate().isNotEmpty) {
      await tester.tap(later);
      await tester.pumpAndSettle();
    }

    final fab = find.byKey(const Key('new_chat_fab'));
    expect(fab, findsOneWidget);
    dumpHit(tester, 'FAB', tester.getCenter(fab));
    await tester.tap(fab, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    debugPrint('HIT[FAB] sheet-open=${find.text('محادثة جديدة').evaluate().isNotEmpty}');

    final saved = find.text('الرسائل المحفوظة');
    if (saved.evaluate().isNotEmpty) {
      dumpHit(tester, 'saved', tester.getCenter(saved.first));
      await tester.tap(saved.first, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      debugPrint(
          'HIT[saved] navigated=${find.text('الرسائل المحفوظة').evaluate().length > 1}');
    } else {
      debugPrint('HIT[saved] الصف مش موجود في الشجرة');
    }
  });

  testWidgets('probe: سهم الرجوع بالماوس', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(
        host(ChatScreen(repository: repo, me: repo.me, chat: directChat())));
    await tester.pumpAndSettle();

    final back = find.byTooltip('رجوع');
    if (back.evaluate().isEmpty) {
      debugPrint('HIT[back] مفيش سهم رجوع في الشجرة');
      return;
    }
    final rect = tester.getRect(back.first);
    debugPrint('HIT[back] rect=$rect');
    dumpHit(tester, 'back', rect.center);
    await tester.tap(back.first, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    debugPrint(
        'HIT[back] chat-still-open=${find.byType(ChatScreen).evaluate().isNotEmpty}');
  });

  testWidgets('probe: أفعال الرسالة بالماوس', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(
        host(ChatScreen(repository: repo, me: repo.me, chat: directChat())));
    await tester.pumpAndSettle();

    final bubble = find.textContaining('رسالة').first;
    if (bubble.evaluate().isEmpty) {
      debugPrint('HIT[msg] مفيش رسايل في الشجرة');
      return;
    }
    dumpHit(tester, 'msg', tester.getCenter(bubble));
    await tester.tap(bubble, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    debugPrint(
        'HIT[msg] menu-open=${find.text('رد').evaluate().isNotEmpty}');
  });
}
