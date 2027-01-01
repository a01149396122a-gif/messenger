import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_preview.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// «مسودة:» في صف المحادثة: لازم تكون علامة ملوّنة (زي واتساب) مش نص عادي
/// ملزوق في آخر الرسالة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('نص المعاينة نفسه لسه بيقول «مسودة: …»', () {
    final ChatSummary chat = directChat();
    expect(
      chatListSubtitle(
        chat: chat,
        meId: 'me',
        saved: false,
        draft: 'رسالة ناقصة',
      ),
      'مسودة: رسالة ناقصة',
    );
  });

  testWidgets('صف المحادثة بيرسم «مسودة» كجزء ملوّن لوحده', (tester) async {
    // المسودة مخزّنة على الجهاز بمفتاح مربوط بالمستخدم.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'draft_v1_anon_chat-1': 'رسالة ناقصة',
    });

    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        statusRepository: FakeStatusRepository(),
      ),
    ));
    await tester.pumpAndSettle();
    // سؤال إعفاء البطارية في أول فتحة.
    final later = find.text('مش دلوقتي');
    if (later.evaluate().isNotEmpty) {
      await tester.tap(later);
      await tester.pumpAndSettle();
    }

    final Finder draftLabel = find.byWidgetPredicate((Widget w) {
      if (w is! Text) return false;
      final InlineSpan? span = w.textSpan;
      if (span is! TextSpan) return false;
      final List<InlineSpan>? children = span.children;
      if (children == null || children.isEmpty) return false;
      final InlineSpan first = children.first;
      return first is TextSpan && first.text == 'مسودة: ';
    });

    expect(
      draftLabel,
      findsOneWidget,
      reason: '«مسودة» لازم تكون مقطع لوحده يتلوّن، مش نص عادي',
    );

    final Text tile = tester.widget<Text>(draftLabel);
    final TextSpan label = (tile.textSpan! as TextSpan).children!.first as TextSpan;
    final TextSpan body = (tile.textSpan! as TextSpan).children!.last as TextSpan;
    expect(label.style?.color, isNotNull);
    expect(
      label.style?.color,
      isNot(body.style?.color ?? tile.style?.color),
      reason: 'لون «مسودة» لازم يختلف عن لون نص المسودة',
    );
  });
}
