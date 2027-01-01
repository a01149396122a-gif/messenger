import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/share_target_picker.dart';
import 'package:messenger/theme/app_theme.dart';

/// شيت «ابعت لمين؟» اللي بيظهر لما حد يشارك من تطبيق تاني.
void main() {
  ChatSummary chat(String id, String title, {ChatType type = ChatType.group}) {
    return ChatSummary(
      id: id,
      type: type,
      title: title,
      members: const <ChatMemberInfo>[],
      myRole: ChatRole.member,
      seq: 1,
    );
  }

  Future<void> open(WidgetTester tester, List<ChatSummary> chats) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                await showShareTargetPicker(
                  context,
                  chats: chats,
                  meId: 'me',
                );
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
  }

  testWidgets('بيسأل «ابعت لمين؟» وبيعرض المحادثات', (tester) async {
    await open(tester, <ChatSummary>[
      chat('c1', 'العيلة'),
      chat('c2', 'الشغل'),
    ]);
    expect(find.text('ابعت لمين؟'), findsOneWidget);
    expect(find.text('العيلة'), findsOneWidget);
    expect(find.text('الشغل'), findsOneWidget);
  });

  testWidgets('الضغط على محادثة بيرجّعها ويقفل الشيت', (tester) async {
    ChatSummary? picked;
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                picked = await showShareTargetPicker(
                  context,
                  chats: <ChatSummary>[chat('c1', 'العيلة'), chat('c2', 'الشغل')],
                  meId: 'me',
                );
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الشغل'));
    await tester.pumpAndSettle();

    expect(picked?.id, 'c2');
    expect(find.text('ابعت لمين؟'), findsNothing);
  });

  testWidgets('البحث بيفلتر المحادثات', (tester) async {
    await open(tester, <ChatSummary>[
      chat('c1', 'العيلة'),
      chat('c2', 'الشغل'),
    ]);
    await tester.enterText(find.byType(TextField), 'الشغل');
    await tester.pumpAndSettle();

    // widgetWithText مش find.text: الكلمة نفسها موجودة في خانة البحث
    // كـEditableText، فـfind.text كان بيحسبها مرتين (خانة + نتيجة).
    expect(find.widgetWithText(ListTile, 'الشغل'), findsOneWidget);
    expect(find.text('العيلة'), findsNothing);
  });

  testWidgets('مفيش نتايج = رسالة واضحة', (tester) async {
    await open(tester, <ChatSummary>[chat('c1', 'العيلة')]);
    await tester.enterText(find.byType(TextField), 'مش موجود');
    await tester.pumpAndSettle();

    expect(find.text('مفيش محادثة بالاسم ده'), findsOneWidget);
  });
}
