import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حارس أداء مسار السكرول في شاشة المحادثة.
///
/// السكرول بيمشي ٦٠ فريم في الثانية؛ أي `setState` فيه معناه إعادة بناء
/// الشاشة كلها ٦٠ مرة في الثانية. الحارس بيمنع رجوعه من ناحيتين:
/// ١) نص `_onScroll` نفسه ما ينفعش يحتوي `setState(`.
/// ٢) عدّاد بناء الشاشة ما يزيدش مع السكرول.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('_onScroll مفيش فيه setState', () {
    final String source =
        File('lib/features/chat/chat_screen.dart').readAsStringSync();
    final String body = _methodBody(source, 'void _onScroll()');
    expect(
      body.contains('setState('),
      isFalse,
      reason: 'مسار السكرول بيرمي setState = إعادة بناء الشاشة كل فريم. '
          'استخدم ValueNotifier + ValueListenableBuilder زي _farFromBottom.',
    );
  });

  testWidgets('السكرول مش بيعيد بناء الشاشة كل فريم', (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          for (int i = 1; i <= 40; i++)
            message(id: 'm$i', chatId: 'chat-1', seq: i, content: 'رسالة $i'),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    ChatScreen.debugBuildCount = 0;
    for (int i = 0; i < 12; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 40));
      await tester.pump();
    }

    expect(
      ChatScreen.debugBuildCount,
      lessThanOrEqualTo(3),
      reason: 'الشاشة اتبنت ${ChatScreen.debugBuildCount} مرة أثناء ١٢ فريم '
          'سكرول — ده setState في مسار السكرول',
    );
  });
}

/// نص الدالة من أول سطر توقيعها لحد القوس اللي بيقفلها.
String _methodBody(String source, String signature) {
  final int start = source.indexOf(signature);
  if (start < 0) return '';
  final int open = source.indexOf('{', start);
  if (open < 0) return '';
  var depth = 0;
  for (int i = open; i < source.length; i++) {
    final String ch = source[i];
    if (ch == '{') depth++;
    if (ch == '}') {
      depth--;
      if (depth == 0) return source.substring(open, i + 1);
    }
  }
  return '';
}
